# なじませる縁の絵を真上と斜めで共有する。地図には絵の番号だけを置き、
# 一筆で変わったマスと隣の分割画像だけを転送する。
extends RefCounted

const Blend := preload("../terrain_blend.gd")
const SIDE := 16
const COLUMNS := 32
var sampler
var source
var _tiles
var _defs: Dictionary
var _indices: Array[Image] = []
var _index_tex: Texture2DArray
var _block := 64
var _cols := 1
var _patterns := {}
var _atlas: Image
var _atlas_tex: ImageTexture
var _atlas_changed := false
var _count := 0
var _top_textures := {}


# 地図や世界の設定を切り替えたときは各投影の素材番号を合わせ直す。
func setup(map, tiles) -> void:
	if source == map and _tiles == tiles and is_same(_defs, map.terrain_defs): return
	source = map
	_tiles = tiles
	_defs = map.terrain_defs
	sampler = Blend.new()
	sampler.setup(map, tiles)
	_indices.clear()
	_index_tex = null
	_patterns.clear()
	_top_textures.clear()
	_atlas = null
	_atlas_tex = null
	_count = 0


# 通常倍率の真上画面は見えている縁だけを四角形として描く。
func texture_at(cell: Vector2i) -> Texture2D:
	var image: Image = sampler.top_overlay_for(cell)
	if image == null: return null
	var key := image.get_instance_id()
	if not _top_textures.has(key): _top_textures[key] = ImageTexture.create_from_image(image)
	return _top_textures[key]


# 境目の組み合わせが増えたときだけ画像を追加する。番号0は透明。
func _number(cell: Vector2i) -> int:
	var image: Image = sampler.top_overlay_for(cell)
	if image == null: return 0
	var key := image.get_instance_id()
	if _patterns.has(key): return _patterns[key]
	var i := _patterns.size() + 1
	var at := Vector2i(i % COLUMNS, i / COLUMNS) * SIDE
	if _atlas == null or at.y >= _atlas.get_height():
		var grown := Image.create_empty(COLUMNS*SIDE, maxi(SIDE, nearest_po2(at.y+SIDE)), false, Image.FORMAT_RGBA8)
		if _atlas != null: grown.blit_rect(_atlas, Rect2i(Vector2i.ZERO,_atlas.get_size()), Vector2i.ZERO)
		_atlas = grown
	if image.get_size() != Vector2i(SIDE,SIDE):
		image = image.duplicate() as Image
		image.resize(SIDE,SIDE,Image.INTERPOLATE_NEAREST)
	_atlas.blit_rect(image, Rect2i(0,0,SIDE,SIDE), at)
	_atlas_changed = true
	_patterns[key] = i
	return i


# 画像の番号を地図一枚分用意する。単色の地図なら地形境界の探索を省く。
func _build() -> void:
	var size := Vector2i(source.width,source.height)
	_allocate_indices(size)
	_index_tex = Texture2DArray.new()
	_index_tex.create_from_images(_indices)
	if not source.cover.is_empty() or source.terrain.count(source.terrain[0]) != source.terrain.size():
		refresh(Rect2i(Vector2i.ZERO,size))


# 寸法に合わせて、素材番号を入れる分割画像を用意する。
func _allocate_indices(size: Vector2i) -> void:
	_indices.clear()
	_block = maxi(32,nearest_po2(ceili(float(maxi(size.x,size.y))/8.0)))
	_cols = ceili(float(size.x)/_block)
	for i in _cols * ceili(float(size.y)/_block):
		_indices.append(Image.create_empty(_block,_block,false,Image.FORMAT_RF))


# 旧地面の境目を画像のまま移し、足場の変化したマスとその隣だけを調べる。
func grow(map, tiles, shift: Vector2i, marks: Dictionary) -> void:
	if _indices.is_empty() or _tiles != tiles or _defs != map.terrain_defs or (map.has_tile_variants and shift != Vector2i.ZERO):
		setup(map,tiles)
		return
	var prior: Image
	if _count > 0:
		prior = Image.create_empty(source.width,source.height,false,Image.FORMAT_RF)
		for i in _indices.size():
			var dest := Vector2i(i%_cols,i/_cols)*_block
			prior.blit_rect(_indices[i],Rect2i(Vector2i.ZERO,_indices[i].get_size()),dest)
	source = map
	_defs = map.terrain_defs
	sampler.use_grown_map(map)
	_allocate_indices(Vector2i(map.width,map.height))
	if prior != null:
		for i in _indices.size():
			var origin := Vector2i(i%_cols,i/_cols)*_block
			_indices[i].blit_rect(prior,Rect2i(Vector2i.ZERO,prior.get_size()),shift-origin)
	_index_tex = Texture2DArray.new()
	_index_tex.create_from_images(_indices)
	var changed: Array[Vector2i] = []
	var rect := Rect2i()
	for cell: Vector2i in marks:
		var moved := cell+shift
		if not map.in_bounds(moved): continue
		changed.append(moved)
		var pixel := Rect2i(moved,Vector2i.ONE)
		rect = rect.merge(pixel) if rect.has_area() else pixel
	refresh_cells(changed,rect)


# 絵が同じマスと、転送済みの分割画像は二度更新しない。
func _write(cell: Vector2i, dirty: Dictionary) -> void:
	var layer := (cell.y/_block)*_cols + cell.x/_block
	var u := cell.x % _block
	var v := cell.y % _block
	var old := int(_indices[layer].get_pixel(u,v).r)
	var next := _number(cell)
	if old == next: return
	_count += int(next != 0) - int(old != 0)
	_indices[layer].set_pixel(u,v,Color(next,0,0,1))
	dirty[layer] = true


# 離れた変更点の間は調べず、同じ画像に入った変更を一括転送する。
func refresh_cells(cells: Array[Vector2i], rect: Rect2i) -> void:
	if _indices.is_empty() or cells.is_empty(): return
	if rect.get_area() <= cells.size():
		refresh(rect)
		return
	var neighbors := {}
	var bounds := Rect2i(0,0,source.width,source.height)
	for cell in cells:
		var near := Rect2i(cell,Vector2i.ONE).grow(1).intersection(bounds)
		for y in range(near.position.y,near.end.y):
			for x in range(near.position.x,near.end.x): neighbors[Vector2i(x,y)] = true
	var dirty := {}
	for cell: Vector2i in neighbors: _write(cell,dirty)
	for i in dirty: _index_tex.update_layer(_indices[i],i)


# 地面・覆い・空白・高低差が変わると隣の絵の縁まで再検査する。
func refresh(rect: Rect2i) -> void:
	if _indices.is_empty() or not rect.has_area(): return
	var bounds := Rect2i(0,0,source.width,source.height)
	var region := rect.grow(1).intersection(bounds)
	var dirty := {}
	if (region == bounds or region.get_area() >= 1024) and source.cover.is_empty() and source.terrain.count(source.terrain[0]) == source.terrain.size():
		if _count == 0: return
		for i in _indices.size():
			_indices[i].fill(Color(0,0,0,1))
			dirty[i] = true
		_count = 0
	else:
		for y in range(region.position.y,region.end.y):
			for x in range(region.position.x,region.end.x):
				_write(Vector2i(x,y),dirty)
	for i in dirty: _index_tex.update_layer(_indices[i],i)


# 二画面は同じ画像を参照する。片方だけが表示されても状態が独立して更新される。
func bind(mat: ShaderMaterial, enabled: bool) -> void:
	if enabled and _index_tex == null: _build()
	mat.set_shader_parameter("blend_active",enabled and _count > 0)
	if not enabled or _count == 0: return
	if _atlas_changed:
		if _atlas_tex == null or _atlas_tex.get_size() != Vector2(_atlas.get_size()):
			_atlas_tex = ImageTexture.create_from_image(_atlas)
		else: _atlas_tex.update(_atlas)
		_atlas_changed = false
	mat.set_shader_parameter("blend_indices",_index_tex)
	mat.set_shader_parameter("blend_atlas",_atlas_tex)
	mat.set_shader_parameter("blend_block",_block)
	mat.set_shader_parameter("blend_columns",_cols)
