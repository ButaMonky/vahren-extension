# 地図の見た目を、起動時に1行ずつの画像に焼き付ける（毎フレーム描き直さないので軽い）。
#  - 地形：16枚形式のオートタイルを、4分の1ずつ組み合わせてマスを描く
#      層は下から 水→草→土→岩。上の層ほど手前に重なる
#      高さの違う隣のマスは「自分と同じ地形」とみなす（崖の縁に変な境目が出ないように）
#  - 崖：手前（下）のマスより高ければ、その差の段数だけ崖の面を積む
#      1段差は歩いて登れるので、崖ではなく「土手」（その地形を暗くした面）を描く
#      1段差で、どちらかが階段にする地形（土の道）なら、土手の代わりに階段を描く
#      水のマスが段差に接していたら、崖ではなく滝にする（滝は動くので別に描く）
#  - 崖の下の地面には影を落とす
extends RefCounted

const TilesetRes := preload("res://scripts/tileset.gd")

var max_h := 0
var rows: Array[ImageTexture] = []   # 行ごとの画像。行 y の画像の上端は y*16 - max_h*16
var waterfalls: Array = []           # {"x","y","h","hs"}
var decos: Array = []                # {"id","pos"(マス単位),"h"}

var _map
var _ts: TilesetRes
var _cell := 16
var _shadow: Image
var _edge_h: Image
var _edge_v: Image
var _lip: Image


func bake(p_map, p_ts: TilesetRes) -> void:
	_map = p_map
	_ts = p_ts
	_cell = _ts.cell
	max_h = 0
	for v in _map.heights:
		max_h = maxi(max_h, v)
	_shadow = _solid(_cell, 3, Color(0, 0, 0, 0.28))
	_edge_h = _solid(_cell, 1, Color(0, 0, 0, 0.35))
	_edge_v = _solid(1, _cell, Color(0, 0, 0, 0.35))
	_lip = _solid(_cell, 1, Color(1, 1, 1, 0.25))
	rows.clear()
	waterfalls.clear()
	for y in _map.height:
		rows.append(ImageTexture.create_from_image(_bake_row(y)))
	_scatter_decos()


func _solid(w: int, h: int, c: Color) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return img


func _layer_at(c: Vector2i) -> int:
	return _ts.layer_of(_map.terrain[_map.idx(c)])


# タイルをつなぐときの、隣のマスの層。高さが違う・地図の外なら自分と同じとみなす
func _eff_layer(self_c: Vector2i, n: Vector2i) -> int:
	if not _map.in_bounds(n) or _map.h_at(n) != _map.h_at(self_c):
		return _layer_at(self_c)
	return _layer_at(n)


func _bake_row(y: int) -> Image:
	var w: int = _map.width * _cell
	var hpx := (max_h + 1) * _cell
	var img := Image.create_empty(w, hpx, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for x in _map.width:
		var c := Vector2i(x, y)
		var h: int = _map.h_at(c)
		var top := Vector2i(x * _cell, (max_h - h) * _cell)
		_draw_top(img, c, top)
		_draw_edges(img, c, top, h)
		_draw_face(img, c, top, h)
	return img


func _draw_top(img: Image, c: Vector2i, top: Vector2i) -> void:
	var half := _cell / 2
	for p in _ts.layer_images.size():
		var src: Image = _ts.layer_images[p]
		for qy in 2:
			for qx in 2:
				# このマスの角 (qx,qy) に集まる4マスで、タイルの番号を決める
				var v := c + Vector2i(qx, qy)   # 角の位置（角 v は マス v の左上）
				var bits := 0
				if _eff_layer(c, v + Vector2i(-1, -1)) >= p: bits |= 1
				if _eff_layer(c, v + Vector2i(0, -1)) >= p: bits |= 2
				if _eff_layer(c, v + Vector2i(-1, 0)) >= p: bits |= 4
				if _eff_layer(c, v) >= p: bits |= 8
				if bits == 0:
					continue
				# 角から見てこのマスがある側の4分の1を使う
				var r := _ts.quad_rect(bits, 1 - qx, 1 - qy)
				img.blend_rect(src, r, top + Vector2i(qx * half, qy * half))


func _draw_edges(img: Image, c: Vector2i, top: Vector2i, h: int) -> void:
	# 奥（上）が低い：縁に明るい線。左右が低い：縦に暗い線。奥が高い：崖の下なので影
	var hn: int = _map.h_at(c + Vector2i(0, -1)) if c.y > 0 else h
	if hn < h:
		img.blend_rect(_lip, Rect2i(0, 0, _cell, 1), top)
	elif hn > h:
		img.blend_rect(_shadow, Rect2i(0, 0, _cell, 3), top)
	if c.x > 0 and _map.h_at(c + Vector2i(-1, 0)) < h:
		img.blend_rect(_edge_v, Rect2i(0, 0, 1, _cell), top)
	if c.x < _map.width - 1 and _map.h_at(c + Vector2i(1, 0)) < h:
		img.blend_rect(_edge_v, Rect2i(0, 0, 1, _cell), top + Vector2i(_cell - 1, 0))


func _has_face(x: int, y: int, level: int) -> bool:
	# マス(x,y)の手前に、高さ level と level+1 の間の崖の面があるか
	if x < 0 or x >= _map.width or y + 1 >= _map.height:
		return false
	return _map.h_at(Vector2i(x, y)) > level and _map.h_at(Vector2i(x, y + 1)) <= level


func _draw_face(img: Image, c: Vector2i, top: Vector2i, h: int) -> void:
	if c.y + 1 >= _map.height:
		return
	var s := c + Vector2i(0, 1)
	var hs: int = _map.h_at(s)
	if hs >= h:
		return
	var lc := _layer_at(c)
	if lc == 0:   # 水 → 滝（動くので焼き付けない）
		waterfalls.append({"x": c.x, "y": c.y, "h": h, "hs": hs})
		return
	var use_stairs: bool = h - hs == 1 and (_ts.stairs_on.has(lc) or _ts.stairs_on.has(_layer_at(s)))
	var use_bank: bool = h - hs == 1 and not use_stairs
	for k in h - hs:
		var level := h - 1 - k
		var pos := top + Vector2i(0, _cell * (k + 1))
		if use_stairs:
			img.blend_rect(_ts.stairs, Rect2i(0, 0, _cell, _cell), pos)
			continue
		if use_bank:
			img.blend_rect(_ts.bank_image(lc), Rect2i(0, 0, _cell, _cell), pos)
			continue
		var left := _has_face(c.x - 1, c.y, level)
		var right := _has_face(c.x + 1, c.y, level)
		var variant := 2   # 中
		if not left and not right:
			variant = 0
		elif not left:
			variant = 1
		elif not right:
			variant = 3
		img.blend_rect(_ts.cliff, Rect2i(variant * _cell, 0, _cell, _cell), pos)


# 飾り（木・岩・花）を地形ごとの確率でまく。毎回同じ配置になるよう、乱数はマスの位置から作る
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
					var jy := 0.35 + _hash01(x, y, 3) * 0.5
					decos.append({"id": String(e["deco"]), "pos": Vector2(x + jx, y + jy), "h": _map.h_at(c)})
					break


func _hash01(x: int, y: int, salt: int) -> float:
	var hv := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	hv = (hv ^ (hv >> 13)) * 1274126177
	hv = hv ^ (hv >> 16)
	return float(hv & 0xFFFF) / 65535.0
