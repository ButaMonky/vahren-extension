# #1983 原作式の技の当たった時の光：flash のある部品が当たると、当たった相手と部品の番号を表示側へ知らせる。自作の数値だけを使う。
#   flash が無い部品は知らせない。当たらずに消えた弾は光らない（原作 0x551177 → 0x576F10）。
# 使い方：godot --headless --path . --script res://tests/check_issue_1983_flash_hit.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	_check(Classic.native_part({"func": "missile", "flash": 2}, {}).get("flash_hit") == true
		and Classic.native_part({"func": "missile", "flash": "on"}, {}).get("flash_hit") == true, "flash が正か on なら光る印を渡す")
	_check(not Classic.native_part({"func": "missile", "flash": 0}, {}).has("flash_hit")
		and not Classic.native_part({"func": "missile", "flash_image": "x"}, {}).has("flash_hit"), "flash が 0・flash_image だけなら渡さない")
	var lit := _hits(_make(shot(2), [], false), 300)
	_check(not lit.is_empty() and lit.all(func(h: Array) -> bool: return int(h[0]) == 1), "光る部品が当たると、当たった相手（1）を知らせる（%d 回）" % lit.size())
	var dark := _hits(_make(shot(0), [], false), 300)
	_check(dark.is_empty(), "flash が無い部品は知らせない")
	print("check_issue_1983_flash_hit: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func shot(flash: int) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600,
		"sound": "se_flash"}
	if flash > 0:
		part["flash"] = flash
	return {"name": "flash", "kind": "classic", "entry": "p", "parts": {"p": part}}


func _hits(sim: Sim, ticks: int) -> Array:
	var out := []
	for i in ticks:
		sim.step()
		out.append_array(sim.classic_hit_flashes)
		sim.classic_hit_flashes.clear()
	return out


func _make(main: Dictionary, extra: Array, vt := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["gd_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["gd_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "gd_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": main, "leader_classic": Classic.resolve(main, "gd_main", {"gd_main": main}), "leader_classic_more": extra},
		{"team": 1, "leader": "gd_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["gd_a", "gd_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	if vt:
		stage["combat"] = "vt"
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if vt:
		# 新方式は speed が行動の速さ（0 だと行動しない）。動かないのは hold で決める。
		units["gd_caster"]["speed"] = 50.0
		units["gd_caster"]["move"] = 0.0
		rules["combat"] = "vt"
		rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0}
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim
