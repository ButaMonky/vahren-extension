# 本当の傾斜で地図を描く（クォータービュー）。
#
# 考え方
#  - マスの4つの角（上・右・下・左）それぞれに高さを持たせ、ひし形をその高さに合わせて傾けて描く
#  - 角の高さ = その角に集まる4マスのうち「自分から登れる差（max_step）以内」のマスの高さの平均
#      → 登れる差の隣とは角がそろってなめらかな斜面に、登れない差の隣とは角が離れて崖になる
#  - 水のマスは平ら（角の高さ = 自分の高さ）。登れる差で水につながる陸の角は水面の高さにそろえる（なだらかな岸）
#  - 「岸の形」が 1（段差を残す）のマスは、差が小さくても隣とつながず段差にする
#  - 手前左・手前右の辺で、自分の角が手前のマスより高ければ、その間に面を描く
#      差が登れない大きさなら崖の模様、小さければ土手（地形の色を暗くした面）、水なら滝
#  - 地形の模様は、平らなひし形を「アトラス」（1枚の大きな画像）に組み立てておき、
#    傾けた三角形にその画像を貼る（GPU が引き伸ばして描く）
#  - 斜面は光の当たり方で明るさを変える（画面の左上から光が来る）
#  - 深度の絵（各点の奥行き＝地図の x + y）も同じ形で描く。ユニットの隠れ判定に使う
#
# 試作08 から、重い所（角の高さ・岸・模様・描く三角形づくり）は C++ の TerrainNative（native/core/terrain_mesh.*）が行う。
# このファイルは窓口：素材を C++ に渡し、模様の絵（テクスチャ）を作り、表示側からの問い合わせに答える。
# 小さな飾り（草・花・石）をまくのは軽いので、ここ（GDScript）のまま。
extends RefCounted

const TilesetRes := preload("res://scripts/tileset.gd")

const BASE_H := -6.0                 # 地図の外（台の下）の高さ
const DEPTH_BIAS := 16.0             # 深度の絵に書く値を正の数にするための足し算

var native                           # TerrainNative（C++）
var cliff_tex: ImageTexture
var waterfalls: Array = []           # {"pts": PackedVector2Array（画面）, "x","y","shade","colors","da","db"}
var decos: Array = []
var ring := 6

var _standard_cliff := 0
var _side_textures := {}
var _face_artwork := {}              # 崖・縁の素材IDと用途 → 描画用の番号
var _lip_textures := {}
var terrain_blend := preload("res://scripts/terrain_blend.gd").new()
var _blend_images := {}              # 色のアトラス。部分更新で変更外の模様を保持する
var _blend_enabled := true
var _map
var _ts: TilesetRes
var _hw := 16
var _hh := 8
var _px := 2.0                       # 高さ1単位の画面上のピクセル
var _tex_kind: Array = []            # テクスチャの番号 → [種類, 区画]（種類 0=模様 1=岸の模様 2=岸の形）
var _textures: Array = []            # テクスチャの番号 → ImageTexture
var _chunk_tex := {}                 # [種類, 区画] → ImageTexture
var windowed_chunks := false
var surface_height_ceiling := 0         # 現在の描画器が扱う地形の上限。高くした地面は随時加える。
var _shore_images_needed := true
var _chunk_bases := PackedInt32Array()
var _prepared_chunks := Rect2i()
# 退避した描画命令が参照する素材の寿命。
var texture_epoch := 0
var _released := {}
var _visible_chunks := {}
var _recent_capacity := 0
var _uniform_images := {}
var _decorated_cells := Rect2i()
var _decoration_guard := 0
var fixed_decos := false
var surface_revision := 0


func _render_flags(i: int) -> int:
	return _map.edge[i] | (0 if _map.void_cells.is_empty() else _map.void_cells[i]<<1) | (int(_map.borders.horizontal.get(i,0))<<2) | (int(_map.borders.vertical.get(i,0))<<4)

func proj(cx: float, cy: float, h: float) -> Vector2:
	return Vector2((cx - cy) * _hw, (cx + cy) * _hh - h * _px)


func setup(p_map, p_ts: TilesetRes, _climb: int) -> void:
	_map = p_map
	# 草の位置だけはテクスチャより小さい。保有量を制限し、それ以上は従来の窓方式で扱う。
	fixed_decos = windowed_chunks and _map.width * _map.height <= 262144
	surface_revision += 1
	_ts = p_ts
	terrain_blend.setup(_map,_ts)
	_blend_images.clear()
	_floor_alpha.clear()
	_chunk_tex.clear()
	_prepared_chunks = Rect2i()
	_released.clear()
	_visible_chunks.clear()
	_recent_capacity = 0
	_uniform_images.clear()
	if windowed_chunks:
		decos.clear()
	_decorated_cells = Rect2i()
	_decoration_guard = 0
	_blend_enabled = _map.show_terrain_blend
	_hw = _ts.tile_w / 2
	_hh = _ts.tile_h / 2
	_px = float(_ts.step_px)
	native = ClassDB.instantiate("TerrainNative")
	var n: int = _map.width * _map.height
	var layers := PackedInt32Array()
	layers.resize(n)
	var by_id := {}
	var terrain: Array[String] = _map.terrain
	var cover: Dictionary = _map.cover
	for i in n:
		var key: String = cover.get(i,terrain[i])
		if not by_id.has(key): by_id[key] = _ts.layer_of(key)
		layers[i] = by_id[key]
	var liquid := PackedByteArray()
	var tiles: Array = []
	_shore_images_needed = not windowed_chunks
	for l in _ts.layer_tiles.size():
		var is_liquid: bool = _ts.layer_liquid[l]
		liquid.append(int(is_liquid))
		if is_liquid and not _shore_images_needed and layers.has(l):
			_shore_images_needed = true
		for bits in 16:
			var img: Image = _ts.layer_tiles[l][bits]
			img.convert(Image.FORMAT_RGBA8)
			tiles.append(img.get_data())
	var flags: PackedByteArray = _map.edge
	var borders: PackedByteArray = _map.borders.packed(flags.size())
	if not _map.void_cells.is_empty() or not borders.is_empty():
		flags = flags.duplicate()
		for i in flags.size(): flags[i]=_render_flags(i)
	native.setup(_map.width, _map.height, _ts.tile_w, _ts.tile_h, _px, _map.visual_threshold, ring, _map.heights, layers, flags, liquid, tiles)
	if _map.has_tile_variants:
		var all := PackedInt32Array()
		all.resize(n)
		for i in n: all[i] = i
		_set_shore_art(all,true)
	cliff_tex = ImageTexture.create_from_image(_ts.cliff_pattern)
	# テクスチャを番号の順に並べて C++ に教える（0 = テクスチャなし）
	var base: Dictionary = native.tex_base()
	var nc: int = native.chunk_count()
	_textures.clear()
	_textures.resize(int(base["cliff"]) + 1)
	_chunk_bases = PackedInt32Array([base["atlas"], base["shore"], base["smask"]])
	if not windowed_chunks:
		for k in nc:
			_load_chunk(k)
	for l in _ts.layer_tiles.size():
		_textures[int(base["liquid"]) + l] = ImageTexture.create_from_image(_ts.layer_tiles[l][15])
	_textures[int(base["cliff"])] = cliff_tex
	# 崖と縁の素材は地形ごとに指定し、同じ絵を複数の地形で共用する。
	_side_textures.clear()
	_face_artwork.clear()
	_lip_textures.clear()
	for id: String in _map.terrain_defs:
		var definition: Dictionary = _map.terrain_defs[id]
		var side_id: String = definition.get("cliff_tile", "")
		var lip_id: String = definition.get("lip_tile", "")
		if lip_id.is_empty(): lip_id = _ts.layer_ids[_ts.layer_of(id)]
		if _ts.layer_ids.has(side_id):
			_side_textures[id] = _face_texture(side_id, false, _face_artwork)
		if definition.get("lip_enabled", false) and _ts.layer_ids.has(lip_id):
			_lip_textures[id] = _face_texture(lip_id, true, _face_artwork)
	_standard_cliff = int(base["cliff"])
	if not _map.side.is_empty() or not _map.cover.is_empty() or not _side_textures.is_empty() or not _lip_textures.is_empty() or _map.has_tile_variants:
		var styled := PackedInt32Array()
		for i in n:
			if _map.has_tile_variants or _map.side.has(i) or _map.cover.has(i) or _side_textures.has(_map.terrain[i]) or _lip_textures.has(_map.cover.get(i, _map.terrain[i])):
				styled.append(i)
		_set_faces(styled)
	_bind_textures()
	native.take_dirty_chunks()
	if windowed_chunks:
		for info: Dictionary in _ts.decos.values():
			if info.object: continue
			var limit := Vector2(info.image.get_size()) - Vector2(info.foot)
			var extent := Vector2(info.foot).abs().max(limit.abs())
			_decoration_guard = maxi(_decoration_guard, ceili((extent.x + extent.y) / minf(_hw, _hh)))
	else:
		_scatter_decos(Rect2i(0, 0, _map.width, _map.height))


func _load_chunk(k: int) -> void:
	for kind in (3 if _shore_images_needed else 1):
		_load_chunk_texture(kind, k)


func _load_chunk_texture(kind: int, k: int) -> void:
	var texture := ImageTexture.create_from_image(_chunk_image(kind, k))
	_textures[_chunk_bases[kind] + k] = texture
	_chunk_tex[Vector2i(kind, k)] = texture


# 先読みの三角形から使う全テクスチャが揃うまで描画命令を作らない。
func ready_for_tile(area: Rect2, off: Vector2) -> bool:
	var span: Vector2i = native.chunk_size() / Vector2i(_ts.tile_w, _ts.tile_h)
	var needed := _surface_chunks(area, off, span, Vector2i(_map.width, _map.height))
	var across := ceili(float(_map.width) / span.x)
	var start := Time.get_ticks_usec()
	var loaded := false
	for y in range(needed.position.y, needed.end.y):
		for x in range(needed.position.x, needed.end.x):
			var k := y * across + x
			if not _blend_images.has(k):
				_load_chunk(k)
				loaded = true
				if Time.get_ticks_usec() - start >= 1000:
					_bind_textures()
					return false
	if loaded: _bind_textures()
	return true


# 無関係な区画を破棄しただけなら、元の窓の三角形と素材はまだ使える。
func textures_valid(area: Rect2, off: Vector2, epoch: int) -> bool:
	if texture_epoch == epoch: return true
	var span: Vector2i = native.chunk_size() / Vector2i(_ts.tile_w, _ts.tile_h)
	var needed := _surface_chunks(area, off, span, Vector2i(_map.width, _map.height))
	var across := ceili(float(_map.width) / span.x)
	for y in range(needed.position.y, needed.end.y):
		for x in range(needed.position.x, needed.end.x):
			if _released.get(y * across + x, 0) > epoch: return false
	return true


# 画面の四隅を地面と高い場所へ逆投影する。
func _surface_chunks(area: Rect2, off: Vector2, span: Vector2i, size: Vector2i) -> Rect2i:
	var lo := Vector2i.MAX
	var hi := Vector2i.MIN
	for p: Vector2 in [area.position, area.end, Vector2(area.position.x, area.end.y), Vector2(area.end.x, area.position.y)]:
		for h in [BASE_H, surface_height_ceiling]:
			var offset := p - off + Vector2(0, h * _px)
			var d := offset.y / _hh
			var u := offset.x / _hw
			var cell := Vector2((d + u) * 0.5, (d - u) * 0.5)
			lo = lo.min(Vector2i(cell.floor()))
			hi = hi.max(Vector2i(cell.ceil()))
	var tiles := Rect2i(lo, hi - lo + Vector2i.ONE).grow(4).intersection(Rect2i(Vector2i.ZERO, size).grow(ring))
	var needed := Rect2i()
	if tiles.has_area():
		# draw_ring は地図外でも端の色素材を参照する。
		var first := tiles.position.clamp(Vector2i.ZERO, size - Vector2i.ONE) / span
		needed = Rect2i(first, (tiles.end - Vector2i.ONE).clamp(Vector2i.ZERO, size - Vector2i.ONE) / span - first + Vector2i.ONE)
	return needed



func prepare_surface(area: Rect2, off: Vector2) -> bool:
	if not windowed_chunks:
		return false
	var span: Vector2i = native.chunk_size() / Vector2i(_ts.tile_w, _ts.tile_h)
	var size := Vector2i(_map.width, _map.height)
	var chunks := Vector2i(ceili(float(size.x) / span.x), ceili(float(size.y) / span.y))
	var needed := _surface_chunks(area, off, span, size)
	if fixed_decos:
		if not _decorated_cells.has_area():
			_move_decorated_area(Rect2i(Vector2i.ZERO, size))
	# 等角投影の画面を丸ごと逆投影した外接矩形には、描かない四隅も入る。
	# 実際の16枚の描画命令が参照する範囲だけをまとめ、空いた枠は再入用に残す。
	var visible := {}
	var block := area.size / 4.0
	for row in 4:
		for col in 4:
			var part := Rect2(area.position + Vector2(col, row) * block, block)
			var sources := _surface_chunks(part, off, span, size)
			for y in range(sources.position.y, sources.end.y):
				for x in range(sources.position.x, sources.end.x):
					visible[y * chunks.x + x] = true
	if needed == _prepared_chunks and visible == _visible_chunks:
		return false
	_visible_chunks = visible
	_prepared_chunks = needed
	# 地図端で窓の外接矩形が縮んでも、直前の区画を一斉に捨てない。
	# 窓の外は最後に使った順で残す。
	# 縮小表示から戻った後も巨大な窓を持ち続けない。退避枠は最大224区画（通常の13×13と周囲1列）。
	_recent_capacity = maxi(_recent_capacity, mini(224, needed.grow(1).get_area()))
	var spare := maxi(0, _recent_capacity - visible.size())
	var outside := []
	for k: int in _blend_images:
		if not visible.has(k):
			outside.append(k)
	for i in maxi(0, outside.size() - spare):
		var k: int = outside[i]
		for kind in 3:
			_chunk_tex.erase(Vector2i(kind, k))
			_textures[_chunk_bases[kind] + k] = null
		_blend_images.erase(k)
		texture_epoch += 1
		_released[k] = texture_epoch
	for k: int in visible:
		if not _blend_images.has(k):
			_load_chunk(k)
		else:
			# Dictionary の挿入順を利用し、使用した画像を末尾へ送る。
			var image: Image = _blend_images[k]
			_blend_images.erase(k)
			_blend_images[k] = image
	_bind_textures()
	if not fixed_decos:
		var decoration := Rect2i(needed.position * span, needed.size * span)
		if decoration.has_area():
			decoration = decoration.grow(_decoration_guard).intersection(Rect2i(Vector2i.ZERO, size))
		_move_decorated_area(decoration)
	return true


func _face_texture(id: String, lip: bool, artwork: Dictionary) -> int:
	var key := [id, lip]
	if not artwork.has(key):
		var tile: Image = _ts.layer_tiles[_ts.layer_ids.find(id)][15]
		var pattern := TilesetRes.face_pattern(tile, lip)
		artwork[key] = _textures.size()
		_textures.append(ImageTexture.create_from_image(pattern))
	return artwork[key]


# 新しい固定素材が初めて指定された場合も、同じ描画一覧に加える。
func _bind_textures() -> void:
	var rids: Array = []
	for t in _textures: rids.append(t.get_rid() if t != null else RID())
	native.set_textures(rids)


func _set_faces(indices: PackedInt32Array) -> void:
	if indices.is_empty(): return
	var sides := PackedInt32Array()
	var lips := PackedInt32Array()
	var texture_count := _textures.size()
	for i in indices:
		var lip: int = _lip_textures.get(_map.cover.get(i, _map.terrain[i]), 0)
		var fallback := _standard_cliff if _map.side.has(i) or _map.cover.has(i) or lip != 0 else 0
		var side: int = _side_textures.get(_map.side.get(i, _map.terrain[i]), fallback)
		if _map.has_tile_variants:
			var chosen: String = _map.variant_tile_at(Vector2i(i % _map.width,i / _map.width),"cliff")
			if not chosen.is_empty() and _ts.layer_ids.has(chosen): side = _face_texture(chosen,false,_face_artwork)
		sides.append(side)
		lips.append(lip)
	native.set_faces(indices, sides, lips)
	if _textures.size() != texture_count: _bind_textures()


# 水面の位置と岸の輪郭を保ち、上面と同じ素材を水際にも使う。
func _set_shore_art(indices: PackedInt32Array, redraw: bool) -> void:
	var chosen := PackedInt32Array()
	chosen.resize(indices.size())
	for k in indices.size():
		var i := indices[k]
		chosen[k] = terrain_blend.variant_layer(Vector2i(i%_map.width,i/_map.width))
	native.set_shore_art(indices,chosen,redraw)


# 上面の絵は高さ・崖・縁とは独立。変更範囲だけを既存の区画に貼り直す。
var _floor_alpha := {}

func _solid_floor(ob: Dictionary) -> Image:
	var top: Image = preload("res://scripts/decal_art.gd").top_image(ob.def,int(ob.get("link",0)),int(ob.get("dir",0)))
	var area := top.get_width()*top.get_height()
	if area<4096 or area>65536: return null
	var key := top.get_instance_id()
	if not _floor_alpha.has(key): _floor_alpha[key] = native.floor_opaque(top)
	return top if _floor_alpha[key] else null


# 外周一マスに境界を描く地形があるときは、元の合成順を使う。
func _floor_edges(rect: Rect2i) -> bool:
	if not _blend_enabled: return false
	var width: int = _map.width
	var halo := rect.grow(1).intersection(Rect2i(0,0,width,_map.height))
	var ground: Array[String] = _map.terrain
	var checked := {}
	for y in range(halo.position.y,halo.end.y):
		for i in range(y*width+halo.position.x,y*width+halo.end.x):
			var id := ground[i]
			if checked.has(id): continue
			if terrain_blend._definition(id).width > 0.0: return true
			checked[id] = true
	return false


func _chunk_image(kind: int, k: int, dirty := Rect2i()) -> Image:
	var sz: Vector2i = native.chunk_size()
	if kind != 0:
		return Image.create_from_data(sz.x,sz.y,false,Image.FORMAT_RGBA8,native.chunk_data(kind,k))
	var tile := Vector2i(_ts.tile_w,_ts.tile_h)
	var span := sz / tile
	var across := ceili(float(_map.width)/span.x)
	var origin := Vector2i(k % across,k / across)*span
	var rect := Rect2i(origin,span).intersection(Rect2i(0,0,_map.width,_map.height))
	if not _blend_images.has(k):
		var uniform := _uniform_chunk(rect, span, tile, sz)
		if uniform != null:
			_blend_images[k] = uniform.duplicate()
			return _blend_images[k]
		_blend_images[k] = Image.create_empty(sz.x,sz.y,false,Image.FORMAT_RGBA8)
	elif dirty.has_area():
		rect = rect.intersection(dirty)
	var img: Image = _blend_images[k]
	var source := Rect2i(Vector2i.ZERO,tile)
	# 縁・積雪・更新中の部分には使わない。複数枚の重ねや透明画素は従来どおり合成する。
	if (windowed_chunks and not dirty.has_area() and rect.size==span and tile==Vector2i(32,16)
			and _map.cover.is_empty() and "decal_at" in _map and not _map.decal_at.is_empty() and native.has_method(&"decal_block") and not _floor_edges(rect)):
		var block: Array = native.decal_block(_map.decal_at,_map.width,rect,_solid_floor)
		if not block.is_empty():
			img = block[0]
			_blend_images[k] = img
			for n: int in block[1]:
				var at := Vector2i(n%span.x,n/span.x)
				img.blit_rect(terrain_blend.tile_for(origin+at,false),source,at*tile)
			return img
	# 同じ地形に囲まれ、貼り絵のない内部だけ、同一区画内の合成済み画像を再利用する。
	var width: int = _map.width
	var height: int = _map.height
	var ground: Array[String] = _map.terrain
	var decals: Dictionary = _map.decal_at if "decal_at" in _map else {}
	var plain: bool = windowed_chunks and not dirty.has_area() and _map.cover.is_empty() and not _map.has_tile_variants
	var repeated := {}
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var c := Vector2i(x,y)
			var i := y*width+x
			if plain and x>0 and y>0 and x+1<width and y+1<height and not decals.has(i):
				var id := ground[i]
				if (id==ground[i-1] and id==ground[i+1] and id==ground[i-width] and id==ground[i+width]
						and id==ground[i-width-1] and id==ground[i-width+1] and id==ground[i+width-1] and id==ground[i+width+1]):
					if not repeated.has(id): repeated[id] = terrain_blend.tile_for(c,false)
					img.blit_rect(repeated[id],source,(c-origin)*tile)
					continue
			img.blit_rect(terrain_blend.tile_for(c,_blend_enabled),source,(c-origin)*tile)
	return img


# 隣の地形を含めて一種類の区画には境目の絵がない。同じ画素列を敷き詰めて一枚を共用する。
# 書き換える区画には複製を渡すので、後で一部を変えても別の区画には残らない。
func _uniform_chunk(rect: Rect2i, span: Vector2i, tile: Vector2i, sz: Vector2i) -> Image:
	if (not windowed_chunks or rect.size != span or _map.has_tile_variants or not _map.cover.is_empty()
		or not _map.void_cells.is_empty() or not _map.decal_at.is_empty()):
		return null
	var width: int = _map.width
	var terrain: Array[String] = _map.terrain
	var id := terrain[rect.position.y * width + rect.position.x]
	var halo := rect.grow(1).intersection(Rect2i(0, 0, width, _map.height))
	for y in range(halo.position.y, halo.end.y):
		for x in range(halo.position.x, halo.end.x):
			if terrain[y * width + x] != id:
				return null
	if not _uniform_images.has(id):
		var source := terrain_blend.tile_for(rect.position, _blend_enabled).get_data()
		var strip := PackedByteArray()
		var stride := tile.x * 4
		for y in tile.y:
			var row := source.slice(y * stride, (y + 1) * stride)
			for x in span.x:
				strip.append_array(row)
		var data := PackedByteArray()
		for y in span.y:
			data.append_array(strip)
		_uniform_images[id] = Image.create_from_data(sz.x, sz.y, false, Image.FORMAT_RGBA8, data)
	return _uniform_images[id]


# 地面の色だけを更新する。角の高さ・側面・深度はそのまま使う。
func set_blend_enabled(enabled: bool) -> void:
	surface_revision += 1
	if _blend_enabled == enabled: return
	_blend_enabled = enabled
	for k: int in _blend_images:
		(_chunk_tex[Vector2i(0,k)] as ImageTexture).update(_chunk_image(0,k))


# 種の変更は全域、固定の変更はそのマスと縁を含む区画だけに反映する。
func refresh_tile_variants(rect: Rect2i) -> void:
	surface_revision += 1
	var size := Vector2i(_map.width,_map.height)
	var all := Rect2i(Vector2i.ZERO,size)
	var dirty := rect.grow(1).intersection(all) if rect.has_area() else all
	if not dirty.has_area(): return
	var faces := PackedInt32Array()
	for y in range(dirty.position.y,dirty.end.y):
		for x in range(dirty.position.x,dirty.end.x): faces.append(y*size.x+x)
	_set_faces(faces)
	_set_shore_art(faces,true)
	var span: Vector2i = native.chunk_size() / Vector2i(_ts.tile_w,_ts.tile_h)
	var cols := ceili(float(size.x)/span.x)
	var start := dirty.position / span
	var last := (dirty.end-Vector2i.ONE) / span
	for y in range(start.y,last.y+1):
		for x in range(start.x,last.x+1):
			var k := y*cols+x
			if not _blend_images.has(k): continue
			(_chunk_tex[Vector2i(0,k)] as ImageTexture).update(_chunk_image(0,k,dirty))
			var shore: ImageTexture = _chunk_tex.get(Vector2i(1,k))
			if shore != null: shore.update(_chunk_image(1,k))


# ---------- 地形が途中で変わったとき ----------
# 変わったマスを C++ に渡し、まわりを作り直してもらう。戻り値：見た目が変わり得るマスの範囲
func update_cells(cells: Array) -> Rect2i:
	surface_revision += 1
	if cells.is_empty():
		return Rect2i()
	var idx := PackedInt32Array()
	var hs := PackedInt32Array()
	var ls := PackedInt32Array()
	var es := PackedByteArray()
	for c in cells:
		var i: int = _map.idx(c)
		var height: int = _map.heights[i]
		idx.append(i)
		hs.append(height)
		surface_height_ceiling = maxi(surface_height_ceiling, height)
		var layer := _ts.layer_of(_map.effective_terrain_at(c))
		ls.append(layer)
		if not _shore_images_needed and _ts.layer_liquid[layer]:
			_shore_images_needed = true
		es.append(_render_flags(i))
	_set_faces(idx)
	if _map.has_tile_variants: _set_shore_art(idx,false)
	var r2: Rect2i = native.update_cells(idx, hs, ls, es)
	var rebound := false
	for k in native.take_dirty_chunks():
		if not _blend_images.has(k): continue
		for kind in (3 if _shore_images_needed else 1):
			var texture: ImageTexture = _chunk_tex.get(Vector2i(kind, k))
			if texture != null:
				texture.update(_chunk_image(kind, k, r2))
			else:
				# 最初の液体が現れた区画は、新しい岸を描くコマで素材もそろえる。
				_load_chunk_texture(kind, k)
				rebound = true
	if rebound:
		_bind_textures()
	var b := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		b = b.expand(c).expand(c + Vector2i.ONE)
	var deco_area := _decorated_cells if windowed_chunks else Rect2i(0, 0, _map.width, _map.height)
	# 角の高さが変わる隣の飾りも投影し直す。
	if windowed_chunks:
		b = b.merge(r2)
	_scatter_decos(b.intersection(deco_area))
	return r2


# マスの範囲 r が、画面のどこを占めるか（地図の (0,0,0) を off に置いたとき）
func screen_rect(r: Rect2i, off: Vector2) -> Rect2:
	return native.screen_rect(r, off)


func corners_of(c: Vector2i) -> PackedFloat32Array:
	return native.corners(c.x, c.y)


# 地図の中の好きな位置の地面の高さ（角の高さを混ぜる）。ユニットや飾りを斜面に沿わせるのに使う
func ground_at(cx: float, cy: float) -> float:
	return native.ground_at(cx, cy)


# 描いた面の手前から、クリックを通る高さ方向の線と地形の交点を探す。
# 崖側面を押したときは、面を描いた高いマスの上辺に寄せる。
func visible_ground(local_px: Vector2) -> Vector2:
	var diagonal := local_px.x / _hw
	var depth := local_px.y / _hh
	var floor_point := Vector2((depth + diagonal) * 0.5, (depth - diagonal) * 0.5)
	var rise := _px / (2.0 * _hh)
	var bounds := Vector2i(_map.width, _map.height)
	var back_limit := maxf(BASE_H * rise, maxf(-floor_point.x, -floor_point.y))
	var front := minf(surface_height_ceiling * rise, minf(bounds.x - floor_point.x, bounds.y - floor_point.y))
	if front < back_limit:
		return Vector2.INF
	var start := floor_point + Vector2.ONE * front
	var cell := Vector2i(ceili(start.x) - 1, ceili(start.y) - 1).clamp(Vector2i.ZERO, bounds - Vector2i.ONE)
	var inset := Vector2(0.0001, 0.0001)
	while cell.x >= 0 and cell.y >= 0:
		var from := Vector2(cell) - floor_point
		var back := maxf(back_limit, maxf(from.x, from.y))
		if _map.void_cells.is_empty() or _map.void_cells[cell.y * bounds.x + cell.x] == 0:
			var heights := corners_of(cell)
			# 線に沿ってマス内の x-y は一定なので、描画と同じ二つの三角形の片側だけを通る。
			var gradient := Vector2(heights[1] - heights[0], heights[2] - heights[1]) if from.x <= from.y \
				else Vector2(heights[2] - heights[3], heights[3] - heights[0])
			var slope := (gradient.x + gradient.y) * rise - 1.0
			var offset := (heights[0] - gradient.dot(from)) * rise
			var front_gap := offset + slope * front
			var back_gap := offset + slope * back
			if front_gap >= 0.0 or back_gap >= 0.0:
				var contact := front if front_gap >= 0.0 else lerpf(back, front, back_gap / (back_gap - front_gap))
				var at := floor_point + Vector2.ONE * contact
				return at.clamp(Vector2(cell), Vector2(cell + Vector2i.ONE) - inset)
		if back <= back_limit:
			break
		if from.x >= back:
			cell.x -= 1
		if from.y >= back:
			cell.y -= 1
		front = back
	return Vector2.INF




# ---------- 描く（CanvasItem の _draw() の中から呼ぶ） ----------
func draw_all(canvas: CanvasItem, off: Vector2, depth: bool) -> void:
	native.draw_all(canvas.get_canvas_item(), off, depth)


func draw_rect(canvas: CanvasItem, rect: Rect2, off: Vector2, depth: bool) -> void:
	native.draw_rect(canvas.get_canvas_item(), rect, off, depth)


# ---------- 滝 ----------
func collect_waterfalls(off: Vector2) -> void:
	waterfalls = _falls(Rect2i(0, 0, _map.width, _map.height), off)


# 範囲 r の中のマスの滝だけを集め直す。戻り値：新しく集めた滝
func collect_waterfalls_rect(off: Vector2, r: Rect2i) -> Array:
	var keep: Array = []
	for w in waterfalls:
		if not r.has_point(Vector2i(w["x"], w["y"])):
			keep.append(w)
	var fresh := _falls(r, off)
	waterfalls = keep + fresh
	return fresh


func _falls(r: Rect2i, off: Vector2) -> Array:
	var out: Array = native.waterfalls(r, off)
	for w in out:
		w["colors"] = _ts.layer_fall[int(w["layer"])]
	return out


var _object_cells := {}


# 草・花・石の従来の抽選区間を保つ。木の区間を引いたら、自動配置の物に描画を任せる。
func _scatter_decos(r: Rect2i) -> void:
	if not r.has_area(): return
	var keep: Array = []
	for d in decos:
		var p: Vector2 = d["pos"]
		if not r.has_point(Vector2i(floori(p.x), floori(p.y))):
			keep.append(d)
	var changed := _scatter_in(r)
	if windowed_chunks:
		decos = _merge_decos(keep, changed)
	else:
		keep.append_array(changed)
		decos = keep


# 窓が移ったときは重なる区画の飾りを再利用する。追加した区画も地図全体と同じ順へ戻す。
func _move_decorated_area(area: Rect2i) -> void:
	var overlap := _decorated_cells.intersection(area)
	_decorated_cells = area
	var keep := []
	if overlap.has_area():
		for d: Dictionary in decos:
			var pos: Vector2 = d.pos
			if overlap.has_point(Vector2i(pos.floor())): keep.append(d)
	decos = _merge_decos(keep, _scatter_in(area, overlap))


func _merge_decos(keep: Array, added: Array) -> Array:
	if keep.is_empty(): return added
	if added.is_empty(): return keep
	var merged := []
	var i := 0
	var j := 0
	while i < keep.size() and j < added.size():
		var a: Vector2 = keep[i].pos
		var b: Vector2 = added[j].pos
		var y := floori(a.y)
		var other_y := floori(b.y)
		if y < other_y or (y == other_y and a.x < b.x):
			merged.append(keep[i])
			i += 1
		else:
			merged.append(added[j])
			j += 1
	merged.append_array(keep.slice(i))
	merged.append_array(added.slice(j))
	return merged


func _scatter_bands(list: Array, decorations: Dictionary) -> Array:
	var acc := 0.0
	var bands := []
	var last := 0
	var ceiling := 0.0
	for e in list:
		acc += float(e["chance"])
		var object := bool(decorations.get(e.deco, {}).get("object", false))
		bands.append([acc, null if object else String(e.deco)])
		if not object:
			last = bands.size()
			ceiling = maxf(ceiling, acc)
	bands.resize(last)
	return [bands,ceiling]


func _scatter_in(r: Rect2i, except := Rect2i()) -> Array:
	var found := []
	if not r.has_area() or except.encloses(r): return found
	_object_cells.clear()
	for ob in _map.objects:
		for cc in _map.object_cells(ob):
			_object_cells[cc] = true
	var width: int = _map.width
	var terrain: Array[String] = _map.terrain
	var cover: Dictionary = _map.cover
	var covered := not cover.is_empty()
	var blocked: PackedByteArray = _map.blocked
	var scatter: Dictionary = _ts.scatter
	var decorations: Dictionary = _ts.decos
	var skip_overlap := except.has_area()
	# この呼出中に使う地形だけ準備する。素材の変更は次の散布で反映する。
	var tables := {}
	var last_id := ""
	var bands := []
	var limit := 0.0
	for y in range(r.position.y, r.end.y):
		var x := r.position.x
		var row := y * width
		var overlap_left := except.position.x if skip_overlap and y >= except.position.y and y < except.end.y else r.end.x
		var salt := (y * 19349663) ^ 83492791
		while x < r.end.x:
			if x == overlap_left:
				x = except.end.x
				continue
			var cx := x
			x += 1
			var index := row + cx
			if blocked[index] == 1: continue
			var tid: String = cover.get(index, terrain[index]) if covered else terrain[index]
			if tid != last_id or tables.is_empty():
				last_id = tid
				if not tables.has(tid):
					tables[tid] = _scatter_bands(scatter.get(tid, []), decorations)
				var table: Array = tables[tid]
				bands = table[0]
				limit = table[1]
			if bands.is_empty(): continue
			# _hash01(cx, y, 1) の行ごとに共通の部分はループの外で計算する。
			var hv := (cx * 73856093) ^ salt
			hv = (hv ^ (hv >> 13)) * 1274126177
			hv = hv ^ (hv >> 16)
			var roll := float(hv & 0xFFFF) / 65535.0
			if roll >= limit or _object_cells.has(Vector2i(cx, y)): continue
			for band: Array in bands:
				if roll < band[0]:
					if band[1] == null: break
					var jx := 0.25 + _hash01(cx, y, 2) * 0.5
					var jy := 0.25 + _hash01(cx, y, 3) * 0.5
					found.append({"id": band[1], "pos": Vector2(cx + jx, y + jy)})
					break
	return found


func _hash01(x: int, y: int, salt: int) -> float:
	var hv := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	hv = (hv ^ (hv >> 13)) * 1274126177
	hv = hv ^ (hv >> 16)
	return float(hv & 0xFFFF) / 65535.0
