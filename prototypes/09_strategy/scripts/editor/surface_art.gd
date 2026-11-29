# 二画面・縮小用。素材を共有の画像に詰め、地図には各マスの三つの絵の番号だけを置く。
extends RefCounted

const Tiles := preload("../tileset.gd")
const SIZE := 16
const COLUMNS := 32
var cells: Image
var atlas: Image
var cells_tex: ImageTexture
var atlas_tex: ImageTexture
var source
var tiles: Tiles
var sampler
var definitions := false
var _patterns := {}
var _dirty := false
var _atlas_dirty := false


func setup(map, tileset: Tiles, blend_sampler) -> void:
	source = map
	tiles = tileset
	sampler = blend_sampler
	for def: Dictionary in map.terrain_defs.values():
		if def.get("lip_enabled", false) or not String(def.get("cliff_tile", "")).is_empty():
			definitions = true
			break


func needed() -> bool:
	return source.has_tile_variants or definitions or not source.cover.is_empty() or not source.side.is_empty()


func _prepare() -> void:
	cells = Image.create_empty(source.width, source.height, false, Image.FORMAT_RGBAF)
	var rows := ceili((2.0 + tiles.layer_ids.size() * 4) / COLUMNS)
	atlas = Image.create_empty(COLUMNS * SIZE, rows * SIZE, false, Image.FORMAT_RGBA8)
	var standard := tiles.cliff_pattern.duplicate() as Image
	standard.resize(SIZE, SIZE, Image.INTERPOLATE_NEAREST)
	_put(1, standard)
	for y in source.height:
		for x in source.width: write(Vector2i(x, y))


func _put(index: int, img: Image) -> void:
	var pos := Vector2i(index % COLUMNS, index / COLUMNS) * SIZE
	atlas.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), pos)
	_atlas_dirty = true


# 斜めタイルのひし形を正方形に戻し、マス内の座標で引けるようにする。
func _pattern(layer: int, kind: int) -> int:
	var index := 2 + layer * 3 + kind if kind < 3 else 2 + tiles.layer_ids.size()*3 + layer
	if _patterns.has(index): return index
	var tile: Image = tiles.layer_tiles[layer][15]
	var img: Image
	if kind == 0:
		img = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		for y in SIZE:
			for x in SIZE:
				var fx := (x - y) / float(SIZE)
				var fy := (x + y + 1) / float(SIZE)
				var pos := Vector2i(int((1 + fx) * tile.get_width() / 2), int(fy * tile.get_height() / 2))
				var pixel := tile.get_pixelv(pos)
				if pixel.a < 0.5:
					# ひし形の輪郭は透明画素と接するため、一画素だけ内側を採る。
					pos += (tile.get_size() / 2 - pos).sign()
					pixel = tile.get_pixelv(pos)
				img.set_pixel(x, y, pixel)
	elif kind == 3:
		img = sampler.top_variant_image(layer)
		if img.get_size() != Vector2i(SIZE,SIZE):
			img = img.duplicate() as Image
			img.resize(SIZE,SIZE,Image.INTERPOLATE_NEAREST)
	else:
		img = Tiles.face_pattern(tile, kind == 2)
		img.resize(SIZE, SIZE, Image.INTERPOLATE_NEAREST)
	_put(index, img)
	_patterns[index] = true
	return index


func write(c: Vector2i) -> void:
	if cells == null: return
	var i: int = source.idx(c)
	var top: String = source.effective_terrain_at(c)
	var def: Dictionary = source.terrain_defs.get(top, {})
	var side: Dictionary = source.terrain_defs.get(source.side_terrain_at(c), {})
	var cliff: String = side.get("cliff_tile", "")
	var lip: String = def.get("lip_tile", "")
	var top_layer := tiles.layer_of(top)
	var variant := -1
	if source.has_tile_variants:
		variant = sampler.variant_layer(c)
		cliff = source.variant_tile_at(c,"cliff",cliff)
	var painted: bool = source.cover.has(i) or source.side.has(i)
	var top_art := _pattern(top_layer, 0) if source.cover.has(i) else 0
	if variant >= 0: top_art = _pattern(variant,3)
	var side_art := 1 if painted or def.get("lip_enabled", false) else 0
	if tiles.layer_ids.has(cliff): side_art = _pattern(tiles.layer_ids.find(cliff), 1)
	var lip_art := 0
	if def.get("lip_enabled", false):
		var layer := top_layer if lip.is_empty() else tiles.layer_ids.find(lip)
		if layer >= 0: lip_art = _pattern(layer, 2)
	var flags: int = source.edge[i] | (int(source.borders.horizontal.get(i, 0)) << 1) | (int(source.borders.vertical.get(i, 0)) << 3)
	if variant >= 0: flags |= 64
	cells.set_pixelv(c, Color(top_art, side_art, lip_art, flags))
	_dirty = true


func bind(mat: ShaderMaterial) -> void:
	var active := needed()
	mat.set_shader_parameter("surface_art", active)
	if not active: return
	if cells == null: _prepare()
	if _dirty:
		if cells_tex == null: cells_tex = ImageTexture.create_from_image(cells)
		else: cells_tex.update(cells)
		_dirty = false
	if _atlas_dirty:
		if atlas_tex == null: atlas_tex = ImageTexture.create_from_image(atlas)
		else: atlas_tex.update(atlas)
		_atlas_dirty = false
	mat.set_shader_parameter("surface_cells", cells_tex)
	mat.set_shader_parameter("surface_atlas", atlas_tex)
	mat.set_shader_parameter("visual_step", source.visual_threshold)


# 覆い・側面のない単一地形は同じ素材を共有する。個別の境界線があればその印を保つ。
func fill_ground() -> void:
	if cells == null: return
	if source.has_tile_variants or not source.borders.horizontal.is_empty() or not source.borders.vertical.is_empty() or source.edge.has(1):
		for y in source.height:
			for x in source.width: write(Vector2i(x, y))
	else:
		write(Vector2i.ZERO)
		cells.fill(cells.get_pixel(0, 0))
