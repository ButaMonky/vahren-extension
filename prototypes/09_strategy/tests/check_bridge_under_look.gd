# 橋の下の兵の見え方（#49・画面あり）。
# 中身の詰まった絵の橋（木の箱を並べた橋、under あり）の下にいる兵（lv 2）は、
# 城壁や家の奥の兵と同じ「影絵」（薄い色）で、橋の絵を通して見えること。
# 橋の上の兵（lv 1）と、何もない所の兵は今までどおりの色で描かれること。
# 影絵になるのは板の絵が掛かる所だけ：低い橋（高さ 6）の下の兵は、板の絵より上に出た頭がふつうの色で見えること。
# （見本は、動かない物の絵を全部消して描き直した同じ兵。板の絵の中は服の色のままではなく影絵）
# 画素を比べやすいように、地形の飾り（木・石）は消して描く。
# 橋の下の兵の影絵が、手前の物に重ならないこと：真上の橋の上の兵・手前の兵・手前の飾り（赤い柱）は、
# 何もない所に置いた同じ兵・同じ柱と画素がそっくり同じであること（ユニットの絵を消した画面との差で、絵の画素だけを比べる）。
# 幅3マスの低い橋（1×3マスの物を並べた橋。高さ 6、下を通れる高さ 4）の下の兵（奥の列・真ん中・手前の列・手前の端からはみ出しかけ）：
# 兵より手前の板（画面で兵と目の間にある板）の所だけが影絵で、兵の横や奥の板・板の外はふつうの色（見本とそっくり同じ）。
# どの画素が「手前の板」かは、試験の中で箱の形から求める（見本は、動かない物を消し、深度の絵からも物を消して描き直した同じ兵）。
# 兵の前へ回した板どうしの前後も崩れないこと（物は奥から手前の逆順に置く。兵のまわりの板が、兵のいない所の板と同じ見え方）。
# 反り橋（7×3マスの1つの物。マスごとの足場の高さが東西の両端 4・真ん中 10。下を通れる高さ 4）の下の兵（西の低い端・高い真ん中・下がる側の東の低い端）：
# 深度の絵の板の奥行きはマスごとの本当の上の面の高さで書くので、低い所の板が手前として扱われず、
# 幅の広い橋と同じく、兵より手前の板の所だけが影絵で、横や奥の板・板の外はふつうの色（どの画素が手前かは箱の形から求める）。
# 大きな板の絵が、自分が深度の絵に書いた奥行きに隠れず、手前の下の方まで描かれること。
# 環境変数 SHOT を付けると画面を /tmp/bridge_under_look_<種類>.png に保存する。
# LOOK_VARIANT=plain を付けると、同じ橋から under を外した地図を描くだけ（前後の画素比べ用。確かめはしない）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")

const BRIDGE_Y := 8
const CROSS_X := 13
const LOW_Y := 15      # 低い橋（高さ 6、下を通れる高さ 4）。下の兵は板の絵より上に頭が出る
const LOW_H := 6
const LOW_X := 6
const POST := Vector2i(6, 16)       # 低い橋の下の兵のすぐ手前の赤い柱（画面では兵の足のあたりに重なる）
const POST_REF := Vector2i(25, 17)  # くらべる見本の赤い柱（何もない所）
const W := 30
const H := 32
# 幅3マスの低い橋：x = WX0〜WX1-1、y = WY0〜WY0+2 のマス。1×3マスの物を並べる
const WX0 := 5
const WX1 := 22
const WY0 := 22
const WY1 := 25
const WIDE_H := 6
# 幅の広い橋の下の兵：[x, 目的地の y, 名前]。南から歩かせると目的地の 0.3 マスほど手前（南）で止まる
const WIDE_UNITS := [[6, 22.25, "奥の列"], [11, 23.2, "真ん中"], [16, 24.2, "手前の列"], [20, 24.55, "手前の端からはみ出しかけ"]]
# 反り橋：x = AX0〜AX0+6、y = AY0〜AY0+2 のマスの1つの物。東西の列ごとの足場の高さ（土台から）
const AX0 := 23
const AY0 := 21
const ARCH_H := [4, 6, 8, 10, 8, 6, 4]
const ARCH_DEEP := 3
# 反り橋の下の兵：[x, 目的地の y, 名前]。南（y = 26）から歩かせる。画面で兵どうしの数える範囲（横 80 画素）が重ならないよう離す
const ARCH_UNITS := [[23, 22.0, "西の低い端"], [26, 22.0, "高い真ん中"], [29, 21.05, "下がる側の東の低い端（奥の列）"]]

var ok := 0
var ng := 0


func check(label: String, cond: bool) -> void:
	if cond: ok += 1
	else:
		ng += 1
		print("NG ", label)


# ユニットの服の青（影絵ではない色）か
static func is_blue(c: Color) -> bool:
	return c.b > 0.6 and c.r < 0.35 and c.g < 0.55 and c.b > c.g + 0.25


# 橋の板（茶色）か。橋の絵の色は赤が強く青が弱い
static func is_deck(c: Color) -> bool:
	return c.r > c.b + 0.12 and c.g > c.b + 0.02


# 影絵の色か（青みの影絵の色が茶色の橋に半透明で重なった色。服そのままの青ではない）
static func is_ghost(c: Color) -> bool:
	return c.b > c.r + 0.03 and c.b > c.g + 0.02 and c.b > 0.35 and not is_blue(c)


# 幅の広い橋の絵の色（上の面・手前の左の面・手前の右の面）のどれかか
static func is_wide_deck(c: Color) -> bool:
	for w in [Color("#b8894e"), Color("#7a5530"), Color("#6a4828")]:
		if absf(c.r - w.r) < 0.01 and absf(c.g - w.g) < 0.01 and absf(c.b - w.b) < 0.01: return true
	return false


# 赤い柱の色か
static func is_red(c: Color) -> bool:
	return c.r > c.g + 0.25 and c.r > c.b + 0.25


# 草の色か（足元の影も草の色のまま暗くなるだけ）
static func is_grass(c: Color) -> bool:
	return c.g > c.r + 0.03 and c.g > c.b + 0.03


# 見本（何もない所に置いた絵）の絵の画素の、足元からのずれの一覧。絵の画素 = 絵を消した画面と違い、草の色でない所
static func mask_of(img: Image, bare: Image, ref: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var o := Vector2i(ref.round())
	for y in range(o.y - 90, o.y + 10):
		for x in range(o.x - 40, o.x + 40):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height(): continue
			var c := img.get_pixel(x, y)
			if c != bare.get_pixel(x, y) and not is_grass(c): out.append(Vector2i(x, y) - o)
	return out


# 見本の絵の画素を、at に置いた同じ絵の画素と比べる。違う画素の数と、比べた画素の数を返す。
# keep があれば、keep に合う画素（画面の位置で選ぶ）だけを比べる
static func diff_at(img: Image, ref: Vector2, mask: Array[Vector2i], at: Vector2, keep := Callable()) -> Vector2i:
	var r := Vector2i(ref.round())
	var a := Vector2i(at.round())
	var n := Vector2i.ZERO
	for d in mask:
		var q := a + d
		if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height(): continue
		if keep.is_valid() and not keep.call(q): continue
		n.y += 1
		if img.get_pixel(q.x, q.y) != img.get_pixel(r.x + d.x, r.y + d.y): n.x += 1
	return n


# 足元のまわりの画素を数える。skip の画素（ほかの兵の絵）は数えない
static func count_at(img: Image, at: Vector2, skip := {}) -> Dictionary:
	var n := {"blue": 0, "ghost": 0, "deck": 0}
	for y in range(int(at.y) - 90, int(at.y) + 10):
		for x in range(int(at.x) - 40, int(at.x) + 40):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height(): continue
			if skip.has(Vector2i(x, y)): continue
			var c := img.get_pixel(x, y)
			if is_blue(c): n.blue += 1
			elif is_ghost(c): n.ghost += 1
			elif is_deck(c): n.deck += 1
	return n


# 1×3マス・高さ WIDE_H の箱の絵（上の面・手前の2つの面）。足元の点は最初のマスのひし形の中心。[絵の場所, 足元の点]
static func wide_deck_png() -> Array:
	var zt := WIDE_H * 2
	var img := Image.create_empty(66, 32 + zt + 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var foot := Vector2i(49, zt + 9)
	var top := Color("#b8894e")
	var left := Color("#7a5530")
	var right := Color("#6a4828")
	for iy in img.get_height():
		for ix in img.get_width():
			var sx := ix + 0.5 - foot.x
			var sy := iy + 0.5 - foot.y
			# 上の面（z = WIDE_H）
			var a := sx / 16.0
			var b := (sy + 8.0 + zt) / 8.0
			var x := (a + b) / 2.0
			var y := (b - a) / 2.0
			if x >= 0.0 and x <= 1.0 and y >= 0.0 and y <= 3.0:
				img.set_pixel(ix, iy, top)
				continue
			# 手前の左の面（y = 3）
			x = 3.0 + sx / 16.0
			var z := ((x + 3.0) * 8.0 - 8.0 - sy) / 2.0
			if x >= 0.0 and x <= 1.0 and z >= 0.0 and z <= WIDE_H:
				img.set_pixel(ix, iy, left)
				continue
			# 手前の右の面（x = 1）
			y = 1.0 - sx / 16.0
			z = ((1.0 + y) * 8.0 - 8.0 - sy) / 2.0
			if y >= 0.0 and y <= 3.0 and z >= 0.0 and z <= WIDE_H:
				img.set_pixel(ix, iy, right)
	var path := "user://_test_wide_deck.png"
	img.save_png(path)
	return [path, foot]


# 反り橋の絵：マスごとの箱（上の面・手前の2つの面、地面まで）を奥のマスから順に描く。足元の点は最初のマスのひし形の中心。[絵の場所, 足元の点]
static func arch_deck_png() -> Array:
	var top_h: int = ARCH_H.max()
	var zt := top_h * 2
	var cols := ARCH_H.size()
	var foot := Vector2i(ARCH_DEEP * 16 + 1, zt + 9)
	var img := Image.create_empty(foot.x + cols * 16 + 2, foot.y + (cols + ARCH_DEEP) * 8 - 8 + 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cells: Array[Vector2i] = []
	for i in cols:
		for j in ARCH_DEEP: cells.append(Vector2i(i, j))
	cells.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return p.x + p.y < q.x + q.y)
	for iy in img.get_height():
		for ix in img.get_width():
			var sx := ix + 0.5 - foot.x
			var sy := iy + 0.5 - foot.y
			var a := sx / 16.0
			for c in cells:
				var h: float = ARCH_H[c.x]
				var b := (sy + 8.0 + 2.0 * h) / 8.0
				var x := (a + b) / 2.0
				var y := (b - a) / 2.0
				if x >= c.x and x <= c.x + 1 and y >= c.y and y <= c.y + 1:
					img.set_pixel(ix, iy, Color("#b8894e"))
					continue
				x = c.y + 1 + a
				var z := ((x + c.y + 1) * 8.0 - 8.0 - sy) / 2.0
				if x >= c.x and x <= c.x + 1 and z >= 0.0 and z <= h:
					img.set_pixel(ix, iy, Color("#7a5530"))
					continue
				y = c.x + 1 - a
				z = ((c.x + 1 + y) * 8.0 - 8.0 - sy) / 2.0
				if y >= c.y and y <= c.y + 1 and z >= 0.0 and z <= h:
					img.set_pixel(ix, iy, Color("#6a4828"))
	var path := "user://_test_arch_deck.png"
	img.save_png(path)
	return [path, foot]


func _initialize() -> void:
	var plain := OS.get_environment("LOOK_VARIANT") == "plain"
	var m := BattleMap.blank_dict(W, H)
	# 木の箱の橋：高さ 20 の板の箱を東西に並べる。中身の詰まった絵なので、下の兵は今まで箱の横の面に隠れていた
	var def := {"name": "試しの箱の橋", "category": "道", "height": 20, "walkable": true, "passable": false,
		"block": {"top": "#b8894e", "side": "#7a5530", "pattern": "planks"}, "cells": [[0, 0]]}
	if not plain: def["under"] = {"clearance": 16}
	# 低い橋：高さ 10 の板。下を通れる高さ 8 なので兵は通れて、板より上に体が出る
	var low := def.duplicate(true)
	low["height"] = LOW_H
	if not plain: low["under"] = {"clearance": 4}
	# 赤い柱：通れる飾り（深度の絵には書かれない、木と同じ扱いの物）
	var post := {"name": "試しの赤い柱", "category": "飾り", "height": 6, "passable": true,
		"block": {"top": "#e02828", "side": "#b01818"}, "cells": [[0, 0]]}
	# 幅3マスの低い橋：1×3マスの物（絵は wide_deck_png）。物ごとに平らな奥行き1つでは、兵の横や奥の板まで影絵になっていた
	var wide_art := wide_deck_png()
	var wide := {"name": "試しの幅の広い橋", "category": "道", "height": WIDE_H, "walkable": true, "passable": false,
		"image": wide_art[0], "foot": [wide_art[1].x, wide_art[1].y], "cells": [[0, 0], [0, 1], [0, 2]]}
	if not plain: wide["under"] = {"clearance": 4}
	# 反り橋：7×3マスの1つの物。足場の高さはマスごと（footing）
	var arch_art := arch_deck_png()
	var arch_cells: Array = []
	var arch_footing := {}
	for i in ARCH_H.size():
		for j in ARCH_DEEP:
			arch_cells.append([i, j])
			arch_footing["%d,%d" % [i, j]] = ARCH_H[i]
	var arch := {"name": "試しの反り橋", "category": "道", "height": ARCH_H.max(), "walkable": true, "passable": false,
		"image": arch_art[0], "foot": [arch_art[1].x, arch_art[1].y], "cells": arch_cells, "footing": arch_footing}
	if not plain: arch["under"] = {"clearance": 4}
	var objects: Array = []
	objects.append({"id": "test_arch_bridge", "x": AX0, "y": AY0})
	for x in range(WX1 - 1, WX0 - 1, -1):   # 手前（東）から奥へ逆順に置く（前へ回した板どうしの前後の確かめ）
		objects.append({"id": "test_wide_bridge", "x": x, "y": WY0})
	for x in range(4, 24):
		objects.append({"id": "test_box_bridge", "x": x, "y": BRIDGE_Y})
	for x in range(3, LOW_X + 2):   # 右端は下の兵の右手前のマス（その上の兵の足元に、さらに手前の板が掛からないように）
		objects.append({"id": "test_low_bridge", "x": x, "y": LOW_Y})
	for c in [POST, POST_REF]:
		objects.append({"id": "test_red_post", "x": c.x, "y": c.y})
	m["objects"] = objects
	m["_object_trial"] = true
	m["_preview_objects"] = {"test_box_bridge": def, "test_low_bridge": low, "test_red_post": post, "test_wide_bridge": wide, "test_arch_bridge": arch}
	var path := "res://data/maps/_test_bridge_under_look.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var squads := [
		# 0：北から橋の下へ歩かせる兵
		{"team": 0, "leader": "knight", "troops": [], "x": CROSS_X, "y": 3, "facing": [0, 1], "hold": true},
		# 1：橋の上に置く兵（置かれた兵は橋の上に立つ）
		{"team": 0, "leader": "knight", "troops": [], "x": 9, "y": BRIDGE_Y, "facing": [1, 0], "hold": true},
		# 2：何もない所の兵（くらべる見本）
		{"team": 0, "leader": "knight", "troops": [], "x": 18, "y": 14, "facing": [1, 0], "hold": true},
		{"team": 1, "leader": "soldier", "troops": [], "x": W - 1, "y": 0, "facing": [-1, 0], "hold": true},
		# 4：橋の下へ来る兵の真上（橋の上）に立つ兵
		{"team": 0, "leader": "knight", "troops": [], "x": CROSS_X, "y": BRIDGE_Y, "facing": [1, 0], "hold": true},
		# 5：橋の下へ来る兵のすぐ手前（地面）に立つ兵。画面では下の兵の下半分に重なる
		{"team": 0, "leader": "knight", "troops": [], "x": CROSS_X + 1, "y": BRIDGE_Y + 1, "facing": [1, 0], "hold": true},
		# 6：南から低い橋の下へ歩かせる兵
		{"team": 0, "leader": "knight", "troops": [], "x": LOW_X, "y": 19, "facing": [0, -1], "hold": true},
		# 7：低い橋の上、下の兵の右手前のマス（橋の右端）に立つ兵。画面では下の兵の右半分（頭も）に重なる
		{"team": 0, "leader": "knight", "troops": [], "x": LOW_X + 1, "y": LOW_Y, "facing": [1, 0], "hold": true},
	]
	# 8〜：南から幅の広い橋の下へ歩かせる兵
	for e in WIDE_UNITS:
		squads.append({"team": 0, "leader": "knight", "troops": [], "x": int(e[0]), "y": H - 2, "facing": [0, -1], "hold": true})
	# 8 + WIDE_UNITS.size() 〜：南から反り橋の下へ歩かせる兵
	for e in ARCH_UNITS:
		squads.append({"team": 0, "leader": "knight", "troops": [], "x": int(e[0]), "y": 26, "facing": [0, -1], "hold": true})
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_bridge_under_look.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	main.view.set_collision(false)   # 試しの戦場の番号・高さの印を消す（画素を数える邪魔になる）
	# 木・石（地形の飾りと、地図に生えた木）を消す（見本と画素を比べる邪魔になる。どれも通れる物なので計算は変わらない）
	main.view.renderer.decos.clear()
	main.sim.map.objects = main.sim.map.objects.filter(func(o: Dictionary) -> bool: return String(o.get("id", "")).begins_with("test_"))
	main.view._add_statics()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var sim = main.sim
	var view = main.view
	var under_sq: int = sim.stage_squad_ids[0]
	var deck_sq: int = sim.stage_squad_ids[1]
	var open_sq: int = sim.stage_squad_ids[2]
	var under_u: int = sim.squad_leader[under_sq]
	var deck_u: int = sim.squad_leader[deck_sq]
	var open_u: int = sim.squad_leader[open_sq]
	var above_u: int = sim.squad_leader[sim.stage_squad_ids[4]]
	var front_u: int = sim.squad_leader[sim.stage_squad_ids[5]]
	var low_sq: int = sim.stage_squad_ids[6]
	var low_u: int = sim.squad_leader[low_sq]
	var low_deck_u: int = sim.squad_leader[sim.stage_squad_ids[7]]
	# 橋の下のマスの真ん中まで歩かせる（under が無い地図では、橋の手前で止まる）
	var target := Vector2(CROSS_X + 0.5, BRIDGE_Y + 0.5)
	var low_target := Vector2(LOW_X + 0.5, LOW_Y + 0.5)
	sim.order_move(under_sq, target)
	sim.order_move(low_sq, low_target)
	var wide_u: Array[int] = []
	for k in WIDE_UNITS.size():
		var sq: int = sim.stage_squad_ids[8 + k]
		wide_u.append(sim.squad_leader[sq])
		sim.order_move(sq, Vector2(float(WIDE_UNITS[k][0]) + 0.5, float(WIDE_UNITS[k][1])))
	var arch_u: Array[int] = []
	for k in ARCH_UNITS.size():
		var sq: int = sim.stage_squad_ids[8 + WIDE_UNITS.size() + k]
		arch_u.append(sim.squad_leader[sq])
		sim.order_move(sq, Vector2(float(ARCH_UNITS[k][0]) + 0.5, float(ARCH_UNITS[k][1])))
	for t in 600:
		sim.step()
		if (sim.pos[under_u] as Vector2).distance_to(target) < 0.15 and (sim.pos[low_u] as Vector2).distance_to(low_target) < 0.15: break
	var lv: PackedByteArray = sim.native.get_unit_layers()
	main.camera.position = view.world(CROSS_X, BRIDGE_Y + 2, view.renderer.ground_at(CROSS_X, BRIDGE_Y + 2))
	main.camera.zoom = Vector2(2, 2)
	for k in 12:
		view.advance(0.0)
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	# ユニット・物の絵（MultiMesh）だけを消した画面。絵の画素を見分けるのに使う
	view._sprites.visible = false
	for k in 3:
		await process_frame
	var bare := root.get_viewport().get_texture().get_image()
	view._sprites.visible = true
	if OS.get_environment("SHOT") != "":
		img.save_png("/tmp/bridge_under_look_%s.png" % ("plain" if plain else "under"))
	if plain:
		print("under の無い橋を描いた（確かめはしない）")
		quit(0)
		return
	var xf: Transform2D = root.get_final_transform() * root.get_canvas_transform()
	var at := func(u: int) -> Vector2:
		# 物の上に立つ兵は物の上の面の高さに描かれる（ground_corners と同じ）
		var p: Vector2 = sim.pos[u]
		var i: int = int(p.y) * sim.map.width + int(p.x)
		var h: float = float(sim.map.surface_at(i)) if sim.map.obj_add[i] > 0 else view.renderer.ground_at(p.x, p.y)
		return xf * view.world(p.x, p.y, h)
	# 橋の下の兵は地面の高さに描かれる（sprite_batch.cpp の unit_ground）
	var under_p: Vector2 = sim.pos[under_u]
	var under_at: Vector2 = xf * view.world(under_p.x, under_p.y, view.renderer.ground_at(under_p.x, under_p.y))
	var open_mask := mask_of(img, bare, at.call(open_u))
	var skip := {}   # 橋の下の兵の数え方から外す画素：真上の兵と手前の兵の絵
	for d in open_mask:
		skip[Vector2i((at.call(above_u) as Vector2).round()) + d] = true
		skip[Vector2i((at.call(low_deck_u) as Vector2).round()) + d] = true
		skip[Vector2i((at.call(front_u) as Vector2).round()) + d] = true
	var c_under := count_at(img, under_at, skip)
	var c_deck := count_at(img, at.call(deck_u))
	var c_open := count_at(img, at.call(open_u))
	var low_p: Vector2 = sim.pos[low_u]
	var low_at: Vector2 = xf * view.world(low_p.x, low_p.y, view.renderer.ground_at(low_p.x, low_p.y))
	var post_at := func(c: Vector2i) -> Vector2: return xf * view.world(c.x + 0.5, c.y + 0.5, view.renderer.ground_at(c.x + 0.5, c.y + 0.5))
	if OS.get_environment("SHOT") != "":
		for pair in [["under", under_at], ["deck", at.call(deck_u)], ["open", at.call(open_u)], ["above", at.call(above_u)],
				["front", at.call(front_u)], ["low", low_at], ["low_deck", at.call(low_deck_u)], ["post", post_at.call(POST)]]:
			var q: Vector2 = pair[1]
			img.get_region(Rect2i(int(q.x) - 40, int(q.y) - 90, 80, 100)).save_png("/tmp/bridge_under_look_win_%s.png" % pair[0])
	print("橋の下：", c_under, "　橋の上：", c_deck, "　何もない所：", c_open, "　lv ", [lv[under_u], lv[deck_u], lv[open_u]])
	check("下の兵は橋の下（lv 2）まで来た", lv[under_u] == 2 and under_p.distance_to(target) < 0.3)
	check("橋の上の兵は lv 1", lv[deck_u] == 1)
	check("何もない所の兵は見える", c_open.blue > 40)
	check("橋の上の兵は今までどおりの色で見える", c_deck.blue >= c_open.blue * 0.8)
	check("橋の下の兵は服の色のままでは描かれない（橋に隠れている）", c_under.blue < c_open.blue * 0.2)
	check("橋の下の兵は影絵で橋を通して見える（%d 画素）" % c_under.ghost, c_under.ghost >= c_open.blue * 0.5)
	check("橋の絵はそのまま描かれる（%d 画素）" % c_under.deck, c_under.deck > 1000)
	# 影絵が手前の物に重ならない：見本と画素がそっくり同じ
	var d_above := diff_at(img, at.call(open_u), open_mask, at.call(above_u))
	var d_front := diff_at(img, at.call(open_u), open_mask, at.call(front_u))
	var d_low_deck := diff_at(img, at.call(open_u), open_mask, at.call(low_deck_u))
	var d_post := diff_at(img, post_at.call(POST_REF), mask_of(img, bare, post_at.call(POST_REF)), post_at.call(POST))
	print("見本と違う画素（違う / 比べた）：真上 ", d_above, "　手前の兵 ", d_front, "　低い橋の上の兵 ", d_low_deck, "　手前の柱 ", d_post)
	check("真上の橋の上の兵は lv 1", lv[above_u] == 1)
	check("真上の橋の上の兵は、何もない所の兵と画素がそっくり同じ（影絵が重ならない）", d_above.y > 200 and d_above.x == 0)
	check("手前の兵は、何もない所の兵と画素がそっくり同じ", d_front.y > 200 and d_front.x == 0)
	check("低い橋の上の兵（下の兵の頭に重なる）は lv 1 で、何もない所の兵と画素がそっくり同じ", lv[low_deck_u] == 1 and d_low_deck.y > 200 and d_low_deck.x == 0)
	check("手前の赤い柱は、何もない所の柱と画素がそっくり同じ", d_post.y > 100 and d_post.x == 0)
	# 低い橋：このマスの板の上の面の奥の角より上（画面で）は板の絵の外、横の面の所は板の絵の中。
	# 見本は、動かない物の絵（橋・柱）を全部消して描き直した画面の同じ兵（同じ位置・同じ絵。地面の上なのでふつうの色）
	view.batcher.clear_statics()
	for k in 3:
		view.advance(0.0)
		await process_frame
	var lone := root.get_viewport().get_texture().get_image()
	if OS.get_environment("SHOT") != "":
		lone.save_png("/tmp/bridge_under_look_lone.png")
		bare.save_png("/tmp/bridge_under_look_bare.png")
	var top: Vector2 = xf * view.world(float(LOW_X), float(LOW_Y), view.renderer.ground_at(LOW_X, LOW_Y) + LOW_H)
	var out_deck := Vector2i.ZERO
	var in_deck := {"blue": 0, "ghost": 0, "all": 0}
	var a := Vector2i(low_at.round())
	for y in range(a.y - 90, a.y + 10):
		for x in range(a.x - 40, a.x + 40):
			var want := lone.get_pixel(x, y)
			if want == bare.get_pixel(x, y) or is_grass(want): continue   # 兵の絵の画素だけ
			var c := img.get_pixel(x, y)
			if y < int(top.y) - 1:
				out_deck.y += 1
				if c != want: out_deck.x += 1
			elif y > int(top.y) + 34:   # 横の面より上（上の面のあたり）は数えない
				in_deck.all += 1
				if is_blue(c): in_deck.blue += 1
				if c != want: in_deck.ghost += 1
	print("低い橋の下の兵：板の絵の外（違う / 比べた）", out_deck, "　板の絵の中 ", in_deck, "　lv ", lv[low_u], "　位置 ", low_p)
	check("低い橋の下の兵は lv 2", lv[low_u] == 2 and low_p.distance_to(low_target) < 0.3)
	var lone_blue: int = count_at(lone, low_at, skip).blue
	check("見本の画面（動かない物を消した画面）では、低い橋の下の兵はふつうの色（%d 画素）" % lone_blue, lone_blue > 40)
	check("低い橋の下の兵の、板の絵の外に出た頭はふつうの色（見本とそっくり同じ）", out_deck.y > 20 and out_deck.x == 0)
	check("低い橋の下の兵の、板の絵の中は影絵（服の色のままではない）", in_deck.blue == 0 and in_deck.ghost > in_deck.all / 2)
	# ---- 幅3マスの低い橋 ----
	# 見本：動かない物を消し、深度の絵からも物を消して描き直した画面（兵の絵・足元の地面との前後は同じ）
	var saved_objects: Array = sim.map.objects
	sim.map.objects = []
	view.batcher.clear_statics()
	view._depth_full.get_child(0).queue_redraw()
	view._depth_full.queue_redraw()
	view._depth_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	view._depth_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	for k in 4:
		view.advance(0.0)
		await process_frame
	var clean := root.get_viewport().get_texture().get_image()
	sim.map.objects = saved_objects
	if OS.get_environment("SHOT") != "":
		clean.save_png("/tmp/bridge_under_look_clean.png")
	var inv := xf.affine_inverse()
	var hw: float = view.ts.tile_w / 2.0
	var hh: float = view.ts.tile_h / 2.0
	var px: float = float(view.step)
	var g0: float = view.renderer.ground_at(WX0 + 0.5, WY0 + 0.5)   # 平らな地面の高さ
	# 画面の画素 q に見える幅の広い橋の面の奥行き（地図の x + y）。橋が無ければ -1。箱の上の面・手前の2つの面だけを見る
	var deck_depth := func(q: Vector2) -> float:
		var c: Vector2 = inv * q - view.off
		var u := c.x / hw
		var row := c.y / hh + g0 * px / hh   # 地面の高さの分を戻す（ここからは地面を高さ 0 として扱う）
		var v := row + WIDE_H * px / hh
		var x := (v + u) / 2.0
		var y := (v - u) / 2.0
		if x >= WX0 and x <= WX1 and y >= WY0 and y <= WY1: return v
		x = u + WY1
		var z := (x + WY1 - row) * hh / px
		if x >= WX0 and x <= WX1 and z >= 0.0 and z <= WIDE_H: return u + 2.0 * WY1
		y = WX1 - u
		z = (WX1 + y - row) * hh / px
		if y >= WY0 and y <= WY1 and z >= 0.0 and z <= WIDE_H: return 2.0 * WX1 - u
		return -1.0
	# 画素の分け方：2 = 兵より手前の板（余裕 0.5 より手前）、1 = 兵の横か奥の板、0 = 板の外。境目に近い画素は -1（数えない）
	var kind_at := func(q: Vector2, ud: float) -> int:
		var d: float = deck_depth.call(q)
		if d < 0.0: return 0
		if d > ud + 0.5 + 0.2: return 2
		if d < ud + 0.5 - 0.2: return 1
		return -1
	var unit_boxes: Array[Rect2i] = []   # 兵の絵の四角（少し広げる。絵のふちの半透明の画素も外すため）
	var wide_masks: Array = []
	for k in wide_u.size():
		var wp: Vector2 = sim.pos[wide_u[k]]
		var wat: Vector2 = xf * view.world(wp.x, wp.y, view.renderer.ground_at(wp.x, wp.y))
		var mk := mask_of(clean, bare, wat)
		wide_masks.append([wat, mk])
		var box := Rect2i(Vector2i(wat.round()), Vector2i.ZERO)
		for d in mk: box = box.expand(Vector2i(wat.round()) + d)
		unit_boxes.append(box.grow(4))
	for k in wide_u.size():
		var wp: Vector2 = sim.pos[wide_u[k]]
		var ud := wp.x + wp.y
		var wat: Vector2 = wide_masks[k][0]
		var n := {"front": 0, "front_ng": 0, "beside": 0, "beside_ng": 0, "out": 0, "out_ng": 0}
		for d: Vector2i in wide_masks[k][1]:
			var q := Vector2i(wat.round()) + d
			var center := Vector2(q) + Vector2(0.5, 0.5)
			var kind: int = kind_at.call(center, ud)
			if kind < 0: continue
			var edge := false
			for o in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
				if kind_at.call(center + o, ud) != kind: edge = true
			if edge: continue
			var c := img.get_pixel(q.x, q.y)
			var want := clean.get_pixel(q.x, q.y)
			if kind == 2:
				n.front += 1
				if c == want or is_blue(c): n.front_ng += 1
			elif kind == 1:
				n.beside += 1
				if c != want: n.beside_ng += 1
			else:
				n.out += 1
				if c != want: n.out_ng += 1
		var name: String = WIDE_UNITS[k][2]
		print("幅の広い橋の下の兵（%s）：位置 %s　lv %d　%s" % [name, wp, lv[wide_u[k]], n])
		check("幅の広い橋の下の兵（%s）は lv 2" % name, lv[wide_u[k]] == 2 and wp.y > WY0 and wp.y < WY1)
		check("幅の広い橋の下の兵（%s）：手前の板の所は影絵（%d 画素中 違う %d）" % [name, n.front, n.front_ng], n.front_ng == 0)
		check("幅の広い橋の下の兵（%s）：横や奥の板の所はふつうの色（%d 画素中 違う %d）" % [name, n.beside, n.beside_ng], n.beside_ng == 0)
		check("幅の広い橋の下の兵（%s）：板の外（足元の地面も）はふつうの色（%d 画素中 違う %d）" % [name, n.out, n.out_ng], n.out_ng == 0)
		if k == 0 or k == 1 or k == 2:
			check("幅の広い橋の下の兵（%s）：手前の板が掛かる所がある" % name, n.front > 60)
		if k == 1 or k == 2:
			check("幅の広い橋の下の兵（%s）：板の上に出た頭は、横や奥の板の上でふつうの色" % name, n.beside > 30)
		if k == 3:
			check("幅の広い橋の下の兵（%s）：ほとんどがふつうの色（手前の面まで 0.25 マスより近い）" % name, n.beside + n.out > 200 and n.front < 20)
	# 兵の前へ回した板どうしの前後：兵のまわりの板の画素（兵の絵の外）が、2マス西の板の同じ所とそっくり同じ
	var shift := Vector2i((xf.basis_xform(Vector2(-2.0 * hw, -2.0 * hh))).round())
	var order := Vector2i.ZERO
	for k in 3:
		var wa := Vector2i((wide_masks[k][0] as Vector2).round())
		for y in range(wa.y - 90, wa.y + 30):
			for x in range(wa.x - 60, wa.x + 60):
				var q := Vector2i(x, y)
				var r := q + shift
				var near_unit := false
				for box in unit_boxes:
					if box.has_point(q) or box.has_point(r): near_unit = true
				if near_unit: continue
				var c := img.get_pixel(q.x, q.y)
				var cr := img.get_pixel(r.x, r.y)
				if not is_wide_deck(c) or not is_wide_deck(cr): continue
				order.y += 1
				if c != cr: order.x += 1
	print("幅の広い橋：兵のまわりの板と2マス西の板の違う画素（違う / 比べた）", order)
	check("兵の前へ回した板どうしの前後が崩れない（兵のまわりの板が、2マス西の板と同じ見え方）", order.y > 2000 and order.x == 0)
	# ---- 反り橋 ----
	# 画面の画素 q に見える反り橋の面の奥行き（地図の x + y）。橋が無ければ -1。手前のマスの箱から順に、上の面・手前の2つの面を見る
	var arch_depth := func(q: Vector2) -> float:
		var c: Vector2 = inv * q - view.off
		var u := c.x / hw
		var row := c.y / hh + g0 * px / hh
		for s in range(ARCH_H.size() + ARCH_DEEP - 2, -1, -1):
			for i in ARCH_H.size():
				var j := s - i
				if j < 0 or j >= ARCH_DEEP: continue
				var x0 := float(AX0 + i)
				var y0 := float(AY0 + j)
				var h: float = ARCH_H[i]
				var v := row + h * px / hh
				var x := (v + u) / 2.0
				var y := (v - u) / 2.0
				if x >= x0 and x <= x0 + 1.0 and y >= y0 and y <= y0 + 1.0: return v
				x = u + y0 + 1.0
				var z := (x + y0 + 1.0 - row) * hh / px
				if x >= x0 and x <= x0 + 1.0 and z >= 0.0 and z <= h: return u + 2.0 * (y0 + 1.0)
				y = x0 + 1.0 - u
				z = (x0 + 1.0 + y - row) * hh / px
				if y >= y0 and y <= y0 + 1.0 and z >= 0.0 and z <= h: return 2.0 * (x0 + 1.0) - u
		return -1.0
	var arch_kind := func(q: Vector2, ud: float) -> int:
		var d: float = arch_depth.call(q)
		if d < 0.0: return 0
		if d > ud + 0.5 + 0.2: return 2
		if d < ud + 0.5 - 0.2: return 1
		return -1
	for k in arch_u.size():
		var wp: Vector2 = sim.pos[arch_u[k]]
		var ud := wp.x + wp.y
		var wat: Vector2 = xf * view.world(wp.x, wp.y, view.renderer.ground_at(wp.x, wp.y))
		var n := {"front": 0, "front_ng": 0, "beside": 0, "beside_ng": 0, "out": 0, "out_ng": 0}
		for d: Vector2i in mask_of(clean, bare, wat):
			var q := Vector2i(wat.round()) + d
			var center := Vector2(q) + Vector2(0.5, 0.5)
			var kind: int = arch_kind.call(center, ud)
			if kind < 0: continue
			var edge := false
			for o in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
				if arch_kind.call(center + o, ud) != kind: edge = true
			if edge: continue
			var c := img.get_pixel(q.x, q.y)
			var want := clean.get_pixel(q.x, q.y)
			if kind == 2:
				n.front += 1
				if c == want or is_blue(c): n.front_ng += 1
			elif kind == 1:
				n.beside += 1
				if c != want: n.beside_ng += 1
			else:
				n.out += 1
				if c != want: n.out_ng += 1
		var name: String = ARCH_UNITS[k][2]
		print("反り橋の下の兵（%s）：位置 %s　lv %d　%s" % [name, wp, lv[arch_u[k]], n])
		check("反り橋の下の兵（%s）は lv 2" % name, lv[arch_u[k]] == 2 and wp.y > AY0 and wp.y < AY0 + ARCH_DEEP)
		# 東の端は板が低い（高さ 4）ので、手前の板が掛かる所は少ない
		check("反り橋の下の兵（%s）：手前の板の所は影絵（%d 画素中 違う %d）" % [name, n.front, n.front_ng], n.front > (20 if k == 2 else 60) and n.front_ng == 0)
		check("反り橋の下の兵（%s）：横や奥の板の所はふつうの色（%d 画素中 違う %d）" % [name, n.beside, n.beside_ng], n.beside > 30 and n.beside_ng == 0)
		check("反り橋の下の兵（%s）：板の外（足元の地面も）はふつうの色（%d 画素中 違う %d）" % [name, n.out, n.out_ng], n.out_ng == 0)
	# 反り橋の絵が、自分が深度の絵に書いた板の奥行きに隠れず、手前の下の方まで描かれる（大きな物は余裕 4 を超える）。
	# 兵の掛からない手前の面の3か所：[x, y, 高さ, 面の色]
	var faces_ok := 0
	for e in [[AX0 + 1.5, AY0 + ARCH_DEEP, 2.0, Color("#7a5530")], [AX0 + 2.5, AY0 + ARCH_DEEP, 3.0, Color("#7a5530")],
			[AX0 + ARCH_H.size(), AY0 + ARCH_DEEP - 0.5, 1.5, Color("#6a4828")]]:
		var q := Vector2i((xf * view.world(e[0], e[1], g0 + e[2])).round())
		var c := img.get_pixel(q.x, q.y)
		var want: Color = e[3]
		if absf(c.r - want.r) < 0.01 and absf(c.g - want.g) < 0.01 and absf(c.b - want.b) < 0.01: faces_ok += 1
	check("反り橋の手前の下の方も描かれる（手前の面 %d / 3 か所）" % faces_ok, faces_ok == 3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_test_wide_deck.png"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_test_arch_deck.png"))
	print("橋の下の兵の見え方：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
