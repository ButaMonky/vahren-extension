# 物の戦いの設定と看板：壊れたときの爆発（break_blast）が近くの物を続けて壊す・当たった音と壊れる音の知らせ・看板の文字（画面あり）・物を作るの欄。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Structures := preload("res://scripts/structures.gd")
const Signs := preload("res://scripts/object_signs.gd")
const Check := preload("res://scripts/editor/object_maker_check.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_check(Structures.blast_of({"break_blast": {"radius": 2, "damage": 100}}) == {"radius": 2.0, "damage": 100.0}, "爆発の設定を読む")
	_check(Structures.blast_of({"break_blast": {"radius": 0, "damage": 100}}).is_empty() and Structures.blast_of({}).is_empty(), "広さか力が 0 なら爆発しない")
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs.test_barrel = {"name": "火薬樽", "cells": [[0, 0]], "passable": false, "hp": 60, "hit_sound": "hit_wood", "break_sound": "boom",
		"break_blast": {"radius": 2.5, "damage": 500}}
	defs.test_crate = {"name": "木箱", "cells": [[0, 0]], "passable": false, "hp": 120}
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = [{"id": "test_barrel", "x": 6, "y": 5, "team": 1}, {"id": "test_barrel", "x": 8, "y": 5, "team": 1},
		{"id": "test_crate", "x": 7, "y": 6, "team": 1}, {"id": "test_crate", "x": 13, "y": 5, "team": 1}]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 10, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 5, [], data.effects, data.move_types)
	var first: Dictionary = sim.structures.list[0]
	var events: Array = []
	sim.step()
	sim.view_events.clear()
	sim.native.adjust_unit_hp(first.unit, -10.0)
	sim.step()
	events.append_array(sim.view_events)
	sim.view_events.clear()
	_check(events.any(func(e): return e.type == "object_sound" and e.name == "hit_wood"), "体力が減ると当たった音の知らせ")
	sim.native.adjust_unit_hp(first.unit, -1000.0)
	for i in 40:
		sim.step()
		events.append_array(sim.view_events)
		sim.view_events.clear()
	var states: Array = sim.structures.list.map(func(s): return String(s.state))
	_check(states == ["broken", "broken", "broken", "normal"], "爆発で近くの樽と木箱も壊れ、遠くの木箱は残る %s" % str(states))
	_check(events.filter(func(e): return e.type == "object_blast").size() == 2, "樽が二つとも爆発する（続けて）")
	# 看板
	var sign := Signs.sign_of({"sign": {"text": "宿屋\n二階", "color": "#ffcc00", "size": 14, "offset": [2, -40]}})
	_check(sign.text == "宿屋\n二階" and sign.size == 14 and sign.offset == Vector2(2, -40) and sign.outline, "看板の設定を読む")
	_check(Signs.sign_of({"sign": {"text": "  "}}).is_empty(), "空の看板は描かない")
	var sdef := {"sign": {"text": "宿屋", "offset": [0, -30], "dir_offsets": {"1": [8, -20]}, "vertical": true, "angle": 15}}
	var own := Signs.sign_of(sdef, {"sign_text": "酒場", "dir": 1})
	_check(own.text == "酒場" and own.offset == Vector2(8, -20) and own.vertical and is_equal_approx(own.angle, 15.0), "置いた物の文字と向きのずれ・縦書き・傾き")
	_check(Signs.sign_of(sdef, {"dir": 2}).offset == Vector2(0, -30) and Signs.sign_of(sdef, {"dir": 2}).text == "宿屋", "ずれの無い向きは基本のずれ、文字は素材の文字")
	_check(Signs.sign_of({"sign": {"text": ""}}, {"sign_text": "臨時"}).text == "臨時", "素材の文字が空でも置いた物の文字で描く")
	# 検査
	var list := Check.problems({"name": "樽", "cells": [[0, 0]], "image": "x.png", "break_blast": {"radius": 2, "damage": 9}, "cover": 40, "blocks_shots": true}, "b", {}, {})
	_check(list.any(func(p): return String(p.text).contains("爆発")) and not list.any(func(p): return String(p.text).contains("遮蔽") or String(p.text).contains("射線")), "体力 0 の爆発を知らせ、効くようになった遮蔽・射線は「記録だけ」と言わない")
	# 画面：看板の文字が見える
	var path := "res://data/maps/_test_object_sign.json"
	raw.objects = [{"id": "street_lamp", "x": 7, "y": 6}]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_object_sign.json", "squads": stage.squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var view = main.view
	var ob: Dictionary = view.sim.map.objects[0]
	ob.def = ob.def.duplicate()
	main.camera.position = view.world(7.5, 6.5, view.renderer.ground_at(7.5, 6.5))
	for k in 4:
		view.advance(0.0)
		await process_frame
	var plain := _yellow(root.get_viewport().get_texture().get_image())
	ob.def["sign"] = {"text": "宿屋", "color": "#ffdd00", "size": 24, "offset": [0, -70]}
	if not view.batch_has_all_objects(): view.rebuild_batch()   # 看板の絵が足りなければ作り直す（地図の画面と同じ）
	for k in 3:
		view.advance(0.0)
		await process_frame
	var signed := _yellow(root.get_viewport().get_texture().get_image())
	_check(signed > plain + 15, "看板の文字が画面に出る（黄 %d → %d）" % [plain, signed])
	ob.state = "broken"
	view._add_statics()
	for k in 3: await process_frame
	_check(_yellow(root.get_viewport().get_texture().get_image()) <= plain + 3, "壊れると文字も消える")
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("物の戦いの設定と看板 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _yellow(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.7 and c.b < 0.25: n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
