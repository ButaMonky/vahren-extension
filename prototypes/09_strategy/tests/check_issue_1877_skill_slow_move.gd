# #1877 原作の技中移動力（slow_per・slow_time）：技を使えたら、撃ち手は slow_time 回の行動のあいだ slow_per % の速さで歩く。
#   既定は 75% で 1 回。off は遅くならない、on は止まる。途中保存で残る。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1877_skill_slow_move.gd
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
	_values()
	_walk()
	_checkpoint()
	print("check_issue_1877_skill_slow_move: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func shot(extra := {}) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 1}, "check": 800, "speed": 6, "w": 8, "h": 8, "range": 800,
		"sound": "se_s"}
	part.merge(extra, true)
	return {"name": "s", "kind": "classic", "entry": "p", "parts": {"p": part}}


func _part(skill: Dictionary) -> Dictionary:
	var r := Classic.resolve(skill, "x", {"x": skill})
	return Classic.native_part(r.parts[0], {}) if r.has("parts") else {}


func _values() -> void:
	var off: Dictionary = _part(shot({"slow_per": "off", "slow_time": "off"}))
	_check(off.get("slow_per") == 100 and off.get("slow_time") == -1, "off は 100%%・−1 回（%s %s）" % [off.get("slow_per"), off.get("slow_time")])
	var on: Dictionary = _part(shot({"slow_per": "on"}))
	_check(on.get("slow_per") == -100, "on は止まる（%s）" % on.get("slow_per"))
	var num: Dictionary = _part(shot({"slow_per": 40, "slow_time": 3}))
	_check(num.get("slow_per") == 40 and num.get("slow_time") == 3, "数はそのまま渡す")


func _make(skill: Dictionary) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["sm_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 100000, "atk": 1}, true)
	units["sm_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(60, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "sm_caster", "x": 4, "y": 12, "facing": [1, 0], "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "sm_s", {"sm_s": skill})},
		{"team": 1, "leader": "sm_foe", "x": 30, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["sm_a", "sm_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"move_style": "classic"}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(1, false)
	return sim


# 決めた刻みのあいだに歩いた距離と、使った技の数。
func _run(sim: Sim, ticks: int) -> Array:
	var x0: float = sim.pos[0].x
	var uses := 0
	for i in ticks:
		sim.view_events.clear()
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.get("type") == "sound":
				uses += 1
	return [sim.pos[0].x - x0, uses]


func _walk() -> void:
	var free := _run(_make(shot({"slow_per": "off"})), 240)
	var base := _run(_make(shot()), 240)
	var slow := _run(_make(shot({"slow_per": 30, "slow_time": 5})), 240)
	var stop := _run(_make(shot({"slow_per": "on", "slow_time": 1000})), 240)
	var none := _run(_make(shot({"slow_per": 30, "slow_time": "off"})), 240)
	_check(free[1] >= 2 and free[0] > 1.0, "技を使いながら歩く（%.2f マス、%d 回）" % [free[0], free[1]])
	_check(base[0] < free[0] * 0.98 and base[0] > free[0] * 0.6, "既定（75%%・1回）で少し遅くなる（%.2f → %.2f）" % [free[0], base[0]])
	_check(slow[0] < base[0] * 0.8, "30%%・5回ならもっと遅い（%.2f）" % slow[0])
	_check(stop[0] < free[0] * 0.3, "on（止まる）なら技を使った後は歩かない（%.2f）" % stop[0])
	_check(absf(none[0] - free[0]) < 0.01, "slow_time が off なら遅くならない（%.2f）" % none[0])


func _checkpoint() -> void:
	var skill := shot({"slow_per": 30, "slow_time": 5})
	var a := _make(skill)
	a.prepare_checkpoint()
	_run(a, 50)
	var saved := a.capture_checkpoint()
	var b := _make(skill)
	b.prepare_checkpoint()
	_check(not saved.is_empty() and b.restore_checkpoint(saved), "途中保存から読み戻せる（%s）" % b.checkpoint_problem)
	var ra := _run(a, 150)
	var rb := _run(b, 150)
	_check(is_equal_approx(ra[0], rb[0]) and ra[1] == rb[1], "読み戻した後も同じに歩く（%s / %s）" % [ra, rb])
