# #1892 原作式の技の吹き飛ばし（knock・knock_speed・knock_power と兵種の no_knock）と、当たる相手（attack_us）。
#   当たって倒れなかった相手を knock px 動かす（負は引き寄せる）。動く間は行動しない。no_knock が勝てば動かない。
#   attack_us：1＝敵でなく味方、2＝反対の側にも、4＝自分にも。7 は自分だけ。途中保存で残る。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1892_classic_knock.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	_values()
	_push()
	_sides()
	_checkpoint()
	print("check_issue_1892_classic_knock: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func shot(extra := {}) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 1}, "check": 600, "speed": 8, "w": 8, "h": 8, "range": 600}
	part.merge(extra, true)
	return {"name": "s", "kind": "classic", "entry": "p", "parts": {"p": part}}


func _part(skill: Dictionary) -> Dictionary:
	var r := Classic.resolve(skill, "x", {"x": skill})
	return Classic.native_part(r.parts[0], {}) if r.has("parts") else {}


func _values() -> void:
	var p: Dictionary = _part(shot({"knock": -40, "knock_speed": 500, "knock_power": 99, "attack_us": 5}))
	_check(p.get("knock") == -40 and p.get("knock_power") == 99 and p.get("attack_us") == 5, "欄をそのまま渡す（%s）" % p)
	_check(is_equal_approx(float(p.get("knock_speed", 0)), 5.0), "knock_speed は × 0.01 で 1コマの px（%s）" % p.get("knock_speed"))
	_check(not _part(shot({"knock_speed": 0})).has("knock_speed"), "knock_speed 0 は既定に任せる")
	_check(is_equal_approx(float(_part(shot({"knock_speed": -2})).get("knock_speed", 0)), -0.02), "負の knock_speed は消さずに渡す（#2315）")
	_check(UnitStats.no_knock("on") == 1000000 and UnitStats.no_knock(50) == 50 and UnitStats.no_knock(null) == 0,
		"no_knock：on は 1000000、数はそのまま、無ければ 0")


# 並び：0＝撃ち手、1＝味方、2＝的。
func _make(skill: Dictionary, foe_extra := {}) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["kn_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 100000, "atk": 30, "speed": 50.0, "move": 0.0}, true)
	units["kn_ally"] = data.units.soldier.merged({"name": "味方", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["kn_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	units["kn_foe"].merge(foe_extra, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "kn_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "kn_s", {"kn_s": skill})},
		{"team": 0, "leader": "kn_ally", "x": 6, "y": 15, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "kn_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["kn_a", "kn_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"combat": "vt"}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	rules["combat"] = "vt"
	rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0}
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	for team in 2:
		sim.set_auto(team, false)
	return sim


func _run(sim: Sim, ticks: int) -> void:
	for i in ticks:
		sim.step()


func _push() -> void:
	var still := _make(shot())
	var start: Vector2 = still.pos[2]
	_run(still, 90)
	_check(still.pos[2].distance_to(start) < 0.01, "knock の無い技では的は動かない")
	var away := _make(shot({"knock": 64, "knock_power": 99, "knock_speed": 400}))
	_run(away, 90)
	_check(away.pos[2].x > start.x + 1.0, "knock 64 で的が撃ち手から遠ざかる（%.2f → %.2f）" % [start.x, away.pos[2].x])
	var pull := _make(shot({"knock": -64, "knock_power": 99, "knock_speed": 400}))
	_run(pull, 90)
	_check(pull.pos[2].x < start.x - 1.0, "負の knock で引き寄せる（%.2f → %.2f）" % [start.x, pull.pos[2].x])
	# #2315 負の knock_speed は既定（4px/コマ）ではなく、1コマに1区間（体の半径、4px 以上）進む。
	var normal := _make(shot({"knock": 2000, "knock_power": 99}))
	_run(normal, 40)
	var fast := _make(shot({"knock": 2000, "knock_power": 99, "knock_speed": -2}))
	_run(fast, 40)
	_check(fast.pos[2].x > normal.pos[2].x + 0.5, "負の knock_speed は既定より速く飛ぶ（既定 %.2f・負 %.2f）" % [normal.pos[2].x, fast.pos[2].x])
	# 地図の端の手前でも、負の速さは区間ごとに進める所まで進む（一度にまとめて調べて止まらない）。
	var edge_normal := _make(shot({"knock": 100000, "knock_power": 99}))
	_run(edge_normal, 200)
	var edge_fast := _make(shot({"knock": 100000, "knock_power": 99, "knock_speed": -2}))
	_run(edge_fast, 200)
	_check(absf(edge_fast.pos[2].x - edge_normal.pos[2].x) < 0.6, "端の手前では負の速さも既定と同じくらいまで進む（既定 %.2f・負 %.2f）" % [edge_normal.pos[2].x, edge_fast.pos[2].x])
	var guard := _make(shot({"knock": 64, "knock_power": 99}), {"no_knock": "on"})
	_run(guard, 90)
	_check(guard.pos[2].distance_to(start) < 0.01, "no_knock on の的は動かない")
	# とても遅い吹き飛ばし（1秒に 1px）の間は行動しない：撃ち手自身に当てると、2発目を撃てない。
	var slow := _make(shot({"knock": 30, "knock_power": 99, "knock_speed": 1, "attack_us": 7, "speed": 0, "w": 64, "h": 64,
		"time": 2, "check": 9999}))
	var hp0: float = slow.hp[0]
	_run(slow, 60)
	var hp1: float = slow.hp[0]
	_run(slow, 120)
	_check(hp1 < hp0 and is_equal_approx(slow.hp[0], hp1), "吹き飛ばされている間は技を使わない（%.1f → %.1f → %.1f）" % [hp0, hp1, slow.hp[0]])


# 大きな四角の弾を撃ち手の所に出して、誰に当たるかを体力で見る。
func _sides() -> void:
	var cases := {0: [false, false, true], 1: [false, true, false], 2: [false, true, true], 4: [true, false, true],
		5: [true, true, false], 7: [true, false, false]}
	for us: int in cases:
		var sim := _make(shot({"attack_us": us, "speed": 0, "w": 2000, "h": 2000, "time": 3, "bom": true, "check": 9999}))
		var before: PackedFloat32Array = sim.hp.duplicate()
		_run(sim, 45)
		var got := []
		for i in 3:
			got.append(sim.hp[i] < before[i])
		_check(got == cases[us], "attack_us %d の当たる相手（撃ち手・味方・的）%s" % [us, got])


func _checkpoint() -> void:
	var skill := shot({"knock": 96, "knock_power": 99, "knock_speed": 100})
	var a := _make(skill)
	a.prepare_checkpoint()
	_run(a, 40)
	var saved := a.capture_checkpoint()
	var b := _make(skill)
	b.prepare_checkpoint()
	_check(not saved.is_empty() and b.restore_checkpoint(saved), "途中保存から読み戻せる（%s）" % b.checkpoint_problem)
	_check(a.pos[2].is_equal_approx(b.pos[2]), "読み戻した直後の的の位置が同じ")
	_run(a, 60)
	_run(b, 60)
	_check(a.pos[2].is_equal_approx(b.pos[2]), "読み戻した後も同じに吹き飛ぶ（%s / %s）" % [a.pos[2], b.pos[2]])
