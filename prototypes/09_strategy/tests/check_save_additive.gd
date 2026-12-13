# 保存の方針（完成まで、2026-12-13 作者決定・#1482）：保存の版を上げず、欄を足すだけで済む形にする。
#   読み込みは「知らない欄は無視し、無い欄は初期値で読む」。この試験はその約束を守っているかを確かめる。
#   1. 戦略の保存：知らない欄（全体・人材・拠点・勢力）を足しても読める。足し算の欄（章の記録など）が無くても読める。
#   2. 戦闘の途中保存（GDScript 側の表）：知らない欄を足しても読み戻せ、同じ次の刻みになる。
# 使い方：godot --headless --path . --script res://tests/check_save_additive.gd
extends SceneTree

const Data := preload("res://scripts/strategy/strategy_data.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_strategy_save()
	_battle_checkpoint()
	print("保存の足し算　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _strategy_save() -> void:
	var core = Data.make_core()
	core.new_game(771)
	if not _check(not core.persons.is_empty() and not core.bases.is_empty() and not core.factions.is_empty(), "既定の作品で新しく始める"):
		return
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var plain = Data.make_core()
	_check(plain.from_dict(saved.duplicate(true)).is_empty(), "今の保存をそのまま読める")
	var extra: Dictionary = saved.duplicate(true)
	extra["future_field"] = {"anything": [1, 2, 3]}
	(extra.persons[0] as Dictionary)["future_field"] = "x"
	(extra.bases[0] as Dictionary)["future_field"] = 5
	(extra.factions[0] as Dictionary)["future_field"] = true
	var loaded = Data.make_core()
	var problem: String = loaded.from_dict(extra)
	_check(problem.is_empty() and loaded.persons.size() == core.persons.size() and loaded.bases.size() == core.bases.size(),
		"知らない欄（全体・人材・拠点・勢力）を足しても読める（%s）" % problem)
	var missing: Dictionary = saved.duplicate(true)
	for key: String in ["chapter_values", "automatic_events_started", "opened_roads", "added_roads", "blocked_roads",
			"faction_relations", "last_battle_facts", "player_person", "person_turn"]:
		missing.erase(key)
	var bare = Data.make_core()
	problem = bare.from_dict(missing)
	_check(problem.is_empty(), "足し算の欄が無い保存も初期値で読める（%s）" % problem)


func _battle_checkpoint() -> void:
	var data := Loader.load_all()
	var first := _fixture(data)
	for i in 20:
		first.step()
	var bytes: PackedByteArray = first.capture_checkpoint()
	if not _check(not bytes.is_empty(), "途中保存を作れる（%s）" % first.checkpoint_problem):
		return
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	state["future_field"] = {"rows": [1, 2]}
	var payload := var_to_bytes(state)
	var changed := payload + Sim._checkpoint_hash(payload)
	var second := _fixture(data)
	var ok: bool = second.restore_checkpoint(changed)
	_check(ok, "知らない欄を足した途中保存も読み戻せる（%s）" % second.checkpoint_problem)
	if ok:
		first.step()
		second.step()
		_check(second.tick == first.tick and second.native.capture_checkpoint() == first.native.capture_checkpoint(),
			"読み戻した後も同じ次の刻みに進む")


func _fixture(data: Dictionary) -> Sim:
	var map_doc := Map.blank_dict(12, 10)
	for y in 10:
		map_doc.height[y] = "40".repeat(12)
	var unit := {"hp": 100, "atk": 5, "move": "foot", "range": 1, "radius": 0.25, "speed": 1.0, "cooldown": 0.5}
	var stage := {"map": "maps/st_field.json", "squads": [
		{"team": 0, "leader": "u", "troops": [], "x": 2.5, "y": 4.5, "facing": [1, 0]},
		{"team": 1, "leader": "u", "troops": [], "x": 8.5, "y": 4.5, "facing": [-1, 0]}]}
	var map := Map.new()
	map.setup(map_doc, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, stage, {"u": unit}, data.rules, 7, [], data.effects, data.move_types)
	sim.prepare_checkpoint()
	return sim


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  NG: ", label)
	return ok
