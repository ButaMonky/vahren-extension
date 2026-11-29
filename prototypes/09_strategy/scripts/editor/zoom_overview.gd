# 縮小表示は一マス一画素の地形と高さを共有する。編集中は変化した画素だけを書き換える。
extends MultiMeshInstance2D

const DETAIL_ZOOM := 0.5
const TopView := preload("top_view.gd")
var source
var art := preload("surface_art.gd").new()
var blends := preload("blend_surface.gd").new()
var terrain_image: Image
# 斜めの縮小表示で平らな部分をまとめる高さ。空白は地面のない高さ 0 とする。
var height_bytes := PackedByteArray()
var height_image: Image
var terrain_texture: ImageTexture
var _top_image: Image
var _top_texture: ImageTexture
var _top_surface := "effective"
var _top_dirty := false
var height_texture: Texture2DArray
var tile_size:=32
var tile_cols:=1
var tile_shift:=5
var tile_max:=PackedInt32Array()
var palette := {}
var last_update_ms := 0.0
var last_update_cells := 0
var update_count := 0
# 斜め画面の平らな地面をまとめ直すのは、高さか足場が変わったときだけ。
var geometry_revision := 0
var aux_image:Image
var aux_texture:ImageTexture
var cached_peak:=1
var peak_update:=-1
var _mode := ""
var _iso := false
var only_mask := false
var _auto_layer := preload("auto_objects_layer.gd").new()

func _init() -> void:
	add_child(_auto_layer)
	hide()
	material = ShaderMaterial.new()
	material.shader = preload("overview.gdshader")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

# 天面と二つの側面をGPUで各マスに繰り返し描く。
func _build(ed, shift := Vector2i.ZERO, added: Dictionary = {}, fill_height := -1) -> void:
	var old_colors := terrain_image
	var old_height := height_image
	source = ed.map
	art = preload("surface_art.gd").new()
	if added.is_empty():
		blends = preload("blend_surface.gd").new()
		blends.setup(source,ed.tileset)
	else:
		blends.grow(source,ed.tileset,shift,added)
	art.setup(source, ed.tileset, blends.sampler)
	_top_image = null
	_top_texture = null
	_top_surface = "effective"
	aux_image=null
	peak_update=-1
	palette.clear()
	for id in ed.map.terrain_defs:
		palette[id] = Color(String(ed.map.terrain_defs[id].get("color","#808080")))
	var w: int = source.width
	var h: int = source.height
	terrain_image = Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	if added.is_empty():
		height_bytes.resize(w*h)
		var heights: PackedInt32Array = source.heights
		for i in heights.size(): height_bytes[i] = heights[i]
		height_image = Image.create_from_data(w,h,false,Image.FORMAT_R8,height_bytes)
		for y in h:
			for x in w:
				_write_terrain(Vector2i(x,y))
	else:
		# 古い地図は新しい枠にすべて入る。外周は空白で始め、筆のマスだけを描く。
		var rect := Rect2i(Vector2i.ZERO, old_colors.get_size())
		terrain_image.fill(Color.TRANSPARENT)
		terrain_image.blit_rect(old_colors, rect, shift)
		height_image = Image.create_empty(w,h,false,Image.FORMAT_R8)
		height_image.fill(Color8(source.sea if fill_height < 0 else fill_height,0,0))
		height_image.blit_rect(old_height, rect, shift)
		var old_ground := Image.create_from_data(rect.size.x,rect.size.y,false,Image.FORMAT_R8,height_bytes)
		var ground := Image.create_empty(w,h,false,Image.FORMAT_R8)
		ground.blit_rect(old_ground,rect,shift)
		height_bytes = ground.get_data()
		for cell: Vector2i in added:
			var moved := cell + shift
			if source.in_bounds(moved): _write_terrain(moved)
	terrain_texture = ImageTexture.create_from_image(terrain_image)
	tile_size=maxi(32,nearest_po2(ceili(maxi(w,h)/8.0)))
	tile_shift=roundi(log(tile_size)/log(2.0))
	tile_cols=ceili(float(w)/tile_size)
	var tiles:Array[Image]=[]
	tile_max.resize(tile_cols*ceili(float(h)/tile_size))
	tile_max.fill(-1)
	for i in tile_max.size():tiles.append(height_tile(i))
	height_texture=Texture2DArray.new()
	height_texture.create_from_images(tiles)
	material.set_shader_parameter("height_shift",tile_shift)
	material.set_shader_parameter("height_columns",tile_cols)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var a := Vector2.ZERO
	var b := Vector2.RIGHT
	var c := Vector2.ONE
	var d := Vector2.DOWN
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([a,b,c,d,b,c,c,b,c,d,d,c])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([a,a,a,a,b,b,c,c,Vector2(2,0),Vector2(2,0),Vector2(2,1),Vector2(2,1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3,4,5,6,4,6,7,8,9,10,8,10,11])
	var tile := ArrayMesh.new()
	tile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = tile
	batch.instance_count = 1
	batch.set_instance_transform_2d(0,Transform2D.IDENTITY)
	var extent := float(w+h+512) * maxf(ed.tileset.tile_w, ed.TOP_CELL)
	batch.custom_aabb = AABB(Vector3(-extent,-extent,-1),Vector3(2*extent,2*extent,2))
	multimesh = batch
	material.set_shader_parameter("terrain",terrain_texture)
	material.set_shader_parameter("elevation",height_texture)
	material.set_shader_parameter("dimensions",Vector2i(w,h))
	material.set_shader_parameter("tile_half",Vector2(ed.tileset.tile_w,ed.tileset.tile_h)*0.5)
	material.set_shader_parameter("step_px",float(ed.view.step))
	material.set_shader_parameter("top_cell",float(ed.TOP_CELL))
	material.set_shader_parameter("origin",ed.view.off)

func _write_terrain(c: Vector2i) -> void:
	art.write(c)
	var i: int = c.y*source.width+c.x
	var hole: bool = source.is_void(c)
	terrain_image.set_pixelv(c,Color.TRANSPARENT if hole else palette.get(source.cover.get(i, source.terrain[i]), Color.GRAY))
	if _top_image != null:
		_write_top(c)
		_top_dirty = true
	height_bytes[i] = 0 if hole else source.heights[i]

func _write_top(c: Vector2i) -> void:
	var i: int = source.idx(c)
	var id: String = source.terrain[i] if _top_surface == "ground" else source.cover.get(i, "")
	_top_image.set_pixelv(c, Color.TRANSPARENT if source.is_void(c) else palette.get(id, TopView.NO_COVER))


# 真上の色だけ切り替える。斜め画面と戦闘は常に覆いを含む地形を使う。
func surface_texture(surface: String) -> ImageTexture:
	if surface == "effective": return terrain_texture
	if _top_surface != surface or _top_image == null:
		_top_surface = surface
		_top_image = Image.create_empty(source.width, source.height, false, Image.FORMAT_RGBA8)
		for y in source.height:
			for x in source.width: _write_top(Vector2i(x, y))
		_top_texture = ImageTexture.create_from_image(_top_image)
		_top_dirty = false
	elif _top_dirty:
		_top_texture.update(_top_image)
		_top_dirty = false
	return _top_texture

# 等倍へ戻ると従来の詳しい地形描画を再開する。
func sync(ed) -> void:
	var show_small: bool = ed.map != null and ed.camera.zoom.x < DETAIL_ZOOM
	var detailed_top:bool=ed.map!=null and ed.view_mode=="top" and ed.display.flags!=0
	show_small=show_small or detailed_top
	var quick:bool=ed.map!=null and ed.mode in ["height","terrain"] and ed.selection_extras.quick()
	only_mask = quick and not show_small
	show_small=show_small or quick
	if show_small:
		var rebuilt: bool = source != ed.map
		if rebuilt: _build(ed)
		var iso: bool = ed.view_mode == "iso"
		var mode := TopView.display_for(ed, not iso)
		var top_variants: bool = source.has_tile_variants and mode in ["terrain","terrain_flat"] and ed._height_ui.settings.top_surface == "effective"
		material.set_shader_parameter("top_variant_art", top_variants)
		if iso or top_variants: art.bind(material)
		blends.bind(material, ed.map.show_terrain_blend and mode in ["terrain","terrain_flat"] and (iso or ed._height_ui.settings.top_surface == "effective"))
		material.set_shader_parameter("terrain", surface_texture("effective" if iso else ed._height_ui.settings.top_surface))
		if rebuilt or not visible or iso != _iso or mode != _mode:
			if iso and multimesh.instance_count != source.width*source.height:
				multimesh.instance_count = source.width*source.height
				for i in multimesh.instance_count:
					multimesh.set_instance_transform_2d(i,Transform2D.IDENTITY)
			_iso = iso
			multimesh.visible_instance_count = -1 if iso else 1
			_mode = mode
			material.set_shader_parameter("iso",iso)
			material.set_shader_parameter("display_mode", maxi(0, TopView.DISPLAY_MODES.find(mode)))
		material.set_shader_parameter("quick_mask",quick)
		material.set_shader_parameter("only_mask",only_mask)
		if quick:
			ed.selection_extras.mask_gpu.sync(ed.selection_mask);ed.selection_extras.mask_gpu.bind(material)
		z_index=2 if only_mask else 0
		ed.view.visible=only_mask and iso
		ed.top_view.visible=(only_mask and not iso) or detailed_top and ed.camera.zoom.x>=DETAIL_ZOOM
		if ed.top_view.visible:ed.top_view.z_index=1
		if not only_mask and not ed.top_view.visible:
			_auto_layer.sync(ed.view, not iso, ed.TOP_CELL, ed.revision, ed.view.off if iso else Vector2.ZERO, 1.0)
		else: _auto_layer.hide()
		bind_marks(ed,material)
	elif visible and ed.map != null:
		ed.view.visible = ed.view_mode == "iso"
		ed.top_view.visible = ed.view_mode == "top"
	visible = show_small

# 空白の変更では地形画像の透明度だけを更新し、高さとその分割画像をそのまま使う。
func update_footprint(cells: Array[Vector2i]) -> void:
	if cells.is_empty(): return
	geometry_revision += 1
	var dirty := Rect2i(cells[0],Vector2i.ONE)
	for cell in cells:
		_write_terrain(cell)
		dirty = dirty.merge(Rect2i(cell,Vector2i.ONE))
	blends.refresh_cells(cells,dirty)
	terrain_texture.update(terrain_image)
	last_update_cells = cells.size()
	update_count += 1


# 背景全面の地形だけが変わった。高さの分割画像はそのまま使用する。
func update_ground(ground: Variant) -> void:
	blends.refresh(Rect2i(0,0,source.width,source.height))
	var uniform: bool = ground is String and source.cover.is_empty() and source.side.is_empty() and not source.void_cells.has(1)
	if uniform:
		var color: Color = palette.get(ground, Color.GRAY)
		terrain_image.fill(color)
		if _top_image != null and _top_surface == "ground":
			_top_image.fill(color)
			_top_dirty = true
		art.fill_ground()
	else:
		for y in source.height:
			for x in source.width: _write_terrain(Vector2i(x, y))
	terrain_texture.update(terrain_image)
	last_update_cells = source.width * source.height
	update_count += 1

func update_cells(cells: Array[Vector2i], terrain_changed: bool) -> void:
	var heights: PackedInt32Array = source.heights
	var width: int = source.width
	var dirty:=Rect2i(cells[0],Vector2i.ONE)
	var height_dirty := Rect2i()
	for cell in cells:
		dirty=dirty.expand(cell).merge(Rect2i(cell,Vector2i.ONE))
		var i := cell.y*width+cell.x
		var level := heights[i]
		if height_image.get_pixelv(cell).r8 != level:
			height_image.set_pixelv(cell,Color8(level,0,0))
			var pixel := Rect2i(cell,Vector2i.ONE)
			height_dirty = height_dirty.merge(pixel) if height_dirty.has_area() else pixel
		height_bytes[i] = 0 if source.is_void(cell) else level
	if not terrain_changed and art.cells != null:
		for cell in cells: art.write(cell)
	if terrain_changed:
		for cell in cells: _write_terrain(cell)
		terrain_texture.update(terrain_image)
	blends.refresh_cells(cells,dirty)
	if height_dirty.has_area():
		upload_tiles(height_dirty)
	last_update_cells = cells.size()
	update_count += 1


# 種または固定した絵を変えたときは、上面・崖の素材と隣の縁を同期する。
func refresh_tile_variants(rect: Rect2i) -> void:
	if source == null: return
	var bounds := Rect2i(0,0,source.width,source.height)
	var dirty := rect.intersection(bounds) if rect.has_area() else bounds
	if art.cells != null:
		for y in range(dirty.position.y,dirty.end.y):
			for x in range(dirty.position.x,dirty.end.x): art.write(Vector2i(x,y))
	blends.refresh(dirty)
	queue_redraw()


# 高さだけの筆はC++から届いた矩形を一括転送する。
func update_height_patch(rect: Rect2i, bytes: PackedByteArray, changed_count: int) -> void:
	blends.refresh(rect)
	var patch := Image.create_from_data(rect.size.x,rect.size.y,false,Image.FORMAT_R8,bytes)
	height_image.blit_rect(patch,Rect2i(Vector2i.ZERO,rect.size),rect.position)
	upload_tiles(rect)
	if rect.get_area() <= 256 or not source.void_cells.is_empty():
		for y in rect.size.y:
			for x in rect.size.x:
				var cell := rect.position + Vector2i(x,y)
				height_bytes[cell.y*source.width+cell.x] = 0 if source.is_void(cell) else bytes[y*rect.size.x+x]
	else: height_bytes = height_image.get_data()
	last_update_cells = changed_count
	update_count += 1

# Both panes sample the same flags. Editing a cell updates its source rectangle once.
func bind_marks(ed,mat:ShaderMaterial) -> void:
	var flags:int=ed.display.flags
	mat.set_shader_parameter("overlay_flags",flags)
	if flags==0 and ed.height_display_mode!="slope":return
	var size:=Vector2i(source.width,source.height)
	var bounds:=Rect2i(Vector2i.ZERO,size)
	var dirty:Rect2i=ed.display.aux_dirty.intersection(bounds)
	if aux_image==null or ed.display.aux_reset:
		dirty=bounds
		if aux_image==null:aux_image=Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	if dirty.has_area():
		for y in range(dirty.position.y,dirty.end.y):
			for x in range(dirty.position.x,dirty.end.x):
				var c:=Vector2i(x,y)
				var i:=y*size.x+x
				var bits:=int(not source._open(c))
				if i<ed.mask.size() and ed.mask[i]!=0:bits|=2
				if source.edge[i]==1:bits|=4
				if source.is_void(c):bits|=8
				aux_image.set_pixelv(c,Color8(bits,source.borders.horizontal.get(i,0),source.borders.vertical.get(i,0),255))
		if aux_texture==null or aux_texture.get_size()!=Vector2(size):aux_texture=ImageTexture.create_from_image(aux_image)
		else:aux_texture.update(aux_image)
		ed.display.aux_reset=false
		ed.display.aux_dirty=Rect2i()
	if flags&1 and peak_update!=update_count:
		cached_peak = 0
		for i in tile_max.size():
			if tile_max[i] < 0:
				var values := height_tile(i).get_data()
				values.sort()
				tile_max[i] = values[-1]
			cached_peak = maxi(cached_peak,tile_max[i])
		peak_update=update_count
	mat.set_shader_parameter("overlay_data",aux_texture)
	mat.set_shader_parameter("highest",float(cached_peak))
	mat.set_shader_parameter("contour_interval",ed.display.contour_step)
	mat.set_shader_parameter("walk_step",int(ed.data.rules.max_step))
	mat.set_shader_parameter("visual_step",int(source.visual_threshold))

func height_tile(i:int) -> Image:
	var start:=Vector2i(i%tile_cols,i/tile_cols)*tile_size
	var area:=Rect2i(start,Vector2i.ONE*tile_size).intersection(Rect2i(Vector2i.ZERO,height_image.get_size()))
	var tile:=Image.create_empty(tile_size,tile_size,false,Image.FORMAT_R8)
	tile.blit_rect(height_image,area,Vector2i.ZERO)
	return tile

func upload_tiles(rect:Rect2i) -> void:
	geometry_revision += 1
	var first:=rect.position/tile_size
	var last:=(rect.end-Vector2i.ONE)/tile_size
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var index:=y*tile_cols+x
			tile_max[index] = -1
			height_texture.update_layer(height_tile(index),index)
