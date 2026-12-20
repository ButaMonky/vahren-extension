extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var data: Dictionary
var checks := 0
var failures := 0

func _initialize() -> void:
	data = Loader.load_all()
	for direction: int in [-1, 1]:
		var baseline := sample("throw", direction, null)
		var selected := sample("throw", direction, true)
		verify(baseline.fired == 1 and selected.fired == 1 and baseline.peak > 80.0, "throw spawned and rose")
		verify(selected.peak >= 44.0 and selected.peak <= 48.01, "marked throw uses half-distance height")
		verify(baseline.rows == selected.rows, "world geometry, other draw fields, events and HP remain the same")
		for marker: Variant in [false, 1, "on"]:
			verify(baseline == sample("throw", direction, marker), "false and invalid marker keep legacy height")
		for invalid: Variant in [1, "on"]:
			verify(baseline == sample("throw", direction, invalid, true), "native entry also rejects invalid marker")
	for mode: String in ["arc", "drop"]:
		var previous := sample(mode, 1, null)
		verify(previous.fired == 1 and previous.peak > 0.0 and previous == sample(mode, 1, true), "marked %s remains unchanged" % mode)
	print("THROW_RENDER_HEIGHT %d/%d" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func verify(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)

func sample(mode: String, direction: int, marker: Variant, use_raw_marker := false) -> Dictionary:
	var part := {"func": "missile", "movetype": mode, "speed": 24, "height": 400 if mode == "drop" else 30, "throw_max": 160,
		"range": 640, "check": 640, "w": 16, "h": 16, "time": 2, "a": 222, "str": {"type": "attack", "pct": 100}}
	if marker != null:
		part["throw_half_ellipse_visual"] = marker
	var board := Map.new()
	board.setup(Map.blank_dict(36, 28), data.terrains, data.rules, data.objects)
	var team_x := 18 if direction < 0 else 8
	var units: Dictionary = data.units.duplicate(true)
	units["throw_fixture_unit"] = data.units.soldier.merged({"hp": 30000, "speed": 0.0}, true)
	var stage := {"_owners": ["a", "b"], "_attack_team": 0, "squads": [
		{"team": 0, "leader": "throw_fixture_unit", "x": team_x, "y": 12, "facing": [direction, 0],
			"hold": true, "troops": []},
		{"team": 1, "leader": "throw_fixture_unit", "x": team_x + direction * 10, "y": 12,
			"facing": [-direction, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.setup(board, stage, units, data.rules, 17, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var source: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var target: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var fields_native := Classic.native_part(part, {})
	if use_raw_marker:
		fields_native["throw_half_ellipse_visual"] = marker
	var registered: int = sim.native.add_classic_part(fields_native)
	var fired: int = sim.native.fire_classic_part(registered, source, target, -1, false, false)
	var highest := 0.0
	var rows := []
	for i in 70:
		sim.step()
		var looks: PackedFloat32Array = sim.native.get_classic_shot_looks()
		var fields := looks.duplicate()
		for k in range(0, looks.size(), 4):
			highest = maxf(highest, looks[k])
			fields[k] = 0.0
		rows.append([sim.native.get_classic_shots(), fields, sim.native.get_events(), sim.native.get_hp()])
	return {"fired": fired, "peak": highest, "rows": rows}
