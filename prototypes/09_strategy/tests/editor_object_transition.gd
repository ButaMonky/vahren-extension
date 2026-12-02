# 物を差し替えても、同じ場所の物として戦闘と地図が扱うことを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var success := 0
var failures := 0


func check(label: String, ok: bool) -> void:
	if ok:
		success += 1
	else:
		failures += 1
		print("NG ", label)


func _initialize() -> void:
	await process_frame
	var data := Loader.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs["test_house"] = {"hp": 100, "passable": false, "transitions": {"damaged": "test_house_cracked"}}
	defs["test_house_cracked"] = {"hp": 60, "passable": false, "transitions": {"broken": "test_house_rubble"}}
	defs["test_house_rubble"] = {"passable": true}
	defs["test_tree"] = {"scenery": true, "hp": 20, "passable": false, "transitions": {"broken": "test_tree_stump"}}
	defs["test_tree_stump"] = {"scenery": true, "passable": true}
	var raw := Map.blank_dict(20, 16)
	raw.objects = [{"id": "test_house", "event_name": "広場の家", "x": 7, "y": 5, "dir": 2, "team": 1},
		{"id": "test_house_rubble", "x": 12, "y": 5},
		{"id": "test_tree", "x": 11, "y": 10}]
	var map := Map.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var sim := Sim.new()
	var stage := {"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 17, "y": 13, "facing": [-1, 0], "troops": []}]}
	sim.setup(map, stage, data.units, data.rules, 12345)
	var original: Dictionary = map.objects[0]
	var placed_rubble: Dictionary = map.objects[1]
	var unit: int = sim.structures.list[0].unit
	sim.hp[unit] = 50.0
	sim.structures.step()
	check("被弾で置いた家が壊れかけの家に変わる", original.id == "test_house_cracked")
	check("同じ設置物と戦闘のユニットを引き継ぐ", is_same(original,map.objects[0]) and sim.structures.list[0].unit == unit)
	check("向き・持ち主・体力を引き継ぐ", original.dir == 2 and original.team == 1 and sim.hp[unit] == 50.0)
	sim.hp[unit] = 0.0
	sim.structures.step()
	check("壊れかけの家から瓦礫へ変わる", original.id == "test_house_rubble" and is_same(original,map.objects[0]))
	check("瓦礫は通れる", map.obj_props(original).get("passable", false) and map.blocked[map.idx(Vector2i(7,5))] == 0)
	check("最初から瓦礫を置ける", placed_rubble.id == "test_house_rubble" and sim.structures.list.size() == 1)
	check("差し替え後も名前で同じ物を指せる", is_same(map.object_by_event_name("広場の家"), original))
	sim.scenery.add_hazard({"shape": "rect", "rect": Rect2i(11,10,1,1), "t0": 0, "t1": 1, "dps": 20.0})
	var changed: Array[Vector2i] = []
	sim.scenery.step(0, 1.0, sim.view_events, changed)
	check("範囲攻撃で景観の木が切り株に変わる", map.objects[2].id == "test_tree_stump")
	check("景観の物も足元の変更を通知する", changed.has(Vector2i(11,10)))
	print("物の差し替え：成功 %d、失敗 %d" % [success, failures])
	quit(int(failures > 0))
