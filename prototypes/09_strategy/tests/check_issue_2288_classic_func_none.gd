# #2288 原作式の技：func "none"＝働きなし（原作で func を書かない・読めない名前のときの 0、0x59CAE7）。
#   Ex で func を書かないときは今までどおり missile（原作の dat を移すときは変換ツールが "none" を書く）。
#   ・技の一覧の入口が働きなしなら、その技は直接は使わない（原作 0x57C36D・0x545EC5 は func 1〜4 だけ選ぶ）。
#   ・連鎖（next）で出た働きなしの部品は、弾（missile）と同じ道で動いて当たる（原作 0x54DF0D）。
#   自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_2288_classic_func_none.gd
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
	_native_number()
	_direct_use()
	_second_skill()
	_chain_child()
	print("check_issue_2288_classic_func_none: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 音の名前で、どの技・部品を使ったかを見分ける。func が空なら書かない。
static func part(sound: String, func_name: String) -> Dictionary:
	var p := {"str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600, "sound": sound}
	if not func_name.is_empty():
		p["func"] = func_name
	return p


static func skill(sound: String, func_name: String) -> Dictionary:
	return {"name": sound, "kind": "classic", "entry": "p", "parts": {"p": part(sound, func_name)}}


static func more(s: Dictionary, id: String) -> Dictionary:
	return {"skill": s, "classic": Classic.resolve(s, id, {id: s})}


func _make(main: Dictionary, extra: Array) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["fn_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["fn_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "fn_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": main, "leader_classic": Classic.resolve(main, "fn_main", {"fn_main": main}), "leader_classic_more": extra},
		{"team": 1, "leader": "fn_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["fn_a", "fn_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 鳴った音の並びと、遠くから当たった回数。
func _run(sim: Sim, ticks: int) -> Dictionary:
	var sounds := []
	var ranged := 0
	sim.want_events = true
	for i in ticks:
		sim.view_events.clear()
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.get("type") == "sound":
				sounds.append(ev.name)
		for ev: Dictionary in sim.events:
			if ev.get("type") == "hit" and ev.get("from") == 0 and ev.get("ranged", false):
				ranged += 1
	return {"sounds": sounds, "ranged": ranged}


func _native_number() -> void:
	_check(int(Classic.native_part(part("x", "none"), {}).func) == 0, "func none は C++ へ 0（働きなし）で渡す")
	_check(int(Classic.native_part(part("x", ""), {}).func) == 2, "func を書いていなければ今までどおり missile（2）")
	_check(Classic.visual_only({"func": "none"}) == Classic.visual_only({"func": "missile"}), "見た目だけの判定で none は missile と同じ")
	var s := skill("x", "none")
	_check(Classic.shape_problem(s).is_empty(), "func none は保存の形の検査を通る（%s）" % Classic.shape_problem(s))
	var bad := skill("x", "nothing")
	_check(not Classic.shape_problem(bad).is_empty(), "表に無い func の名前は今までどおり検査で止める")
	_check(int(Classic.native_part(part("x", "missile"), {}).func) == 2, "func missile は今までどおり 2")
	_check(int(Classic.native_part(part("x", "sword"), {}).func) == 1, "func sword は今までどおり 1")


func _direct_use() -> void:
	var none := _run(_make(skill("se_none", "none"), []), 600)
	_check(none.sounds.count("se_none") == 0, "入口が none の技は直接使わない（%d 回）" % none.sounds.count("se_none"))
	var missile := _run(_make(skill("se_missile", "missile"), []), 600)
	_check(missile.sounds.count("se_missile") >= 3, "func missile は今までどおり使う（%d 回）" % missile.sounds.count("se_missile"))
	var blank := _run(_make(skill("se_blank", ""), []), 600)
	_check(blank.sounds.count("se_blank") >= 3, "func を書かない技も今までどおり使う（%d 回）" % blank.sounds.count("se_blank"))


func _second_skill() -> void:
	# 1つ目が働きなし、2つ目が弾：使えるのは2つ目だけ。
	var seq: Array = _run(_make(skill("se_first", "none"), [more(skill("se_second", "missile"), "fn_second")]), 600).sounds
	_check(seq.count("se_first") == 0 and seq.count("se_second") >= 3,
		"働きなしの技を飛ばして、次の技を使う（1つ目 %d 回・2つ目 %d 回）" % [seq.count("se_first"), seq.count("se_second")])


func _chain_child() -> void:
	# 入口の弾が当たったとき（next）に、func none の子を出す。子も弾として飛んで当たる。
	var head := part("se_head", "missile")
	head["damage"] = -1   # 入口は当たるがダメージなし（命中として数えない）。数える命中は子だけ
	head["next"] = ["child"]
	var child := part("se_child", "none")
	child["str"] = {"type": "attack", "pct": 30}
	var s := {"name": "chain", "kind": "classic", "entry": "p", "parts": {"p": head, "child": child}}
	var result := _run(_make(s, []), 600)
	var plain := _run(_make(skill("se_alone", "missile"), []), 600)
	_check(result.sounds.count("se_head") >= 1, "入口の弾を使う（%d 回）" % result.sounds.count("se_head"))
	_check(result.sounds.count("se_child") >= 1, "連鎖で出た none の子も出る（%d 回）" % result.sounds.count("se_child"))
	_check(result.ranged >= 1, "none の子も弾として当たる（子の遠くからの命中 %d 回）" % result.ranged)
	_check(plain.ranged >= 1, "比べる弾だけの技も当たる（%d 回）" % plain.ranged)
