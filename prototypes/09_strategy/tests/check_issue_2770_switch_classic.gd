# #2770 地図を切り替えた後の途中保存を、原作式の技がある戦闘で読み戻す。
#   弾が飛んでいる途中の保存も読み戻せること、読み戻した後も同じ技を撃つことを画面なしで確かめる。
#   数値と技は自作（弾の幅 17 で区別する）。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_2770_switch_classic.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const NEXT_MAP := "maps/st_field.json"
const WIDTH := 17

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	for combat: String in ["vt", "ex"]:
		_check_switch(combat)
	print("check_issue_2770_switch_classic: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _skills() -> Dictionary:
	return {"bolt": {"entry": "bolt", "kind": "classic", "name": "試験弾", "parts": {
		"bolt": {"func": "missile", "check": 800, "range": 800, "str": {"type": "attack", "pct": 50}, "speed": 3, "w": WIDTH, "h": 7}}}}


func _make(combat: String) -> Sim:
	var defs := {
		"hero": data.units.archer.merged({"hp": 1000, "move": "foot", "speed": 0.0 if combat == "ex" else 80.0,
			"classic_skills": ["bolt"]}, true),
		"foe": data.units.soldier.merged({"hp": 1000000, "atk": 0, "attack": 0, "speed": 0.0, "defense": 0, "def": 0}, true)}
	var stage := {"_owners": ["sw_a", "sw_b"], "_attack_team": 0, "_battle_transform_skills": _skills(),
		"squads": [{"team": 0, "leader": "hero", "x": 8, "y": 16, "facing": [1, 0], "hold": true, "troops": []},
			{"team": 1, "leader": "foe", "x": 16, "y": 16, "facing": [-1, 0], "hold": true, "troops": []}],
		"combat": combat, "vt": {"army_retreat": false, "frames_per_sec": 30},
		"map": "maps/st_field.json", "events": [{"when": {"type": "time", "t": 0.3},
			"do": [{"type": "switch_map", "map": NEXT_MAP, "delay": 1.0}]}]}
	var board := Map.new()
	board.setup(Map.blank_dict(32, 32), data.terrains, data.rules, data.objects)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(board, stage, defs, rules, 53, [], data.effects, data.move_types)
	sim.set_auto(0, true)
	sim.set_auto(1, false)
	return sim


func _shots(sim: Sim) -> int:
	return sim.native.get_classic_shots().size() / 8


func _fired(sim: Sim, ticks := 400) -> bool:
	for tick in ticks:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		for i in range(0, shots.size(), 8):
			if int(shots[i + 5]) == WIDTH:
				return true
	return false


func _check_switch(combat: String) -> void:
	var sim := _make(combat)
	var other := _make(combat)
	var empty := _make(combat)
	if not _check(sim.prepare_checkpoint() and other.prepare_checkpoint() and empty.prepare_checkpoint(),
			"%s 保存の準備 %s" % [combat, sim.checkpoint_problem]):
		return
	for tick in 90:
		sim.step()
	if not _check(sim.map_switches == 1, "%s 地図を切り替えた" % combat):
		return
	# 弾が無い時点の保存（読み戻した後に技が外れていないか）。
	var quiet_ticks := 0
	while _shots(sim) > 0 and quiet_ticks < 400:
		sim.step()
		quiet_ticks += 1
	var quiet := sim.capture_checkpoint()
	# 弾が飛んでいる時点の保存。
	var wait := 0
	while _shots(sim) == 0 and wait < 400:
		sim.step()
		wait += 1
	_check(_shots(sim) > 0, "%s 切替後に弾を撃った" % combat)
	var flying := sim.capture_checkpoint()
	_check(not flying.is_empty() and other.restore_checkpoint(flying),
		"%s 弾が飛んでいる保存を読み戻す %s" % [combat, other.checkpoint_problem])
	_check(_shots(other) == _shots(sim), "%s 読み戻した弾の数 %d/%d" % [combat, _shots(other), _shots(sim)])
	_check(not quiet.is_empty() and empty.restore_checkpoint(quiet),
		"%s 弾の無い保存を読み戻す %s" % [combat, empty.checkpoint_problem])
	_check(empty.map_switches == 1 or empty._checkpoint_route.size() == 1, "%s 切替後の地図で再開" % combat)
	_check(_fired(empty), "%s 読み戻した戦闘で同じ技を撃つ" % combat)
	_check(_fired(other), "%s 弾の保存から再開しても撃ち続ける" % combat)
