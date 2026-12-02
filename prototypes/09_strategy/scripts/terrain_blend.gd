# 有効地形を見て、上の面に使うひし形と真上から見た同じ境目を作る。
# 隣接関係を絵の鍵にするので、同じ並びは一枚を共用し、編集履歴や画面の向きに依存しない。
extends RefCounted

const DecalArt := preload("res://scripts/decal_art.gd")

# 左上、上、右上、左、右、左下、下、右下。マス座標での向き。
const NEIGHBORS := [Vector2i(-1,-1),Vector2i.UP,Vector2i(1,-1),Vector2i.LEFT,
	Vector2i.RIGHT,Vector2i(-1,1),Vector2i.DOWN,Vector2i(1,1)]
# 各頂点の周りにある4マス。ビットの順は素材の16枚形式（左上、右上、左下、右下）。
const CORNER_BITS := [[1,2,8,0],[2,4,0,16],[0,16,64,128],[8,0,32,64]]
var _map
var _tiles
var _size := Vector2i(32,16)
var _definitions := {}
var _pixel := PackedVector2Array()
var _uv := PackedVector2Array()
var _source := PackedVector2Array()
var _corner := PackedByteArray()
var _regular := {}
var _cuts := {}
var _stencils := {}
var _top_indices := PackedInt32Array()
var _composites := {}
var _overlays := {}
var _top := {}
var _textures := {}

# 既存地形に明示設定がなければ素材一覧の従来の重なり順を使う。
static func priority(map, tiles, id: String) -> int:
	return int(map.terrain_defs.get(id, {}).get("blend_priority", tiles.layer_of(id)))


# 地形の素材と各画素の対応は、地図や素材を開いたときだけ求める。
func setup(map, tiles) -> void:
	_map = map
	_tiles = tiles
	_definitions.clear()
	_regular.clear()
	_cuts.clear()
	_stencils.clear()
	_composites.clear()
	_decal_tiles.clear()
	_overlays.clear()
	_top.clear()
	_textures.clear()
	_size = Vector2i(tiles.tile_w,tiles.tile_h)
	_pixel.clear()
	_uv.clear()
	_source.clear()
	_corner.clear()
	for id: String in map.terrain_defs:
		var d: Dictionary = map.terrain_defs[id]
		_definitions[id] = {"layer": tiles.layer_of(id), "priority": priority(map,tiles,id),
			"sheet": tiles.layer_ids.find(String(d.get("blend_tile",""))), "shape": d.get("blend_shape","smooth"),
			"width": clampf(float(d.get("blend_width",3)),0.0,8.0)}
	var half := _size / 2
	var shifts := [Vector2i(0,half.y),Vector2i(-half.x,0),Vector2i(0,-half.y),Vector2i(half.x,0)]
	for y in _size.y:
		for x in _size.x:
			var uv := Vector2((x+.5)/_size.x+(y+.5)/_size.y-.5,(y+.5)/_size.y-(x+.5)/_size.x+.5)
			if minf(uv.x,uv.y)<0 or maxf(uv.x,uv.y)>1: continue
			var q := (0 if uv.x<.5 else 1) if uv.y<.5 else (3 if uv.x<.5 else 2)
			var p := Vector2i(x,y)
			_pixel.append(Vector2(p))
			_uv.append(uv)
			_source.append(Vector2(p + Vector2i(shifts[q])))
			_corner.append(q)


	# 地図内の全素材に共通する、ひし形から真上の一画素への対応。
	var top_size := _size.x/2
	_top_indices.resize(top_size*top_size)
	for y in top_size:
		for x in top_size:
			var u := (x+.5)/top_size
			var v := (y+.5)/top_size
			var sx := clampi(floori((1+u-v)*.5*_size.x),0,_size.x-1)
			var sy := clampi(floori((u+v)*.5*_size.y),0,_size.y-1)
			_top_indices[y*top_size+x] = sy*_size.x+sx


# 素材と地形定義を保った外周拡張では、絵の組み合わせを使い続ける。
func use_grown_map(map) -> void:
	_map = map


# 資料にないIDは従来の素材への割り当てを使う。
func _definition(id: String) -> Dictionary:
	if not _definitions.has(id):
		var layer: int = _tiles.layer_of(id)
		_definitions[id] = {"layer":layer, "priority":layer, "sheet":-1, "shape":"smooth", "width":3.0}
	return _definitions[id]


# 斜め隣は同じ高さ面に辺を伝って到達できる時だけ、その角に参加する。
func _connected(a: Vector2i, b: Vector2i) -> bool:
	if a.x == b.x or a.y == b.y: return not _map.looks_steep(a,b)
	for middle in [Vector2i(a.x,b.y),Vector2i(b.x,a.y)]:
		if not _map.is_void(middle) and not _map.looks_steep(a,middle) and not _map.looks_steep(middle,b):
			return true
	return false


# 外からかぶる地形と方向を収集する。同順位の地形は互いにはみ出さない。
func _donors(cell: Vector2i, id: String) -> Dictionary:
	var found := {}
	var own_priority: int = _definition(id).priority
	var width: int = _map.width
	var height: int = _map.height
	var ground: Array[String] = _map.terrain
	var cover: Dictionary = _map.cover
	var holes: PackedByteArray = _map.void_cells
	for k in NEIGHBORS.size():
		var c: Vector2i = cell + NEIGHBORS[k]
		if c.x<0 or c.x>=width or c.y<0 or c.y>=height: continue
		var index := c.y*width+c.x
		if not holes.is_empty() and holes[index] != 0: continue
		var other: String = cover.get(index,ground[index])
		if other == id: continue
		var d := _definition(other)
		if d.priority <= own_priority or d.width <= 0 or not _connected(cell,c): continue
		found[other] = int(found.get(other,0)) | (1 << k)
	return found


# 素材一覧の並びと同じ中央の絵を、四つの頂点から中心へ組み直す。
func _base(layer: int) -> Image:
	if not _regular.has(layer):
		var tile: Image = _tiles.layer_tiles[layer][15]
		var result := Image.create_empty(_size.x,_size.y,false,Image.FORMAT_RGBA8)
		for i in _pixel.size():
			result.set_pixelv(Vector2i(_pixel[i]),tile.get_pixelv(Vector2i(_source[i])))
		_regular[layer] = result
	return _regular[layer]


# 4隅を選ぶ16枚の中から、この頂点の周囲に合う番号を使う。
func _sheet_bits(mask: int, q: int) -> int:
	var bits := 0
	for k in 4:
		if mask & int(CORNER_BITS[q][k]): bits |= 1 << k
	return bits


# 一辺の張り出し。幅は真上から見た16画素のマスで表す。
func _edge_depth(shape: String, width: float, along: float, side: int) -> float:
	if shape == "smooth": return width
	var p := floori(along * 16)
	if shape == "jagged": return width * (.55 + .45 * absf(float(posmod(p+side,6))-3.0)/3.0)
	var noise := posmod((p*29+side*17) ^ ((p+3)*(side+11)),17)
	return width * (.42 + .58 * noise/16.0)


# 描き手が境目の絵を用意していない場合に、上の地形の本物の画素を切り抜く。
func _procedural(uv: Vector2, mask: int, width: float, shape: String) -> bool:
	if mask&8 and uv.x*16 <= _edge_depth(shape,width,uv.y,0): return true
	if mask&16 and (1-uv.x)*16 <= _edge_depth(shape,width,uv.y,1): return true
	if mask&2 and uv.y*16 <= _edge_depth(shape,width,uv.x,2): return true
	if mask&64 and (1-uv.y)*16 <= _edge_depth(shape,width,uv.x,3): return true
	# 対角にだけ地形がある角は、四角く埋めずに円弧にする。
	var corner := Vector2(0 if uv.x < .5 else 1, 0 if uv.y < .5 else 1)
	var diagonal := (1 if uv.x < .5 else 4) if uv.y < .5 else (32 if uv.x < .5 else 128)
	return (mask & diagonal) != 0 and uv.distance_to(corner)*16 <= _edge_depth(shape,width,uv.x+uv.y,4)


# 一方向の境目の型を素材間で共有し、組み合わせが増えても同じ輪郭を計算し直さない。
func _stencil(shape: String, width: float, direction: int) -> Image:
	var key := [shape,width,direction]
	if not _stencils.has(key):
		var mask := Image.create_empty(_size.x,_size.y,false,Image.FORMAT_RGBA8)
		for i in _pixel.size():
			if _procedural(_uv[i],direction,width,shape):
				mask.set_pixelv(Vector2i(_pixel[i]),Color.WHITE)
		_stencils[key] = mask
	return _stencils[key]


# 同じ種類・方向の組み合わせに一枚だけ切り抜きを持つ。
func _cut(id: String, mask: int, layer: int) -> Image:
	var key := [id,mask,layer]
	if _cuts.has(key): return _cuts[key]
	var d := _definition(id)
	var result := Image.create_empty(_size.x,_size.y,false,Image.FORMAT_RGBA8)
	var sheet: int = d.sheet
	var base := _base(layer)
	if sheet >= 0:
		var bits := [_sheet_bits(mask,0),_sheet_bits(mask,1),_sheet_bits(mask,2),_sheet_bits(mask,3)]
		for i in _pixel.size():
			var variant: int = bits[_corner[i]]
			if variant:
				var art: Image = _tiles.layer_tiles[sheet][variant]
				result.set_pixelv(Vector2i(_pixel[i]),art.get_pixelv(Vector2i(_source[i])))
	else:
		var bounds := Rect2i(Vector2i.ZERO,_size)
		for side in NEIGHBORS.size():
			var direction := 1 << side
			if mask & direction:
				result.blit_rect_mask(base,_stencil(d.shape,d.width,direction),bounds,Vector2i.ZERO)
	_cuts[key] = result
	return result


# 同順位の複数の供給側は ID を使って決定的に重ねる。
func _below(first: String, second: String) -> bool:
	var a: int = _definitions[first].priority
	var b: int = _definitions[second].priority
	return a < b or (a == b and first < second)


# 高い側の絵だけを透明な面にまとめる。
func _overlay(cell: Vector2i, id: String) -> Image:
	if _map.is_void(cell): return null
	var donors := _donors(cell,id)
	if donors.is_empty(): return null
	var ids := donors.keys()
	if ids.size() == 1 and not _map.has_tile_variants:
		return _cut(ids[0],donors[ids[0]],_definition(ids[0]).layer)
	ids.sort_custom(_below)
	var key := []
	for other: String in ids:
		var mask: int = donors[other]
		var d := _definition(other)
		# 同じ地形の隣でも別の絵が選ばれる。自動の縁に、実際に接する側の絵を使う。
		if _map.has_tile_variants and d.sheet < 0:
			var by_art := {}
			for i in NEIGHBORS.size():
				if (mask & (1<<i)) == 0: continue
				var chosen := variant_layer(cell+NEIGHBORS[i])
				if chosen < 0: chosen = d.layer
				by_art[chosen] = int(by_art.get(chosen,0)) | (1<<i)
			for layer: int in by_art: key.append([other,by_art[layer],layer])
		else: key.append([other,mask,d.layer])
	if key.size() == 1: return _cut(key[0][0],key[0][1],key[0][2])
	if not _overlays.has(key):
		var img := Image.create_empty(_size.x,_size.y,false,Image.FORMAT_RGBA8)
		for part: Array in key:
			img.blend_rect(_cut(part[0],part[1],part[2]),Rect2i(Vector2i.ZERO,_size),Vector2i.ZERO)
		_overlays[key] = img
	return _overlays[key]


# 斜めの詳細表示・戦闘に渡す上面。オフのときは境目を含まない。
func tile_for(cell: Vector2i, enabled := true) -> Image:
	var id: String = _map.effective_terrain_at(cell)
	var layer := variant_layer(cell)
	var base := _base(layer if layer >= 0 else int(_definition(id).layer))
	var edge: Image = _overlay(cell,id) if enabled else null
	# 地面に描く物（道路・文字など）は地面の上、かぶせる地形（雪など）の下。かぶせる地形のあるマスでは隠れる
	var decal: Image = _decal_tile(cell) if not _map.cover.has(cell.y*_map.width+cell.x) else null
	if edge == null and decal == null: return base
	var key := [base.get_instance_id(),edge.get_instance_id() if edge != null else 0,decal.get_instance_id() if decal != null else 0]
	if not _composites.has(key):
		var result := base.duplicate() as Image
		if decal != null: result.blend_rect(decal,Rect2i(Vector2i.ZERO,_size),Vector2i.ZERO)
		if edge != null: result.blend_rect(edge,Rect2i(Vector2i.ZERO,_size),Vector2i.ZERO)
		_composites[key] = result
	return _composites[key]


# そのマスにかかる地面の絵（ひし形）。無ければ null。同じ組み合わせは作り直さない
var _decal_tiles := {}
func _decal_tile(cell: Vector2i) -> Image:
	var list: Array = _map.decal_at.get(cell.y*_map.width+cell.x, []) if "decal_at" in _map else []
	if list.is_empty(): return null
	var key := []
	for ob: Dictionary in list:
		key.append([String(ob.id), int(ob.get("link", 0)), int(ob.get("dir", 0)), cell.x - int(ob.x), cell.y - int(ob.y)])
	if _decal_tiles.has(key): return _decal_tiles[key]
	var img := Image.create_empty(_size.x,_size.y,false,Image.FORMAT_RGBA8)
	for ob: Dictionary in list:
		var top: Image = DecalArt.top_image(ob.def, int(ob.get("link", 0)), int(ob.get("dir", 0)))
		var sub := Vector2i(cell.x - int(ob.x), cell.y - int(ob.y))
		var t := DecalArt.TOP
		for i in _pixel.size():
			var uv: Vector2 = _uv[i]
			var px := clampi(sub.x * t + int(uv.x * t), 0, top.get_width() - 1)
			var py := clampi(sub.y * t + int(uv.y * t), 0, top.get_height() - 1)
			var c := top.get_pixel(px, py)
			if c.a <= 0.0: continue
			var p := Vector2i(_pixel[i])
			img.set_pixelv(p, img.get_pixelv(p).blend(c))
	_decal_tiles[key] = img
	return img


# 表示用の絵の番号。未設定や素材がないときは従来の地形の表示を使う。
func variant_layer(cell: Vector2i) -> int:
	if not _map.has_tile_variants: return -1
	var chosen: String = _map.variant_tile_at(cell,"top")
	if chosen.is_empty(): return -1
	var layer: int = _tiles.layer_ids.find(chosen)
	var id: String = _map.effective_terrain_at(cell)
	# もとの絵一枚を明示しただけなら、色で表す真上や水際も従来の表示を保つ。
	if layer == _definition(id).layer and _map.variant_sampler.choice_count(id,"top") <= 1: return -1
	return layer


# 正方形の上面を通常の真上・縮小・二画面で共用する。
func top_variant_image(layer: int) -> Image:
	return _unproject(_base(layer))


# 通常倍率の真上で使う、選ばれた素材のテクスチャ。
func top_variant_texture(layer: int) -> Texture2D:
	return _texture(top_variant_image(layer))


# ひし形の同じ画素を、真上から見た正方形へ写す。
func _unproject(image: Image) -> Image:
	if image == null: return null
	var key := image.get_instance_id()
	if not _top.has(key):
		var w := _size.x / 2
		# RGBA8の四成分を一組で写し、元の半透明の画素もそのまま保つ。
		var rgba := image.get_data().to_int32_array()
		var pixels := PackedInt32Array()
		pixels.resize(_top_indices.size())
		for i in pixels.size(): pixels[i] = rgba[_top_indices[i]]
		_top[key] = Image.create_from_data(w,w,false,Image.FORMAT_RGBA8,pixels.to_byte_array())
	return _top[key]


# 真上の編集用。均一な場所には何も重ねない。
func top_overlay_for(cell: Vector2i) -> Image:
	return _unproject(_overlay(cell,_map.effective_terrain_at(cell)))


# 真上の画面で全面の絵が必要なときに使う。
func top_tile_for(cell: Vector2i, enabled := true) -> Image:
	return _unproject(tile_for(cell,enabled))


# 同じ模様から表示用のテクスチャを何度も作らない。
func _texture(image: Image) -> Texture2D:
	var key := image.get_instance_id()
	if not _textures.has(key): _textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


# 斜め表示の上面をテクスチャとして参照する。
func texture_for(cell: Vector2i, enabled := true) -> Texture2D:
	return _texture(tile_for(cell,enabled))


# 真上表示の上面をテクスチャとして参照する。
func top_texture_for(cell: Vector2i, enabled := true) -> Texture2D:
	return _texture(top_tile_for(cell,enabled))
