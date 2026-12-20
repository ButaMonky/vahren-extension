# #2328 原作式の技の入口に書いた負の消費魔力と、最大を超えた現在値の表示を調べる。
# C++ へ直接数を渡さず、自作の部隊から BattleSim が作る主技・追加技の両経路を通す。
# godot --headless --path . --script res://tests/check_classic_negative_mp.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const Info := preload("res://scripts/battle_unit_info.gd")
var main_script: Script
const Profile := preload("res://scripts/unit_profile.gd")

var data: Dictionary
var passed := 0
var failed := 0


# 入口だけに消費を書く。技そのものに mp を足すと、入口の転記漏れを見逃す。
static func _shot(cost: int) -> Dictionary:
	return {"name": "試験弾%d" % cost, "kind": "classic", "entry": "p",
		"parts": {"p": {"func": "missile", "mp": cost, "check": 600, "range": 600,
			"speed": 8, "w": 8, "h": 8, "str": {"type": "fix", "pct": 1}}}}


# 射程内で静止させ、自然回復なしで技による増減を見る。
func _battle(maximum: int, cost: int, with_gain := false, gain_first := false, options := {}) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["mp_caster"] = data.units.soldier.merged({"name": "試験役", "hp": 1000, "speed": 100.0,
		"mp": maximum, "mprec": 0, "profile": {"stats": {"mp": maximum}}}, true)
	units["mp_target"] = data.units.soldier.merged({"name": "的", "hp": 100000, "speed": 0.0, "atk": 0}, true)
	var board := Map.new()
	board.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var first := _shot(cost)
	var extra := []
	var vt := {"frames_per_sec": 30}
	if with_gain:
		# HP 満タンで無制限の技を選べることも確認する。
		first.parts.p["special"] = 999
		var gain := _shot(-100)
		if gain_first:
			gain.parts.p["gun_delay"] = "prepare*1"
			var attack := first
			first = gain
			gain = attack
		extra.append({"skill": gain, "classic": Classic.resolve(gain, "gain", {"gain": gain})})
	var squads := [
		{"team": 0, "leader": "mp_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": first, "leader_classic": Classic.resolve(first, "first", {"first": first}),
			"leader_classic_more": extra},
		{"team": 1, "leader": "mp_target", "x": 16, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["mp_a", "mp_b"], "_attack_team": 0, "squads": squads,
		"combat": "vt", "move_style": "classic", "vt": vt}
	if not options.is_empty():
		vt["army_retreat"] = true
		units.mp_caster["retreat_hp_pct"] = 40
		preload("res://scripts/test_battle_retreat.gd").apply(stage, options)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["combat"] = "vt"
	rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0}
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(board, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	if not options.is_empty():
		var actor: int = sim.squad_leader[sim.stage_squad_ids[0]]
		var kind: Dictionary = sim.types[sim.utype[actor]]
		var flags: Array = options.retreat_destinations
		_check(sim.rules.vt.army_retreat == (flags[0] or flags[1]), "戦力による撤退 " + str(options))
		_check(sim.rules.vt.retreat_destinations == flags, "味方と敵の退却先 " + str(options))
		_check(kind.has("retreat_hp_pct") == (not options.disable_unit_retreat), "HP による逃走 " + str(options))
		_check(vt.army_retreat and units.mp_caster.retreat_hp_pct == 40, "ひな形を保持")
	sim.set_auto(0, true)
	sim.set_auto(1, false)
	return sim


# 失敗時も残りを調べて、計算と表示のどちらが崩れたかを区別する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 0/0 のときだけ現在値の表示を省く。固定の能力表に載る基礎値は別に扱う。
func _display(sim: Sim, actor: int, current: int, maximum: int) -> void:
	var hover := Info.info_text(sim, actor)
	var stats: Dictionary = main_script.profile_live_stats(sim, data.units, actor)
	if current == 0 and maximum == 0:
		_check(not hover.contains("魔力 0 / 0"), "0/0 は簡易表示を省く")
		_check(not stats.has("mp"), "0/0 は詳細の現在値を省く")
		return
	var pair := "%d / %d" % [current, maximum]
	_check(hover.contains("魔力 " + pair), "簡易表示 " + pair)
	_check(stats.get("mp", []) == [float(current), float(maximum)], "詳細の現在値 " + pair)
	var found := false
	for row: Dictionary in Profile.stat_rows(sim.types[sim.utype[actor]], {"stats": stats}):
		if row.label == "MP":
			found = row.now == str(current) and row.base == str(maximum)
	_check(found, "詳細の能力表 " + pair)


# 技を使った刻みだけを拾う。発動間隔の変化には依存させない。
func _trace(sim: Sim, expected: Array, maximum: int, label: String) -> void:
	var actor: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var values: PackedFloat32Array = sim.native.get_vt_mp()
	var history := [roundi(values[actor * 2])]
	_display(sim, actor, expected[0], maximum)
	var unchanged := true
	for tick in 5000:
		sim.step()
		values = sim.native.get_vt_mp()
		var current := roundi(values[actor * 2])
		unchanged = unchanged and values[actor * 2 + 1] == maximum
		if current == history.back():
			continue
		history.append(current)
		if current == 800 or history.size() == expected.size():
			_display(sim, actor, current, maximum)
		if history.size() >= expected.size():
			break
	_check(unchanged, label + " で最大値を変えない")
	_check(history == expected, "%s の推移 %s（期待 %s）" % [label, history, expected])


# 先頭の技が魔力不足の間だけ追加技で貯める。800 に達したら主技で一度に使う。
func _initialize() -> void:
	_run.call_deferred()


# オートロードの Bridge が準備できてから詳細画面を読む。
func _run() -> void:
	main_script = load("res://scripts/main.gd")
	data = Loader.load_all()
	_trace(_battle(0, -100), [0, 100], 0, "主技で加算")
	_trace(_battle(0, 800, true), [0, 100, 200, 300, 400, 500, 600, 700, 800, 0], 0, "追加技で加算して主技で消費")
	# 準備が先頭でも、同じ組の待ち時間中に追加技を選んで消費する。
	_trace(_battle(0, 800, true, true), [0, 100, 200, 300, 400, 500, 600, 700, 800, 0], 0, "先頭で貯め追加技で消費")
	# 退却先は陣営別。個人の逃走停止とは独立して戦場の設定へ渡る。
	for flags in [[false, false], [true, false], [false, true], [true, true]]:
		for unit in [false, true]:
			_battle(0, -100, false, false, {"retreat_destinations": flags, "disable_unit_retreat": unit})
	for times in [99, 100, 999]:
		var shot := Classic.native_part({"func": "missile", "special": times}, {})
		_check(shot.get("special", 0) == times, "飛び道具の回数 %d" % times)
	_check(Classic.native_part({"func": "summon", "special": 999}, {}).get("special") == 999, "召喚の上限は維持")
	_trace(_battle(50, 50), [50, 0], 50, "通常の消費")
	print("check_classic_negative_mp: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
