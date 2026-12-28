# 橋の下の兵の見え方（#49・画面あり）。
# 中身の詰まった絵の橋（木の箱を並べた橋、under あり）の下にいる兵（lv 2）は、
# 城壁や家の奥の兵と同じ「影絵」（薄い色）で、橋の絵を通して見えること。
# 橋の上の兵（lv 1）と、何もない所の兵は今までどおりの色で描かれること。
# 環境変数 SHOT を付けると画面を /tmp/bridge_under_look_<種類>.png に保存する。
# LOOK_VARIANT=plain を付けると、同じ橋から under を外した地図を描くだけ（前後の画素比べ用。確かめはしない）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")

const BRIDGE_Y := 8
const CROSS_X := 13
const W := 30
const H := 20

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


# 足元のまわりの画素を数える
static func count_at(img: Image, at: Vector2) -> Dictionary:
	var n := {"blue": 0, "ghost": 0, "deck": 0}
	for y in range(int(at.y) - 90, int(at.y) + 10):
		for x in range(int(at.x) - 40, int(at.x) + 40):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height(): continue
			var c := img.get_pixel(x, y)
			if is_blue(c): n.blue += 1
			elif is_ghost(c): n.ghost += 1
			elif is_deck(c): n.deck += 1
	return n


func _initialize() -> void:
	var plain := OS.get_environment("LOOK_VARIANT") == "plain"
	var m := BattleMap.blank_dict(W, H)
	# 木の箱の橋：高さ 20 の板の箱を東西に並べる。中身の詰まった絵なので、下の兵は今まで箱の横の面に隠れていた
	var def := {"name": "試しの箱の橋", "category": "道", "height": 20, "walkable": true, "passable": false,
		"block": {"top": "#b8894e", "side": "#7a5530", "pattern": "planks"}, "cells": [[0, 0]]}
	if not plain: def["under"] = {"clearance": 16}
	var objects: Array = []
	for x in range(4, 24):
		objects.append({"id": "test_box_bridge", "x": x, "y": BRIDGE_Y})
	m["objects"] = objects
	m["_object_trial"] = true
	m["_preview_objects"] = {"test_box_bridge": def}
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
	]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_bridge_under_look.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	main.view.set_collision(false)   # 試しの戦場の番号・高さの印を消す（画素を数える邪魔になる）
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var sim = main.sim
	var view = main.view
	var under_sq: int = sim.stage_squad_ids[0]
	var deck_sq: int = sim.stage_squad_ids[1]
	var open_sq: int = sim.stage_squad_ids[2]
	var under_u: int = sim.squad_leader[under_sq]
	var deck_u: int = sim.squad_leader[deck_sq]
	var open_u: int = sim.squad_leader[open_sq]
	# 橋の下のマスの真ん中まで歩かせる（under が無い地図では、橋の手前で止まる）
	var target := Vector2(CROSS_X + 0.5, BRIDGE_Y + 0.5)
	sim.order_move(under_sq, target)
	for t in 400:
		sim.step()
		if (sim.pos[under_u] as Vector2).distance_to(target) < 0.15: break
	var lv: PackedByteArray = sim.native.get_unit_layers()
	main.camera.position = view.world(CROSS_X, BRIDGE_Y + 2, view.renderer.ground_at(CROSS_X, BRIDGE_Y + 2))
	main.camera.zoom = Vector2(2, 2)
	for k in 12:
		view.advance(0.0)
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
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
	var under_at: Vector2 = xf * view.world(under_p.x, under_p.y, 0.0)
	var c_under := count_at(img, under_at)
	var c_deck := count_at(img, at.call(deck_u))
	var c_open := count_at(img, at.call(open_u))
	if OS.get_environment("SHOT") != "":
		for pair in [["under", under_at], ["deck", at.call(deck_u)], ["open", at.call(open_u)]]:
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
	print("橋の下の兵の見え方：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
