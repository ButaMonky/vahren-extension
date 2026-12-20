# #2101 原作式の技：pair_next・just_next を最初の部品と一緒に出す。next_order と rush の順番。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_pair_next.gd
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
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_looks"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_battle()
		_marker()
	print("check_classic_pair_next: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 幅で部品を見分ける：本体 8、見た目の始まり（つなぎ）1、順番の1つ目 31・2つ目 32、just_next 9。
static func skill() -> Dictionary:
	return {"name": "試しの鞭", "kind": "classic", "entry": "body",
		"parts": {"body": {"func": "missile", "str": {"type": "attack", "pct": 0}, "check": 256, "range": 320, "speed": 0,
			"time": 4, "w": 8, "h": 8, "damage": -3, "pair_next": ["look"], "just_next": ["extra"]},
			"look": {"func": "missile", "joint_skill": true, "time": 1, "w": 1, "h": 1, "rush": 2, "rush_interval": 10,
				"next_order": true, "next2": ["first", "second"]},
			"first": {"func": "missile", "speed": 0, "time": 6, "damage": -3, "w": 31, "h": 4},
			"second": {"func": "missile", "speed": 0, "time": 6, "damage": -3, "w": 32, "h": 4},
			"extra": {"func": "missile", "speed": 0, "time": 3, "damage": -3, "w": 9, "h": 4}}}


func _make_sim(sk: Dictionary = {}) -> Sim:
	if sk.is_empty():
		sk = skill()
	var units: Dictionary = data.units.duplicate(true)
	units["pn_runner"] = data.units.archer.merged({"name": "原作式の鞭", "hp": 1000, "atk": 60, "speed": 0.0}, true)
	units["pn_foe"] = data.units.soldier.merged({"name": "的", "hp": 5000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "pn_runner", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": sk, "leader_classic": Classic.resolve(sk, "pn_shot", {"pn_shot": sk})},
		{"team": 1, "leader": "pn_foe", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["pn_a", "pn_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 47, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _battle() -> void:
	var sim := _make_sim()
	_check(sim.classic_enabled, "pair_next・just_next つきの技を登録できる")
	var order: Array[int] = []   # 出た順の幅（31・32）
	var seen := {}
	var both_with_body := false
	for i in 120:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var now := {}
		for k in range(0, shots.size(), 8):
			var w := int(round(shots[k + 5]))
			now[w] = true
			if (w == 31 or w == 32) and not seen.has(w):
				order.append(w)
			seen[w] = true
		if now.has(8) and now.has(9) and (now.has(1) or seen.has(31)):
			both_with_body = true
	_check(seen.has(8) and seen.has(1) and seen.has(9), "本体と一緒に pair_next・just_next の部品が出る（出た幅 %s）" % [seen.keys()])
	_check(both_with_body, "pair_next・just_next は本体と同じ頃に出ている")
	_check(order == [31, 32], "next_order と rush 2：1発目は一覧の1つ目、2発目は2つ目（出た順 %s）" % [order])

# 投擲と同時に出す静止した照準は目標、足元の演出は術者に置く。
func _marker() -> void:
	var sk := skill()
	sk.parts.body.merge({"movetype": "throw", "speed": 12, "height": 80, "time": 0}, true)
	sk.parts.look = {"func": "missile", "range": 320, "time": 30, "w": 21, "h": 21}
	var sim := _make_sim(sk)
	var order: Array[int] = []
	var positions := {}
	for tick in 120:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		for k in range(0, shots.size(), 8):
			var width := roundi(shots[k + 5])
			if width in [9, 21] and not positions.has(width):
				positions[width] = shots[k + 1]
				order.append(width)
		if positions.size() == 2:
			break
	_check(order == [9, 21], "通常射撃は just_next の後に pair_next を出す")
	_check(absf(positions.get(21, -1.0) - 10.0) < 0.1, "静止照準は目標地点")
	_check(absf(positions.get(9, -1.0) - 6.0) < 0.1, "同時に出す足元の演出は術者の位置")
	const Looks := preload("res://scripts/classic_shot_looks.gd")
	var black := {"image": "res://sample.png", "bright": true, "color": "0,0,0"}
	var style := Looks.style(black)
	# #2251/#2446：印なしでも bright は「画像に色を足して通常合成」。黒を足すので画像の色そのまま。
	_check(not style.bright and style.texture_add and style.color == Color.BLACK, "黒の加算は画像の色を残して通常合成")
	black.bright = false
	_check(Looks.style(black).color == Color.BLACK, "通常の黒乗算は維持")
