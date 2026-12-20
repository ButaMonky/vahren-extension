# #2178 A1: 予約を差し込まず、戦闘の時計とAIの方針で有声→文字のみ→有声を作る。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const FX := preload("res://scripts/effect_data.gd")

func _initialize() -> void:
	call_deferred("_run")

func run_case(data: Dictionary, enabled: Variant, seed: int) -> Dictionary:
	var defs: Dictionary = data.units.duplicate(true)
	var base: Dictionary = defs.soldier.merged({"speed": 0.0, "move": 0, "atk": 0, "hp": 50000, "strength": 100}, true)
	defs["voice_fixture"] = base.merged({
		"talk_chance": 100,
		"talk": {"advance": [["通常の声@first", "前進の声@second", "別の声@third", "最後の声@fourth"]],
			"even": [["文字のみ"]]},
	}, true)
	defs["away_fixture"] = base
	var rules: Dictionary = data.rules.duplicate(true)
	rules.vt = {"enabled": true, "frames_per_sec": 25}
	var map := Map.new()
	map.setup(Map.blank_dict(180, 20), data.terrains, rules, data.objects)
	var stage := {"_owners": ["a", "b"], "_attack_team": 0, "time_limit_sec": 24.0, "keep_form": true,
		"talk_mood": {"opening": false, "original_silent_no_gap": enabled, "period_frames": 80, "early_checks": 2,
			"gap_min": 3, "gap_max": 4},
		"squads": [{"team": 0, "leader": "voice_fixture", "x": 8, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
			{"team": 1, "leader": "away_fixture", "x": 170, "y": 8, "facing": [-1, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, defs, rules, seed, [], FX.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, true)
	sim.set_auto(1, false)
	var rows: Array = []
	for _i in mini(sim.time_limit_ticks() - 1, int(sim.rate()) * 24 - 1):
		sim.view_events.clear()
		sim.step()
		for event: Dictionary in sim.view_events:
			if event.type == "line":
				rows.append([sim.native_tick, event.text, event.voice, event.frames])
	return {"events": rows, "sum": sim.checksum()}

func _run() -> void:
	var data := Loader.load_all()
	var verified := 0
	for seed: int in [5, 9, 14]:
		var before := run_case(data, false, seed)
		var mark := run_case(data, true, seed)
		var author := run_case(data, "true", seed)
		var a: Array = before.events
		var b: Array = mark.events
		var ok: bool = before == author and before.sum == mark.sum and a.size() == 2 and b.size() == 3
		if ok:
			ok = b.slice(0, 2) == a and b[0][2] != "" and b[1][2] == "" and b[2][2] != ""
		print("A1 natural fixture ", seed, " legacy=", a, " original=", b, " match=", ok)
		verified += int(ok)
	print("A1 natural asset-free ", verified, "/3")
	quit(int(verified != 3))
