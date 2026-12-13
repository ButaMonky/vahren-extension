# #1585 原作式の技 段階6：yorozu（補足の設定）。自作の数値だけを使う。
#   弾の技：type＝回る向き、radius＝回る半径、thm＝山の高さの上限（同じ意味の欄が無いとき）。能力を上げる技：能力ごとの値（#1584）。
# 使い方：godot --headless --path . --script res://tests/check_classic_yorozu.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Status := preload("res://scripts/classic_status.gd")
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
	_shape()
	data = Loader.load_all()
	_throw_battle()
	_circle_battle()
	print("check_classic_yorozu: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	_check(Classic.yorozu_values("type*2, radius*48,thm*30") == {"type": 2.0, "radius": 48.0, "thm": 30.0}, "文字列を読む")
	_check(Classic.yorozu_values({"radius": 40, "x": "a"}) == {"radius": 40.0} and Classic.yorozu_values("a*b, c, d*1") == {"d": 1.0},
		"辞書も読み、数でない項目は捨てる")
	var out := Classic.native_part({"movetype": "circle", "yorozu": "type*2, radius*48, thm*30"}, {})
	_check(out.circle_spin == 2.0 and out.circle_radius == 48.0 and out.throw_max == 30.0, "type・radius・thm を同じ意味の欄にする")
	_check(Classic.native_part({"circle_radius": 20, "yorozu": "radius*48"}, {}).circle_radius == 20, "欄があればそちらを使う")
	_check(not Classic.native_part({"yorozu": "troop*3"}, {}).has("troop"), "ほかの名前は渡さない（保存だけ）")
	_check(int(Classic.field("yorozu")[3]) <= Classic.WORKING_STAGE, "エディターでは戦闘で効く欄として出す")
	var lua := Classic.lua_text({"entry": "a", "parts": {"a": {"func": "missile", "yorozu": "thm*30"}}}, "y")
	_check(lua.contains("yorozu = \"thm*30\""), "Lua で書くとにも出る")
	_check(is_equal_approx(Status.apply({"atk": 10.0, "magic": 10.0}, [{"attr": "attack", "add2": "magic", "time": 200,
		"yorozu": "magic*300"}]).magic, 30.0), "能力を上げる技では能力ごとの値（#1584 と同じ読み方）")


static func skill_with(part: Dictionary) -> Dictionary:
	var base := {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 288, "speed": 4, "w": 16, "h": 16, "time": 2}
	return {"name": "試しの技", "kind": "classic", "entry": "p", "parts": {"p": base.merged(part, true)}}


func _make_sim(skill: Dictionary) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cy_caster"] = data.units.soldier.merged({"name": "原作式の撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cy_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "cy_caster", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cy", {"cy": skill})},
		{"team": 1, "leader": "cy_foe", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cy_a", "cy_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _highest(skill: Dictionary) -> float:
	var sim := _make_sim(skill)
	var highest := 0.0
	for i in 120:
		sim.step()
		var looks: PackedFloat32Array = sim.native.get_classic_shot_looks()
		if looks.size() >= 4:
			highest = maxf(highest, looks[0])
	return highest


func _throw_battle() -> void:
	var plain := _highest(skill_with({"movetype": "throw", "height": 50}))
	var capped := _highest(skill_with({"movetype": "throw", "height": 50, "yorozu": "thm*30"}))
	_check(plain > 40.0 and capped > 0.0 and capped <= 30.5, "thm で投げる山の高さが上限で止まる（%.1f → %.1f px）" % [plain, capped])


func _shots(skill: Dictionary) -> PackedFloat32Array:
	var sim := _make_sim(skill)
	var out := PackedFloat32Array()
	for i in 120:
		sim.step()
		out.append_array(sim.native.get_classic_shots())
	return out


func _circle_battle() -> void:
	var by_field := _shots(skill_with({"movetype": "circle", "time": 300, "circle_radius": 48, "circle_spin": 2}))
	var by_yorozu := _shots(skill_with({"movetype": "circle", "time": 300, "yorozu": "radius*48, type*2"}))
	var other := _shots(skill_with({"movetype": "circle", "time": 300, "circle_radius": 20, "circle_spin": 2}))
	_check(not by_field.is_empty() and by_field == by_yorozu, "yorozu の radius・type で回る弾は、欄で書いたのと同じ動き")
	_check(by_field != other, "半径が違えば動きも違う（試験が効いている）")
