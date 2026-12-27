# 物の状態ごとの姿と性質（定義の states）を、地図・戦闘・絵の読み込みで確かめる。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const ObjectStates := preload("res://scripts/object_states.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs.test_tower = {"name": "塔", "cells": [[0, 0], [1, 0]], "height": 12, "passable": false, "hp": 400, "burnable": true,
		"damaged_at": 80, "burning_at": 50,
		"states": {"damaged": {"height": 6}, "burning": {"cells": [[0, 0]]}, "broken": {"cells": [[0, 0], [1, 0], [2, 0]]},
			"burnt": {"height": 3, "walkable": true, "passable": false}},
		"broken": {"passable": true, "height": 1}}
	defs.test_plain = {"name": "壁", "cells": [[0, 0]], "height": 8, "passable": false, "hp": 100}
	# 決まりだけ
	var t: Dictionary = defs.test_tower
	_check(ObjectStates.props(t, "normal") == t, "通常はそのまま")
	_check(int(ObjectStates.props(t, "damaged").height) == 6 and not bool(ObjectStates.props(t, "damaged").passable), "壊れかけは高さだけ変わる")
	var br := ObjectStates.props(t, "broken")
	_check(bool(br.passable) and int(br.height) == 1 and (br.cells as Array).size() == 3, "壊れたは broken と states.broken を重ねる")
	var bt := ObjectStates.props(t, "burnt")
	_check(int(bt.height) == 3 and bool(bt.walkable) and (bt.cells as Array).size() == 3, "燃え尽きたは壊れたの上に states.burnt を重ねる")
	_check(ObjectStates.changes_shape(t, "damaged") and not ObjectStates.changes_shape(defs.test_plain, "damaged"), "形が変わるか")
	_check(ObjectStates.art_state({"state": "broken", "_burnt": true}) == "burnt" and ObjectStates.art_state({}) == "normal", "置いた物の姿の名前")
	# 絵の読み込み
	var folder := OS.get_temp_dir().path_join("object-states-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder.path_join("objects"))
	var img := Image.create_empty(10, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	img.save_png(folder.path_join("objects/ruin.png"))
	var with_art := {"foot": [5, 11], "states": {"broken": {"image": "objects/ruin.png", "foot": [4, 10]}, "damaged": {"image": "objects/none.png"}}}
	ObjectStates.load_images(with_art, folder, func(p: String) -> Image: return Image.load_from_file(p))
	var art := ObjectStates.art(with_art, "broken")
	_check(art.size() == 2 and (art[0] as Image).get_width() == 10 and art[1] == Vector2(4, 10), "状態の絵を読み、足元を使う")
	_check(ObjectStates.art(with_art, "burnt").size() == 2, "燃え尽きたの絵が無ければ壊れたの絵")
	_check(ObjectStates.art(with_art, "damaged").is_empty(), "無い絵は自動の絵に任せる")
	DirAccess.remove_absolute(folder.path_join("objects/ruin.png"))
	DirAccess.remove_absolute(folder.path_join("objects"))
	DirAccess.remove_absolute(folder)
	# 地図と戦闘
	var raw := MapModel.blank_dict(16, 12)
	raw.objects = [{"id": "test_tower", "x": 6, "y": 4}, {"id": "test_plain", "x": 2, "y": 8}]
	var map := MapModel.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var tower: Dictionary = map.objects[0]
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 10, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	var s: Dictionary = {}
	for e in sim.structures.list:
		if is_same(e.ob, tower): s = e
	_check(not s.is_empty(), "塔は耐久物")
	var u: int = s.unit
	var hurt := func(ratio: float) -> void:
		sim.native.adjust_unit_hp(u, sim.max_hp[u] * ratio - sim.hp[u])
		sim.step()
		sim.step()
	hurt.call(0.7)
	_check(String(tower.get("state", "")) == "damaged" and map.obj_props(tower).height == 6, "壊れかけになり高さ 6")
	hurt.call(0.4)
	_check(String(tower.get("state", "")) == "burning" and map.object_cells(tower).size() == 1, "燃えるで占めるマスが 1 つになる")
	_check(map.blocked[map.idx(Vector2i(7, 4))] == 0 and map.blocked[map.idx(Vector2i(6, 4))] == 1, "地図も 1 マスだけふさぐ")
	hurt.call(0.0)
	_check(String(tower.get("state", "")) == "broken" and bool(tower.get("_burnt", false)), "燃えながら壊れると燃え尽きた")
	_check(map.object_cells(tower).size() == 3 and map.obj_walk[map.idx(Vector2i(8, 4))] == 1 and map.obj_add[map.idx(Vector2i(8, 4))] == 3, "燃え尽きた姿：3 マスの高さ 3 の足場")
	for i in 10: sim.step()
	print("物の状態ごとの姿 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
