# クォータービュー（ひし形）の地図の見た目を、起動時に画像へ焼き付ける。
#
# 地図のマス (x, y) と高さ h → 画面の位置：
#   画面x = (x - y) × 16     画面y = (x + y) × 8 - h × 8
#   つまり地図の x は画面の右下へ、y は左下へ伸びる。
#
#  - 地形の上面：16枚形式のひし形タイルを、マスの4つの角からそれぞれ4分の1ずつ組み合わせる
#  - 手前の面：手前左（y+1）・手前右（x+1）のマスより高ければ、その段数だけ面を積む
#      2段以上は崖、1段差は土手（土の道なら階段）、水なら滝（動くので別に描く）
#  - 地図の手前の端は、高さ-1まで面を描いて台のように見せる
#  - 奥のマスより高いマスは、ユニットを隠すことがあるので「前に重ねる用」の画像も別に作る
extends RefCounted

const TilesetRes := preload("res://scripts/tileset.gd")

var max_h := 0
var origin := Vector2i.ZERO          # 地図 (0,0,高さ0) の上の頂点が、背景画像のどこにあるか
var background: ImageTexture
var background_size := Vector2i.ZERO
var occluders: Array = []            # {"x","y","h","tex","pos"(背景画像の中の位置)}
var waterfalls: Array = []           # {"x","y","side","h","hn"}
var decos: Array = []                # {"id","pos","h"}

var _map
var _ts: TilesetRes
var _hw := 16
var _hh := 8
var _step := 8
var _masks := {}
var ring := 6                        # 地図の外周に描く飾りの幅（マス）


func proj(cx: float, cy: float, h: float) -> Vector2:
	return Vector2((cx - cy) * _hw, (cx + cy) * _hh - h * _step)


func bake(p_map, p_ts: TilesetRes) -> void:
	_map = p_map
	_ts = p_ts
	_hw = _ts.tile_w / 2
	_hh = _ts.tile_h / 2
	_step = _ts.step_px
	max_h = 0
	for v in _map.heights:
		max_h = maxi(max_h, v)
	_make_masks()
	var M := ring
	var w: int = (_map.width + _map.height + 4 * M) * _hw
	var h: int = (_map.width + _map.height + 4 * M) * _hh + (max_h + 3) * _step + 4
	origin = Vector2i((_map.height + 2 * M) * _hw, 2 * M * _hh + (max_h + 1) * _step + 2)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	waterfalls.clear()
	occluders.clear()
	# 地図の外周：遊べない範囲を、1段低く暗い地面として描く（地図が台の上に乗っているように見せる）
	if M > 0:
		for d in range(-2 * M, _map.width + _map.height + 2 * M - 1):
			for x in range(-M, _map.width + M):
				var y := d - x
				if y < -M or y >= _map.height + M:
					continue
				if x >= 0 and y >= 0 and x < _map.width and y < _map.height:
					continue
				_draw_ring_cell(img, Vector2i(x, y), origin)
	# 奥（x+y が小さい）から手前へ順に描く
	for d in _map.width + _map.height - 1:
		for x in range(maxi(0, d - _map.height + 1), mini(d, _map.width - 1) + 1):
			var c := Vector2i(x, d - x)
			_draw_column(img, c, origin, true)
	background = ImageTexture.create_from_image(img)
	background_size = Vector2i(w, h)
	_make_occluders()
	_scatter_decos()


func _make_masks() -> void:
	var tw: int = _ts.tile_w
	var th: int = _ts.tile_h
	for q in ["T", "R", "B", "L"]:
		var m := Image.create_empty(tw, th, false, Image.FORMAT_RGBA8)
		m.fill(Color(0, 0, 0, 0))
		for py in th:
			for px in tw:
				var sx := (px + 0.5 - tw / 2.0) / (tw / 2.0)
				var sy := (py + 0.5 - th / 2.0) / (th / 2.0)
				var a := (sx + sy) / 2.0
				var b := (sy - sx) / 2.0
				if absf(a) > 0.52 or absf(b) > 0.52:
					continue
				var mine := false
				match q:
					"B": mine = a >= 0 and b >= 0
					"L": mine = a < 0 and b >= 0
					"R": mine = a >= 0 and b < 0
					"T": mine = a < 0 and b < 0
				if mine:
					m.set_pixel(px, py, Color.WHITE)
		_masks[q] = m


# 高い所ほど地面を少し明るくして、段の高さを見分けやすくする
var _tint_cache := {}
func _tinted(layer: int, bits: int, h: int) -> Image:
	if h <= 0:
		return _ts.layer_tiles[layer][bits]
	var key := layer * 10000 + bits * 100 + h
	if _tint_cache.has(key):
		return _tint_cache[key]
	var img: Image = _ts.layer_tiles[layer][bits].duplicate()
	var k := minf(0.06 * h, 0.4)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, Color(c.lightened(k), c.a))
	_tint_cache[key] = img
	return img


func _layer_at(c: Vector2i) -> int:
	return _ts.layer_of(_map.terrain[_map.idx(c)])


func _h(c: Vector2i) -> int:
	return _map.h_at(c) if _map.in_bounds(c) else -1


func _eff_layer(self_c: Vector2i, n: Vector2i) -> int:
	if not _map.in_bounds(n) or _map.h_at(n) != _map.h_at(self_c):
		return _layer_at(self_c)
	return _layer_at(n)


# マス c の上面と手前の面を描く。off は「地図 (0,0) の上の頂点」を置く画像内の位置
func _draw_column(img: Image, c: Vector2i, off: Vector2i, record: bool) -> void:
	var h: int = _map.h_at(c)
	var corners := [[Vector2i(0, 0), "B"], [Vector2i(1, 0), "L"], [Vector2i(0, 1), "R"], [Vector2i(1, 1), "T"]]
	for p in _ts.layer_tiles.size():
		for cq in corners:
			var v: Vector2i = c + cq[0]
			var bits := 0
			if _eff_layer(c, v + Vector2i(-1, -1)) >= p: bits |= 1
			if _eff_layer(c, v + Vector2i(0, -1)) >= p: bits |= 2
			if _eff_layer(c, v + Vector2i(-1, 0)) >= p: bits |= 4
			if _eff_layer(c, v) >= p: bits |= 8
			if bits == 0:
				continue
			var tile: Image = _tinted(p, bits, h)
			var pos := Vector2i(proj(v.x, v.y, h)) - Vector2i(_hw, _hh) + off
			img.blend_rect_mask(tile, _masks[cq[1]], Rect2i(0, 0, _ts.tile_w, _ts.tile_h), pos)
	# 手前左の面（マス y+1 との間）と、手前右の面（マス x+1 との間）
	_draw_faces(img, c, h, c + Vector2i(0, 1), "L", Vector2i(proj(c.x, c.y + 1, h)) + off, record)
	_draw_faces(img, c, h, c + Vector2i(1, 0), "R", Vector2i(proj(c.x + 1, c.y + 1, h)) - Vector2i(0, _hh) + off, record)


func _draw_faces(img: Image, c: Vector2i, h: int, n: Vector2i, side: String, base: Vector2i, record: bool) -> void:
	var hn := _h(n)
	if hn >= h:
		return
	var lc := _layer_at(c)
	if lc == 0 and _map.in_bounds(n):   # 水が段差に接している → 滝
		if record:
			waterfalls.append({"x": c.x, "y": c.y, "side": side, "h": h, "hn": hn})
		return
	var diff := h - hn
	var stairs: bool = diff == 1 and _map.in_bounds(n) and (_ts.stairs_on.has(lc) or _ts.stairs_on.has(_layer_at(n)))
	for k in diff:
		var face: Image
		if stairs:
			face = _ts.stairs[side]
		elif diff == 1 and _map.in_bounds(n):
			face = _ts.bank_face(lc, side)
		else:
			face = _ts.cliff[side]
		img.blend_rect(face, Rect2i(0, 0, face.get_width(), face.get_height()), base + Vector2i(0, k * _step))


# 外周のマス：一番近い地図のマスの地形を、高さ -1 で暗くして描く
func _ring_layer(c: Vector2i) -> int:
	var cc := Vector2i(clampi(c.x, 0, _map.width - 1), clampi(c.y, 0, _map.height - 1))
	return _layer_at(cc)


func _draw_ring_cell(img: Image, c: Vector2i, off: Vector2i) -> void:
	var dist := maxi(maxi(-c.x, c.x - _map.width + 1), maxi(-c.y, c.y - _map.height + 1))
	var dark := clampf(0.35 + 0.08 * dist, 0.0, 0.85)
	var corners := [[Vector2i(0, 0), "B"], [Vector2i(1, 0), "L"], [Vector2i(0, 1), "R"], [Vector2i(1, 1), "T"]]
	for p in _ts.layer_tiles.size():
		for cq in corners:
			var v: Vector2i = c + cq[0]
			var bits := 0
			if _ring_layer(v + Vector2i(-1, -1)) >= p: bits |= 1
			if _ring_layer(v + Vector2i(0, -1)) >= p: bits |= 2
			if _ring_layer(v + Vector2i(-1, 0)) >= p: bits |= 4
			if _ring_layer(v) >= p: bits |= 8
			if bits == 0:
				continue
			var tile := _darkened(p, bits, dark)
			var pos := Vector2i(proj(v.x, v.y, -1)) - Vector2i(_hw, _hh) + off
			img.blend_rect_mask(tile, _masks[cq[1]], Rect2i(0, 0, _ts.tile_w, _ts.tile_h), pos)


var _dark_cache := {}
func _darkened(layer: int, bits: int, k: float) -> Image:
	var key := "%d:%d:%.2f" % [layer, bits, k]
	if _dark_cache.has(key):
		return _dark_cache[key]
	var img: Image = _ts.layer_tiles[layer][bits].duplicate()
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, Color(c.darkened(k), c.a))
	_dark_cache[key] = img
	return img


# 奥のマスより高いマスは、後ろにいるユニットを隠す。そのマスだけの画像を作っておき、ユニットより前に重ねる
func _make_occluders() -> void:
	for y in _map.height:
		for x in _map.width:
			var c := Vector2i(x, y)
			var h: int = _map.h_at(c)
			var back_lower := false
			for b in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
				var n: Vector2i = c + b
				if _map.in_bounds(n) and _map.h_at(n) < h:
					back_lower = true
			if not back_lower:
				continue
			var lowest := mini(h, mini(_h(c + Vector2i(0, 1)), _h(c + Vector2i(1, 0))))
			var top_left := Vector2i(proj(x, y + 1, 0).x, proj(x, y, h).y)
			var size := Vector2i(_ts.tile_w, _ts.tile_h + (h - lowest) * _step + 1)
			var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			_draw_column(img, c, -top_left, false)
			occluders.append({"x": x, "y": y, "h": h, "tex": ImageTexture.create_from_image(img), "pos": top_left + origin})


func _scatter_decos() -> void:
	decos.clear()
	for y in _map.height:
		for x in _map.width:
			var c := Vector2i(x, y)
			var tid: String = _map.terrain[_map.idx(c)]
			var list: Array = _ts.scatter.get(tid, [])
			if list.is_empty():
				continue
			var r := _hash01(x, y, 1)
			var acc := 0.0
			for e in list:
				acc += float(e["chance"])
				if r < acc:
					var jx := 0.25 + _hash01(x, y, 2) * 0.5
					var jy := 0.25 + _hash01(x, y, 3) * 0.5
					decos.append({"id": String(e["deco"]), "pos": Vector2(x + jx, y + jy), "h": _map.h_at(c)})
					break


func _hash01(x: int, y: int, salt: int) -> float:
	var hv := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	hv = (hv ^ (hv >> 13)) * 1274126177
	hv = hv ^ (hv >> 16)
	return float(hv & 0xFFFF) / 65535.0
