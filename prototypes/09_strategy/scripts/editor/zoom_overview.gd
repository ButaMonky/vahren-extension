# 縮小表示は一マス一画素の地形と高さを共有する。編集中は変化した画素だけを書き換える。
extends MultiMeshInstance2D

const DETAIL_ZOOM := 0.5
var source
var terrain_image: Image
var height_bytes := PackedByteArray()
var height_image: Image
var terrain_texture: ImageTexture
var height_texture: ImageTexture
var palette := {}
var last_update_ms := 0.0
var last_update_cells := 0
var update_count := 0
var _mode := ""
var _iso := false

func _init() -> void:
	hide()
	material = ShaderMaterial.new()
	material.shader = preload("overview.gdshader")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

# 天面と二つの側面をGPUで各マスに繰り返し描く。
func _build(ed) -> void:
	source = ed.map
	palette.clear()
	for id in ed.data.terrains:
		palette[id] = Color(String(ed.data.terrains[id].get("color","#808080")))
	var w: int = source.width
	var h: int = source.height
	terrain_image = Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	height_bytes.resize(w*h)
	var heights: PackedInt32Array = source.heights
	for i in heights.size(): height_bytes[i] = heights[i]
	height_image = Image.create_from_data(w,h,false,Image.FORMAT_R8,height_bytes)
	for y in h:
		for x in w:
			_write_terrain(Vector2i(x,y))
	terrain_texture = ImageTexture.create_from_image(terrain_image)
	height_texture = ImageTexture.create_from_image(height_image)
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
	batch.instance_count = w*h
	for i in batch.instance_count:
		batch.set_instance_transform_2d(i,Transform2D.IDENTITY)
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
	var i: int = c.y*source.width+c.x
	terrain_image.set_pixelv(c,Color.TRANSPARENT if source.is_void(c) else palette.get(source.terrain[i],Color.GRAY))

# 等倍へ戻ると従来の詳しい地形描画を再開する。
func sync(ed) -> void:
	var show_small: bool = ed.map != null and ed.camera.zoom.x < DETAIL_ZOOM
	if show_small:
		var rebuilt: bool = source != ed.map
		if rebuilt: _build(ed)
		var iso: bool = ed.view_mode == "iso"
		var mode: String = ed.height_display_mode if not iso and ed.mode == "height" else "terrain"
		if rebuilt or not visible or iso != _iso or mode != _mode:
			_iso = iso
			multimesh.visible_instance_count = -1 if iso else 1
			_mode = mode
			material.set_shader_parameter("iso",iso)
			material.set_shader_parameter("display_mode",maxi(0,["terrain","gray","bands","shade","slope"].find(mode)))
		ed.view.hide()
		ed.top_view.hide()
	elif visible and ed.map != null:
		ed.view.visible = ed.view_mode == "iso"
		ed.top_view.visible = ed.view_mode == "top"
	visible = show_small

func update_cells(cells: Array[Vector2i], terrain_changed: bool) -> void:
	var heights: PackedInt32Array = source.heights
	var width: int = source.width
	for cell in cells:
		var i := cell.y*width+cell.x
		height_bytes[i] = heights[i]
	if terrain_changed:
		for cell in cells: _write_terrain(cell)
		terrain_texture.update(terrain_image)
	height_image.set_data(width,source.height,false,Image.FORMAT_R8,height_bytes)
	height_texture.update(height_image)
	last_update_cells = cells.size()
	update_count += 1


# 高さだけの筆はC++から届いた矩形を一括転送する。
func update_height_patch(rect: Rect2i, bytes: PackedByteArray, changed_count: int) -> void:
	var patch := Image.create_from_data(rect.size.x,rect.size.y,false,Image.FORMAT_R8,bytes)
	height_image.blit_rect(patch,Rect2i(Vector2i.ZERO,rect.size),rect.position)
	height_texture.update(height_image)
	height_bytes = height_image.get_data()
	last_update_cells = changed_count
	update_count += 1
