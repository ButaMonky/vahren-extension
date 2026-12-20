# テスト戦闘の退却先を陣営別に切り替え、戦力差による撤退開始と戦場からの離脱を調べる。
# 体力満タンの自作部隊を使い、HP低下による個人の逃走や戦死と区別する。
# godot --headless --path . --script res://tests/check_retreat_destinations.gd
extends SceneTree

const Options := preload("res://scripts/test_battle_retreat.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var data: Dictionary
var passed := 0
var failed := 0


# どの陣営・配置で差が出たかを一度の実行で確認できるようにする。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 保存値がない場合は舞台の指定に従い、旧版の全軍撤退禁止だけは両軍に引き継ぐ。
func _check_setup() -> void:
	var stage := {"vt": {"army_retreat": true, "frames_per_sec": 30}}
	_check(Options.destinations({}, {}) == [false, false], "舞台に指定なし")
	_check(Options.destinations(stage, {}) == [true, true], "舞台の既定が有効")
	_check(Options.destinations(stage, {"disable_army_retreat": true}) == [false, false], "旧版の全軍撤退禁止")
	var flags := [false, true]
	var battle := stage.duplicate()
	Options.apply(battle, {"retreat_destinations": flags})
	flags[0] = true
	_check(battle.vt.retreat_destinations == [false, true], "保存配列の変更を戦闘に持ち込まない")
	_check(not stage.vt.has("retreat_destinations") and battle.vt.frames_per_sec == 30, "元の舞台と他の設定を維持")


# 軍の戦力を100対1に固定し、退却先の有無だけで撤退する陣営が変わることを調べる。
# 端以外の配置では移動速度を0にして、開始の合図と離脱の条件を分けて観測する。
func _battle(weak_team: int, flags: Array, edge: bool, nearby: bool, mobile := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	var squads := []
	for team in 2:
		var id := "retreat_test_%d" % team
		var weak := team == weak_team
		units[id] = data.units.soldier.merged({"name": id, "hp": 10000 if weak else 1000000,
			"strength": 1 if weak else 100, "atk": 0, "speed": 120.0 if mobile and weak else 0.0}, true)
		var x := 0.5 if edge else 8.0
		if not weak:
			x = x + 1.5 if nearby else 32.0
		if mobile and weak_team == 1:
			x = 40.0 - x
		squads.append({"team": team, "leader": id, "x": x, "y": 12, "facing": [1 if weak else -1, 0],
			"hold": true, "troops": []})
	var board := Map.new()
	board.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	# 全軍撤退の入口は有効にしたまま、陣営別の許可だけを切り替える。
	var stage := {"_owners": ["first", "second"], "_attack_team": 0, "squads": squads,
		"combat": "vt", "move_style": "classic", "vt": {"frames_per_sec": 30,
			"army_retreat": true, "retreat_destinations": flags, "army_review_frames": 1}}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["combat"] = "vt"
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(board, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# マップ内では撤退開始の合図、端では撤退済みの隊長と帰還兵数を確認する。
func _run(weak_team: int, flags: Array, edge: bool, nearby := false) -> void:
	var sim := _battle(weak_team, flags, edge, nearby)
	var squad: int = sim.stage_squad_ids[weak_team]
	var other: int = sim.stage_squad_ids[1 - weak_team]
	var actor: int = sim.squad_leader[squad]
	var started := false
	for tick in 60:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for i in range(0, ev.size(), 5):
			if int(ev[i]) == Sim.EV_RETREAT and int(ev[i + 1]) == actor and int(ev[i + 4]) == 1:
				started = true
		if not sim.squad_withdrawal(squad).is_empty():
			break
	var label := "劣勢軍%d 退却先%s 端%s 近敵%s" % [weak_team, flags, edge, nearby]
	if not edge:
		_check(started == flags[weak_team], "全軍撤退の開始 " + label)
	var result := sim.squad_withdrawal(squad)
	if flags[weak_team] and edge and not nearby:
		_check(result == PackedInt32Array([1, 0]), "隊長が生存して帰還 " + label)
		_check(sim.alive[actor] == 0, "離脱した隊長は戦場に残らない " + label)
	else:
		_check(result.is_empty() and sim.alive[actor] != 0, "離脱しない " + label)
	_check(sim.squad_withdrawal(other).is_empty(), "優勢軍は撤退しない " + label)


# 陣営ごとの許可を入れ替えても同じ条件で判定する。
func _walk_out(team: int) -> void:
	var sim := _battle(team, [true, true], false, false, true)
	var squad: int = sim.stage_squad_ids[team]
	var actor: int = sim.squad_leader[squad]
	var initial: float = sim.pos[actor].x
	var initial_hp: float = sim.hp[actor]
	for tick in 1500:
		sim.step()
		if sim.winner != -1:
			break
	_check(absf(initial - sim.pos[actor].x) >= 6.9, "出撃側の端まで移動 %d" % team)
	_check(sim.squad_withdrawal(squad) == PackedInt32Array([1, 0]) and sim.hp[actor] == initial_hp,
		"戦死扱いせず生存者として帰還 %d" % team)
	_check(sim.winner == 1 - team, "離脱で相手側の勝利 %d" % team)


func _initialize() -> void:
	data = Loader.load_all()
	_check_setup()
	for team in 2:
		for flags in [[true, false], [false, true], [true, true], [false, false]]:
			_run(team, flags, false)
			_run(team, flags, true)
		_run(team, [true, true], true, true)
		_walk_out(team)
	print("check_retreat_destinations: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
