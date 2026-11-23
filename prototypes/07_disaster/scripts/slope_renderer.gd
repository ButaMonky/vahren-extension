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
#  - depth_mode のときは模様の代わりに「深度の絵」（各点の奥行き＝地図の x + y）を描く。ユニットの隠れ判定に使う
extends RefCounted

const TilesetRes := preload("res://scripts/tileset.gd")

const BASE_H := -6.0                 # 地図の外（台の下）の高さ
const DEPTH_BIAS := 16.0             # 深度の絵に書く値を正の数にするための足し算

# 平らなひし形の模様を組み立てた絵（アトラス）。地形が途中で変わっても一部だけ作り直せるよう、
# CHUNK × CHUNK マスずつの小さな絵に分けて持つ
const CHUNK := 16
const UV_INSET := 0.75
var _chunks_x := 1
var _atlas_imgs: Array[Image] = []
var _atlas_texs: Array[ImageTexture] = []
var _shore_imgs: Array[Image] = []
var _shore_texs: Array[ImageTexture] = []
var _smask_imgs: Array[Image] = []
var _smask_texs: Array[ImageTexture] = []
var cliff_tex: ImageTexture
var corner_h := []                   # マス番号 → [上, 右, 下, 左] の角の高さ（単位）
var brightness := PackedFloat32Array()
var bank_color := []                 # マス番号 → 土手の色
var waterfalls: Array = []           # {"pts": PackedVector2Array（画面）, "x","y"}
var depth_mode := false              # true の間は、模様ではなく「深度の絵」を描く
var decos: Array = []
var ring := 6

var _map
var _ts: TilesetRes
var _hw := 16
var _hh := 8
var _px := 2.0                       # 高さ1単位の画面上のピクセル
var _climb := 6
var _masks := {}
var _atlas_size := Vector2.ONE


func proj(cx: float, cy: float, h: float) -> Vector2:
	return Vector2((cx - cy) * _hw, (cx + cy) * _hh - h * _px)


func setup(p_map, p_ts: TilesetRes, climb: int) -> void:
	_map = p_map
	_ts = p_ts
	_hw = _ts.tile_w / 2
	_hh = _ts.tile_h / 2
	_px = float(_ts.step_px)
	_climb = climb
	_make_masks()
	var all := Rect2i(0, 0, _map.width, _map.height)
	var n: int = _map.width * _map.height
	corner_h.resize(n)
	brightness.resize(n)
	bank_color.resize(n)
	_vertex_colors.resize(n)
	for i in n:
		corner_h[i] = [0.0, 0.0, 0.0, 0.0]
	_make_chunks()
	_compute_corners(all)
	_find_shores(all)
	_build_atlas(all)
	_build_shore_atlas(all)
	_upload_chunks(all)
	cliff_tex = ImageTexture.create_from_image(_ts.cliff_pattern)
	_scatter_decos(all)


# ---------- 地形が途中で変わったとき ----------
# 変わったマスのまわりだけ、角の高さ・明るさ・岸・模様・飾りを作り直す。
# 戻り値：見た目が変わり得るマスの範囲（描き直しに使う）
func update_cells(cells: Array) -> Rect2i:
	if cells.is_empty():
		return Rect2i()
	var b := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		b = b.expand(c).expand(c + Vector2i.ONE)
	var all := Rect2i(0, 0, _map.width, _map.height)
	var r2 := b.grow(2).intersection(all)
	_compute_corners(b)
	_find_shores(b.grow(1).intersection(all))
	_build_atlas(r2)
	_build_shore_atlas(r2)
	_upload_chunks(r2)
	_scatter_decos(b.intersection(all))
	return r2


# マスの範囲 r が、画面のどこを占めるか（地図の (0,0,0) を off に置いたとき）。描き直す四角を決めるのに使う
func screen_rect(r: Rect2i, off: Vector2) -> Rect2:
	var out := Rect2()
	var first := true
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var hs: Array = corners_of(c)
			var top: float = maxf(maxf(hs[0], hs[1]), maxf(hs[2], hs[3]))
			var low: float = minf(minf(hs[0], hs[1]), minf(hs[2], hs[3]))
			for nb in [c + Vector2i(1, 0), c + Vector2i(0, 1)]:
				var nh: Array = corners_of(nb)
				low = minf(low, minf(minf(nh[0], nh[1]), minf(nh[2], nh[3])))
			if _shores.has(c):
				low = minf(low, float(_shores[c]["low"]))
			var p := proj(x, y, 0.0) + off
			var cr := Rect2(p.x - _hw - 1, p.y - top * _px - 1, _hw * 2 + 2, _hh * 2 + (top - low) * _px + 2)
			out = cr if first else out.merge(cr)
			first = false
	return out


func _make_chunks() -> void:
	_chunks_x = (_map.width + CHUNK - 1) / CHUNK
	var cy: int = (_map.height + CHUNK - 1) / CHUNK
	var tw: int = _ts.tile_w
	var th: int = _ts.tile_h
	for list in [_atlas_imgs, _shore_imgs, _smask_imgs]:
		list.clear()
		for i in _chunks_x * cy:
			var img := Image.create_empty(CHUNK * tw, CHUNK * th, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			list.append(img)
	_atlas_texs.clear()
	_shore_texs.clear()
	_smask_texs.clear()
	for i in _atlas_imgs.size():
		_atlas_texs.append(ImageTexture.create_from_image(_atlas_imgs[i]))
		_shore_texs.append(ImageTexture.create_from_image(_shore_imgs[i]))
		_smask_texs.append(ImageTexture.create_from_image(_smask_imgs[i]))
	_atlas_size = Vector2(CHUNK * tw, CHUNK * th)


func _chunk_of(c: Vector2i) -> int:
	return (c.y / CHUNK) * _chunks_x + c.x / CHUNK


# マスの模様を描く場所（そのマスが入っている小さな絵の中の、箱の左上）
func _box_of(c: Vector2i) -> Vector2i:
	return Vector2i((c.x % CHUNK) * _ts.tile_w, (c.y % CHUNK) * _ts.tile_h)


func atlas_of(c: Vector2i) -> ImageTexture:
	return _atlas_texs[_chunk_of(c)]


func _upload_chunks(r: Rect2i) -> void:
	var done := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var k := _chunk_of(Vector2i(x, y))
			if done.has(k):
				continue
			done[k] = true
			_atlas_texs[k].update(_atlas_imgs[k])
			_shore_texs[k].update(_shore_imgs[k])
			_smask_texs[k].update(_smask_imgs[k])


# ---------- 角の高さ ----------
# 角（頂点）ごとに、集まる4マスを「登れる差でつながっている組」に分け、組ごとに高さの平均を1つ決める。
# 同じ組のマスは同じ角の高さを使うので、斜面にすき間ができない。
var vertex_bright := {}              # "角のキー:組" → 明るさ（なめらかな明暗に使う）


# r = 変わったマスの範囲。その角（頂点）を作り直し、まわりのマスの明るさも作り直す
func _compute_corners(rc: Rect2i) -> void:
	var all := Rect2i(0, 0, _map.width, _map.height)
	# 角 v に集まるマス：0=左上(v-1,v-1) 1=右上(v,v-1) 2=左下(v-1,v) 3=右下(v,v)
	# そのマスから見て、角 v は どの角か：左上のマスなら「下(2)」、右上なら「左(3)」、左下なら「右(1)」、右下なら「上(0)」
	var around := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]
	var which := [2, 3, 1, 0]
	var links := [[0, 1], [0, 2], [1, 3], [2, 3]]
	for vy in range(rc.position.y, rc.end.y + 1):
		for vx in range(rc.position.x, rc.end.x + 1):
			var v := Vector2i(vx, vy)
			var cells := []
			var hs := []
			var ok := []
			for k in 4:
				var c: Vector2i = v + around[k]
				cells.append(c)
				var inb: bool = _map.in_bounds(c)
				ok.append(inb)
				hs.append(float(_map.h_at(c)) if inb else 0.0)
			# 組分け（小さな union-find）
			var g := [0, 1, 2, 3]
			for l in links:
				var a: int = l[0]
				var b: int = l[1]
				if ok[a] and ok[b] and _linked(cells[a], cells[b]):
					var ra: int = _root(g, a)
					var rb: int = _root(g, b)
					g[ra] = rb
			# 組ごとの高さ（平均。水につながる組は水面の高さ）
			var group_h := {}
			for k in 4:
				if not ok[k]:
					continue
				var r := _root(g, k)
				if group_h.has(r):
					continue
				var sum := 0.0
				var cnt := 0
				var water_level := INF
				for j in 4:
					if ok[j] and _root(g, j) == r:
						sum += hs[j]
						cnt += 1
						if _is_water(cells[j]):
							water_level = minf(water_level, hs[j])
				group_h[r] = water_level if water_level < INF else sum / cnt
			for k in 4:
				if not ok[k]:
					continue
				var hv: float = group_h[_root(g, k)]
				if _is_water(cells[k]):
					hv = hs[k]
				elif _chamfer(k, cells, ok, hs, g):
					# 段差の出っ張った角：残り3マスが1つの低い組なら、角をその高さまで斜めに落とす
					hv = group_h[_root(g, _other(k))]
				corner_h[_map.idx(cells[k])][which[k]] = hv
	# 明るさ（光は画面の左上＝地図の -x 側から）
	var r1 := rc.grow(1).intersection(all)
	for y in range(r1.position.y, r1.end.y):
		for x in range(r1.position.x, r1.end.x):
			var c := Vector2i(x, y)
			var hs: Array = corner_h[_map.idx(c)]
			var dhdx: float = ((hs[1] - hs[0]) + (hs[2] - hs[3])) * 0.5
			var dhdy: float = ((hs[3] - hs[0]) + (hs[2] - hs[1])) * 0.5
			var avg: float = (hs[0] + hs[1] + hs[2] + hs[3]) * 0.25
			var b := 1.0 + 0.045 * dhdx + 0.015 * dhdy + 0.003 * avg
			brightness[_map.idx(c)] = clampf(b, 0.6, 1.4)
			var full: Image = _ts.layer_tiles[_layer_at(c)][15]
			bank_color[_map.idx(c)] = full.get_pixel(_ts.tile_w / 2, _ts.tile_h / 2)
	# 角ごとの明るさ：同じ高さを共有するマスの明るさの平均（三角形の中でなめらかに変わる）
	var verts := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	var r2 := rc.grow(2).intersection(all)
	for y in range(r2.position.y, r2.end.y):
		for x in range(r2.position.x, r2.end.x):
			var c := Vector2i(x, y)
			var hs: Array = corner_h[_map.idx(c)]
			var cols := PackedColorArray()
			for k in 4:
				var v: Vector2i = c + verts[k]
				var sum := 0.0
				var cnt := 0
				for a in around:
					var nb: Vector2i = v + a
					if not _map.in_bounds(nb):
						continue
					var nh: Array = corner_h[_map.idx(nb)]
					# nb から見た角 v の番号
					var kk: int = which[around.find(nb - v)]
					if absf(nh[kk] - hs[k]) < 0.01:
						sum += brightness[_map.idx(nb)]
						cnt += 1
				var bb := sum / maxi(cnt, 1)
				cols.append(Color(bb, bb, bb))
			_vertex_colors[_map.idx(c)] = cols


var _vertex_colors := []


# 隣り合う2マスの地面をつなげるか（つなぐ＝なめらかな斜面、つながない＝段差・崖）
#  - 高さが同じならつなぐ
#  - どちらかに「段差を残す」の印（edge = 1）があればつながない
#  - 水どうしは同じ高さの時だけ（段の違う水面の間は滝）
#  - それ以外は、差が登れる大きさ（max_step）以内ならつなぐ
func _linked(a: Vector2i, b: Vector2i) -> bool:
	var ha: int = _map.h_at(a)
	var hb: int = _map.h_at(b)
	if ha == hb:
		return true
	if _map.edge[_map.idx(a)] == 1 or _map.edge[_map.idx(b)] == 1:
		return false
	if _is_water(a) and _is_water(b):
		return false
	return absi(ha - hb) <= _climb


# 「段差を残す」岸の、出っ張った角を落とすか。
# 角に集まる4マスのうち k だけが高く、残り3マスがつながった1つの組で、
# k とその隣は「印が無ければ斜面でつながる差」（登れる差・崖ではない）のとき。
# 斜めに並んだ川岸の階段状のギザギザが、斜めの線になる。
func _chamfer(k: int, cells: Array, ok: Array, hs: Array, g: Array) -> bool:
	for j in 4:
		if not ok[j] or _is_water(cells[j]):
			return false   # 液体の岸は「段差の岸（_find_shores）」で波打った縁にするので、角は落とさない
	var o := _other(k)
	var r := _root(g, o)
	for j in 4:
		if j == k:
			continue
		if _root(g, j) != r or hs[j] >= hs[k]:
			return false
	if _root(g, k) == r:
		return false
	# k と辺で接する2マス（k の左右・上下）。それぞれ「印が無ければつながる」差か
	for j in _adjacent(k):
		if absf(hs[k] - hs[j]) > _climb:
			return false
	return true


# 角に集まる4マス（0=左上 1=右上 2=左下 3=右下）のうち、k と辺で接する2マス
func _adjacent(k: int) -> Array:
	return [[1, 2], [0, 3], [0, 3], [1, 2]][k]


# k 以外のマスを1つ（組の代表を調べるため）
func _other(k: int) -> int:
	return 3 if k == 0 else 0


func _root(g: Array, i: int) -> int:
	while g[i] != i:
		i = g[i]
	return i


# 液体（水・マグマ・毒沼・浅瀬）のマスか。液体の表面は平ら
func _is_water(c: Vector2i) -> bool:
	return _map.in_bounds(c) and _ts.layer_liquid[_layer_at(c)]


func corners_of(c: Vector2i) -> Array:
	if _map.in_bounds(c):
		return corner_h[_map.idx(c)]
	return [BASE_H, BASE_H, BASE_H, BASE_H]


# 地図の中の好きな位置の地面の高さ（角の高さを混ぜる）。ユニットや飾りを斜面に沿わせるのに使う
func ground_at(cx: float, cy: float) -> float:
	var c := Vector2i(floori(cx), floori(cy))
	if not _map.in_bounds(c):
		return 0.0
	var hs: Array = corners_of(c)
	var u := cx - c.x
	var v := cy - c.y
	# 描くときと同じく、上の角と下の角を結ぶ線で2枚の三角形に分けて求める
	if u >= v:
		return hs[0] + (hs[1] - hs[0]) * u + (hs[2] - hs[1]) * v
	return hs[0] + (hs[2] - hs[3]) * u + (hs[3] - hs[0]) * v


# ---------- 平らなひし形を組み立てたアトラス ----------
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


func _layer_at(c: Vector2i) -> int:
	return _ts.layer_of(_map.terrain[_map.idx(c)])


# 角 v のまわりの模様を混ぜるとき、隣のマス n の地形を使うか。
# その角で、隣の地面の高さが自分と同じ（面がつながっている）ときだけ混ぜる。
# 段差の所では混ぜない（高い方の地面に水の模様が乗らない）が、角を落とした所では水際の模様がつながる
func _eff_layer_at(self_c: Vector2i, n: Vector2i, v: Vector2i, mine: float) -> int:
	if not _map.in_bounds(n):
		return _layer_at(self_c)
	var k: int = [Vector2i(1, 1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, 0)].find(v - n)
	var theirs: float = corner_h[_map.idx(n)][[2, 3, 1, 0][k]]
	if absf(theirs - mine) > 0.01:
		return _layer_at(self_c)
	return _layer_at(n)


func _build_atlas(r: Rect2i) -> void:
	var tw: int = _ts.tile_w
	var th: int = _ts.tile_h
	# 角ごとのタイルの置き場所（マスの箱の左上から）と、使う4分の1
	var corners := [[Vector2i(0, 0), "B", Vector2i(0, -th / 2)], [Vector2i(1, 0), "L", Vector2i(tw / 2, 0)],
		[Vector2i(1, 1), "T", Vector2i(0, th / 2)], [Vector2i(0, 1), "R", Vector2i(-tw / 2, 0)]]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var img: Image = _atlas_imgs[_chunk_of(c)]
			var box := _box_of(c)
			img.fill_rect(Rect2i(box, Vector2i(tw, th)), Color(0, 0, 0, 0))
			var hs: Array = corner_h[_map.idx(c)]
			for ci in 4:
				var cq: Array = corners[ci]
				var v: Vector2i = c + cq[0]
				var mine: float = hs[ci]
				# 角に集まる4マスの層を先に1回だけ調べる
				var l0 := _eff_layer_at(c, v + Vector2i(-1, -1), v, mine)
				var l1 := _eff_layer_at(c, v + Vector2i(0, -1), v, mine)
				var l2 := _eff_layer_at(c, v + Vector2i(-1, 0), v, mine)
				var l3 := _eff_layer_at(c, v, v, mine)
				# いちばん低い層より下は、その層の全面の模様で隠れるので描かない
				var lo := mini(mini(l0, l1), mini(l2, l3))
				var hi := maxi(maxi(l0, l1), maxi(l2, l3))
				for p in range(lo, hi + 1):
					var bits := (1 if l0 >= p else 0) | (2 if l1 >= p else 0) | (4 if l2 >= p else 0) | (8 if l3 >= p else 0)
					if bits != 0:
						_blend_quarter(img, _ts.layer_tiles[p][bits], _masks[cq[1]], box + cq[2])


# 4分の1の模様を、箱の外にはみ出さないように重ねる（隣のマスの箱を汚さない）
func _blend_quarter(img: Image, tile: Image, mask: Image, at: Vector2i) -> void:
	var tw: int = _ts.tile_w
	var th: int = _ts.tile_h
	var src := Rect2i(0, 0, tw, th)
	img.blend_rect_mask(tile, mask, src, at)


func _cell_uvs(c: Vector2i) -> PackedVector2Array:
	var tw: float = _ts.tile_w
	var th: float = _ts.tile_h
	var o := Vector2(_box_of(c))
	# ひし形の角を、ほんの少し（UV_INSET ピクセル）内側に寄せる。
	# 斜面では三角形がゆがむので、ぴったり端を指すと外側の透明な画素を拾って、マスの境目に黒い線が出るため
	var i := UV_INSET
	return PackedVector2Array([
		(o + Vector2(tw / 2, i)) / _atlas_size, (o + Vector2(tw - i * 2.0, th / 2)) / _atlas_size,
		(o + Vector2(tw / 2, th - i)) / _atlas_size, (o + Vector2(i * 2.0, th / 2)) / _atlas_size])


func _cell_points(c: Vector2i, hs: Array, off: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		proj(c.x, c.y, hs[0]) + off, proj(c.x + 1, c.y, hs[1]) + off,
		proj(c.x + 1, c.y + 1, hs[2]) + off, proj(c.x, c.y + 1, hs[3]) + off])


# ---------- 段差の岸（波打った縁の段差） ----------
# 「段差を残す」の印で、陸と液体（水・浅瀬など）が段違いになっている所は、
# 同じ高さのときと同じ波打った水際の形を作り、その形を下へ押し出して段差の面にする。
#  - 陸のマス：水面の高さに水を敷き → 陸の部分の形を水面から陸の高さまで押し出し → 陸の部分を描く
#  - 水のマス：ふつうに水を描き → はみ出してくる陸の部分を同じように押し出して描く
# マスの辺に沿った直線の崖にならず、プロトタイプ03のような水際の形のまま段差になる
const SHORE_MAX := 12                # これより大きい差は、今まで通りの崖にする

var _shores := {}                    # マス → {"low": 水面の高さ, "high": 陸の高さ, "liquid": 液体の層, "bank": 面の色}
var shore_atlas: ImageTexture        # 陸の部分だけ（液体の層を抜いた）模様
var shore_mask: ImageTexture         # 陸の部分の形（白）。押し出しの面に使う
var _liquid_tex := {}                # 液体の層 → 1枚の水面の模様


func _step_pair(a: Vector2i, b: Vector2i) -> bool:
	var wa := _is_water(a)
	var wb := _is_water(b)
	if wa == wb:
		return false
	var land := b if wa else a
	var liq := a if wa else b
	var d: int = _map.h_at(land) - _map.h_at(liq)
	return d > 0 and d <= SHORE_MAX and not _linked(a, b)


func _find_shores(r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_shores.erase(Vector2i(x, y))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var n := c + Vector2i(dx, dy)
					if (dx == 0 and dy == 0) or not _map.in_bounds(n) or not _step_pair(c, n):
						continue
					var liq := c if _is_water(c) else n
					var land := n if _is_water(c) else c
					var info: Dictionary = _shores.get(c, {"low": INF, "high": -INF})
					info["low"] = minf(info["low"], float(_map.h_at(liq)))
					info["high"] = maxf(info["high"], float(_map.h_at(land)))
					if not info.has("liquid") or float(_map.h_at(liq)) <= info["low"]:
						info["liquid"] = _layer_at(liq)
					info["bank"] = bank_color[_map.idx(land)]
					_shores[c] = info
	for info in _shores.values():
		var layer: int = info["liquid"]
		if not _liquid_tex.has(layer):
			_liquid_tex[layer] = ImageTexture.create_from_image(_ts.layer_tiles[layer][15])


# 陸の部分だけの模様。段差の岸の向こう側も「同じ高さ」とみなして混ぜ、液体の層は描かない
func _build_shore_atlas(r: Rect2i) -> void:
	var tw: int = _ts.tile_w
	var th: int = _ts.tile_h
	var corners := [[Vector2i(0, 0), "B", Vector2i(0, -th / 2)], [Vector2i(1, 0), "L", Vector2i(tw / 2, 0)],
		[Vector2i(1, 1), "T", Vector2i(0, th / 2)], [Vector2i(0, 1), "R", Vector2i(-tw / 2, 0)]]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var cc := Vector2i(x, y)
			var bb := Rect2i(_box_of(cc), Vector2i(tw, th))
			_shore_imgs[_chunk_of(cc)].fill_rect(bb, Color(0, 0, 0, 0))
			_smask_imgs[_chunk_of(cc)].fill_rect(bb, Color(0, 0, 0, 0))
	for c in _shores:
		if not r.has_point(c):
			continue
		var img: Image = _shore_imgs[_chunk_of(c)]
		var box := _box_of(c)
		for p in _ts.layer_tiles.size():
			if _ts.layer_liquid[p]:
				continue
			for ci in 4:
				var cq: Array = corners[ci]
				var v: Vector2i = c + cq[0]
				var mine: float = corner_h[_map.idx(c)][ci]
				var bits := 0
				var around := [v + Vector2i(-1, -1), v + Vector2i(0, -1), v + Vector2i(-1, 0), v]
				for k in 4:
					var n: Vector2i = around[k]
					var lay := _shore_layer(c, n, v, mine)
					if lay >= p and not _ts.layer_liquid[lay]:
						bits |= 1 << k
				if bits == 0:
					continue
				_blend_quarter(img, _ts.layer_tiles[p][bits], _masks[cq[1]], box + cq[2])
		var mask: Image = _smask_imgs[_chunk_of(c)]
		for y in range(box.y, box.y + th):
			for x in range(box.x, box.x + tw):
				if img.get_pixel(x, y).a > 0.0:
					mask.set_pixel(x, y, Color(1, 1, 1, 1))


func _shore_layer(c: Vector2i, n: Vector2i, v: Vector2i, mine: float) -> int:
	if not _map.in_bounds(n):
		return _layer_at(c)
	if n != c and (_step_pair(c, n) or (_shores.has(n) and _is_water(c) and _is_water(n))):
		return _layer_at(n)
	return _eff_layer_at(c, n, v, mine)


func _draw_shore(canvas: CanvasItem, c: Vector2i, hs: Array, off: Vector2, vc: PackedColorArray) -> void:
	var info: Dictionary = _shores[c]
	var low: float = info["low"]
	var uv := _cell_uvs(c)
	# 陸の部分の高さ：陸のマスは自分の角の高さ、水のマスは隣の陸の高さ
	var top: Array = hs.duplicate()
	if _is_water(c):
		top = [info["high"], info["high"], info["high"], info["high"]]
		var pts := _cell_points(c, hs, off)
		canvas.draw_polygon(pts, PackedColorArray([vc[0], vc[1], vc[2], vc[3]]), uv, atlas_of(c))
	else:
		# 足元に水を敷く
		var wpts := _cell_points(c, [low, low, low, low], off)
		var luv := PackedVector2Array([Vector2(0.5, 0), Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5)])
		var wc := Color(0.92, 0.92, 0.92)
		canvas.draw_polygon(wpts, PackedColorArray([wc, wc, wc, wc]), luv, _liquid_tex[info["liquid"]])
	# 陸の部分の形を、水面から上へ1px ずつ押し出す（下ほど暗く）
	var depth := 0.0
	for k in 4:
		depth = maxf(depth, float(top[k]) - low)
	var slices := int(ceil(depth * _px))
	var bank: Color = info["bank"]
	for i in range(slices, 0, -1):
		var drop := float(i) / _px
		var hh := []
		for k in 4:
			hh.append(maxf(low, float(top[k]) - drop))
		var t := float(i) / maxf(1.0, float(slices))
		var col := bank.darkened(0.30 + 0.30 * t)
		if i == slices:
			col = bank.darkened(0.75)   # 水際の線
		var spts := _cell_points(c, hh, off)
		canvas.draw_polygon(spts, PackedColorArray([col, col, col, col]), uv, _smask_texs[_chunk_of(c)])
	# 陸の部分
	var tpts := _cell_points(c, top, off)
	canvas.draw_polygon(PackedVector2Array([tpts[0], tpts[1], tpts[2]]), PackedColorArray([vc[0], vc[1], vc[2]]), PackedVector2Array([uv[0], uv[1], uv[2]]), _shore_texs[_chunk_of(c)])
	canvas.draw_polygon(PackedVector2Array([tpts[0], tpts[2], tpts[3]]), PackedColorArray([vc[0], vc[2], vc[3]]), PackedVector2Array([uv[0], uv[2], uv[3]]), _shore_texs[_chunk_of(c)])


# ---------- 描く ----------
# マス c の上面と手前の面を、canvas（CanvasItem）に描く。off は地図(0,0,0)の画面上の位置
func draw_cell(canvas: CanvasItem, c: Vector2i, off: Vector2, record_falls := false) -> void:
	var hs: Array = corners_of(c)
	var pts := _cell_points(c, hs, off)
	var uv := _cell_uvs(c)
	var vc: PackedColorArray = _vertex_colors[_map.idx(c)]
	if canvas != null and depth_mode:
		var d := _depth_uvs(c)
		var w := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
		canvas.draw_polygon(PackedVector2Array([pts[0], pts[1], pts[2]]), w, PackedVector2Array([d[0], d[1], d[2]]))
		canvas.draw_polygon(PackedVector2Array([pts[0], pts[2], pts[3]]), w, PackedVector2Array([d[0], d[2], d[3]]))
	elif canvas != null and _shores.has(c):
		_draw_shore(canvas, c, hs, off, vc)
	elif canvas != null:
		canvas.draw_polygon(PackedVector2Array([pts[0], pts[1], pts[2]]), PackedColorArray([vc[0], vc[1], vc[2]]), PackedVector2Array([uv[0], uv[1], uv[2]]), atlas_of(c))
		canvas.draw_polygon(PackedVector2Array([pts[0], pts[2], pts[3]]), PackedColorArray([vc[0], vc[2], vc[3]]), PackedVector2Array([uv[0], uv[2], uv[3]]), atlas_of(c))
	# 手前左の辺（左の角3・下の角2）と、手前の (x, y+1) の上の角0・右の角1
	_draw_face(canvas, c, hs, 3, 2, c + Vector2i(0, 1), 0, 1, off, 0.82, record_falls)
	# 手前右の辺（右の角1・下の角2）と、手前の (x+1, y) の上の角0・左の角3
	_draw_face(canvas, c, hs, 1, 2, c + Vector2i(1, 0), 0, 3, off, 0.62, record_falls)


func _draw_face(canvas: CanvasItem, c: Vector2i, hs: Array, ka: int, kb: int, n: Vector2i, na: int, nb: int, off: Vector2, shade: float, record_falls: bool) -> void:
	if _map.in_bounds(n) and _step_pair(c, n):
		return   # 段差の岸の面は、波打った縁を押し出して描く（_draw_shore）
	var hn: Array = corners_of(n)
	var ha: float = hs[ka]
	var hb: float = hs[kb]
	var la: float = minf(hn[na], ha)
	var lb: float = minf(hn[nb], hb)
	if ha - la < 0.25 and hb - lb < 0.25:
		return
	var verts := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	var va: Vector2i = c + verts[ka]
	var vb: Vector2i = c + verts[kb]
	var quad := PackedVector2Array([proj(va.x, va.y, ha) + off, proj(vb.x, vb.y, hb) + off,
		proj(vb.x, vb.y, lb) + off, proj(va.x, va.y, la) + off])
	var diff := maxf(ha - la, hb - lb)
	var inside: bool = _map.in_bounds(n)
	if canvas != null and depth_mode:
		# 深度の絵：面のどこでも「その辺の位置の奥行き」を書く（滝の面も含む）
		var da := Vector2(va.x + va.y + DEPTH_BIAS, 0)
		var db := Vector2(vb.x + vb.y + DEPTH_BIAS, 0)
		canvas.draw_polygon(quad, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), PackedVector2Array([da, db, db, da]))
		return
	if _is_water(c) and inside:
		if record_falls:
			waterfalls.append({"pts": quad, "x": c.x, "y": c.y, "shade": shade, "colors": _ts.layer_fall[_layer_at(c)],
				"da": va.x + va.y + DEPTH_BIAS, "db": vb.x + vb.y + DEPTH_BIAS})
		return
	if canvas == null:
		return
	if diff > _climb or not inside:
		var uvs := PackedVector2Array()
		for p in quad:
			uvs.append(p / 16.0)
		var s := Color(shade, shade, shade)
		canvas.draw_polygon(quad, PackedColorArray([s, s, s, s]), uvs, cliff_tex)
	else:
		var bc: Color = bank_color[_map.idx(c)]
		var top := bc.darkened(1.0 - shade + 0.15)
		var bottom := bc.darkened(1.0 - shade + 0.35)
		canvas.draw_polygon(quad, PackedColorArray([top, top, bottom, bottom]))


# 地図の外周：一番近い地図のマスの模様を、低い所に暗く描く
func draw_ring_cell(canvas: CanvasItem, c: Vector2i, off: Vector2) -> void:
	var cc := Vector2i(clampi(c.x, 0, _map.width - 1), clampi(c.y, 0, _map.height - 1))
	var dist := maxi(maxi(-c.x, c.x - _map.width + 1), maxi(-c.y, c.y - _map.height + 1))
	var k := clampf(0.55 - 0.06 * dist, 0.12, 0.55)
	var col := Color(k, k, k)
	var hs := [BASE_H, BASE_H, BASE_H, BASE_H]
	var pts := _cell_points(c, hs, off)
	if depth_mode:
		canvas.draw_polygon(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), _depth_uvs(c))
		return
	var uv := _cell_uvs(cc)
	canvas.draw_polygon(pts, PackedColorArray([col, col, col, col]), uv, atlas_of(cc))


# 深度（奥行き）= 地図上の x + y。画面の同じ点に重なるものは、x + y が大きいほど手前にある。
# 地図の外周のマイナスの位置でも正の数になるよう DEPTH_BIAS を足す
func _depth_uvs(c: Vector2i) -> PackedVector2Array:
	var b := float(c.x + c.y) + DEPTH_BIAS
	return PackedVector2Array([Vector2(b, 0), Vector2(b + 1, 0), Vector2(b + 2, 0), Vector2(b + 1, 0)])


# 滝の位置を集める（描かずに、面の計算だけする）
func collect_waterfalls(off: Vector2) -> void:
	waterfalls.clear()
	for y in _map.height:
		for x in _map.width:
			draw_cell(null, Vector2i(x, y), off, true)


# 範囲 r の中のマスの滝だけを集め直す。戻り値：新しく集めた滝
func collect_waterfalls_rect(off: Vector2, r: Rect2i) -> Array:
	var keep: Array = []
	for w in waterfalls:
		if not r.has_point(Vector2i(w["x"], w["y"])):
			keep.append(w)
	waterfalls = keep
	var n0 := waterfalls.size()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			draw_cell(null, Vector2i(x, y), off, true)
	return waterfalls.slice(n0)


var _object_cells := {}


# 小さな飾り（草・花・森の木）は地形から自動でまく。オブジェクトを置いたマスにはまかない
func _scatter_decos(r: Rect2i) -> void:
	var keep: Array = []
	for d in decos:
		var p: Vector2 = d["pos"]
		if not r.has_point(Vector2i(floori(p.x), floori(p.y))):
			keep.append(d)
	decos = keep
	_object_cells.clear()
	for ob in _map.objects:
		for cc in _map.object_cells(ob):
			_object_cells[cc] = true
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if _map.blocked[_map.idx(c)] == 1 or _object_cells.has(c):
				continue
			var tid: String = _map.terrain[_map.idx(c)]
			var list: Array = _ts.scatter.get(tid, [])
			if list.is_empty():
				continue
			var roll := _hash01(x, y, 1)
			var acc := 0.0
			for e in list:
				acc += float(e["chance"])
				if roll < acc:
					var jx := 0.25 + _hash01(x, y, 2) * 0.5
					var jy := 0.25 + _hash01(x, y, 3) * 0.5
					decos.append({"id": String(e["deco"]), "pos": Vector2(x + jx, y + jy)})
					break


func _hash01(x: int, y: int, salt: int) -> float:
	var hv := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	hv = (hv ^ (hv >> 13)) * 1274126177
	hv = hv ^ (hv >> 16)
	return float(hv & 0xFFFF) / 65535.0
