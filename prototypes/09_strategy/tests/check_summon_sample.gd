# 召喚の見本（BATTLE-SUMMON-SKILLS §10・§13 S7、#1770）と、作者向けの一覧の召喚の例を確かめる（画面なし）。
#   見本の作品を作者用の読み込みで開け、技3件「霊を呼ぶ」「写し身の召喚」「同一人物の反発」と状態「狙われない」が正しく、
#   人材には付けていない（今の稽古の編成は変わらない）。一覧の召喚の例はすべて組み立てられる。
# 使い方：godot --headless --path . --script res://tests/check_summon_sample.gd
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const CastLua := preload("res://scripts/skill_cast_lua.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"
const NEW_SKILLS := ["b04_spirit_call", "b04_other_self", "b04_paradox_touch"]

var passed := 0
var failed := 0


func _initialize() -> void:
	var doc := Document.new()
	var opened := doc.open(SAMPLE)
	if _check(opened == OK and doc.asset_issues().is_empty(), "見本の作品を作者用の読み込みで開く（%s）" % doc.problem):
		var data: Dictionary = doc.data
		var effects: Dictionary = data.get("effect_defs", {})
		var skills: Dictionary = data.get("battle_skills", {})
		var spirit: Dictionary = skills.get("b04_spirit_call", {})
		var other: Dictionary = skills.get("b04_other_self", {})
		var paradox: Dictionary = skills.get("b04_paradox_touch", {})
		_check(spirit.get("name") == "霊を呼ぶ" and spirit.get("kind") == "summon_wave" and Skill.valid(spirit, effects)
			and JSON.stringify(spirit.summon.get("limits")) == JSON.stringify([{"what": "uses", "by": "caster", "max": 3.0}]),
			"「霊を呼ぶ」は限度数（使い手ごとに3回）を持つ正しい召喚の技")
		_check(other.get("name") == "写し身の召喚" and Skill.valid(other, effects) and Skill.summon_person_ids(other) == ["mio"]
			and other.summon.get("place_person") == "mio" and other.summon.get("grant") == ["b04_paradox_touch"],
			"「写し身の召喚」はミオの写しをミオのそばに呼び、「同一人物の反発」を付ける正しい技")
		_check(paradox.get("name") == "同一人物の反発" and paradox.get("kind") == "passive" and Skill.valid(paradox, effects)
			and Hooks.resolve(paradox.hooks[0].on) == "touch" and paradox.hooks[0].get("same_origin") == true
			and HitLua.new().compile("paradox", paradox.hooks[0].lua, "合図のLua").is_empty(),
			"「同一人物の反発」は合図「触れた」（同じ人物）を持ち、Lua を組み立てられる")
		var unseen: Dictionary = effects.get("b04_unseen", {})
		_check(unseen.get("untargetable") == true and EffectData.private_effect_problem(effects, {}).is_empty(),
			"状態「狙われない」は untargetable を持ち、作品の効果として正しい")
		# 人材を呼ぶ技は兵種を持たない。名指しの人材が作品にいなければ、作品の検査で知らせる（#1770）。
		var broken: Dictionary = data.duplicate(true)
		broken.battle_skills.b04_other_self.summon.persons = ["nobody"]
		var message := Document.validate(broken, true)
		_check(message.contains("人材「nobody」が見つかりません"), "いない人材を呼ぶ技は作品の検査で知らせる（%s）" % message)
		var people: Array = []
		var assigned := false
		for person: Variant in data.get("persons", []):
			if person is Dictionary:
				people.append([person.get("id"), person.get("battle_skill")])
				if person.get("battle_skill") in NEW_SKILLS or NEW_SKILLS.any(func(id): return id in person.get("battle_passives", [])):
					assigned = true
		_check(not assigned and people == [["mio", "b04_heal"], ["suzu", "b04_mark"], ["nagi", "b04_volley"], ["ao", null]],
			"見本の技は人材に付けず、稽古の編成は変わらない（%s）" % [people])
	var bad: Array = []
	var count := 0
	for entry: Array in Reference.EXAMPLES:
		var code := String(entry[3])
		if not (code.contains("summon_") or String(entry[1]).contains("skill_copy")):
			continue
		var problem := ""
		match entry[0]:
			"cast":
				problem = CastLua.new().compile("example", code)
			"hook":
				problem = HitLua.new().compile("example", code, "合図のLua")
			_:
				problem = HitLua.new().compile("example", code)
		count += 1
		if not problem.is_empty():
			bad.append([entry[1], problem])
	var titles: Array = Reference.EXAMPLES.map(func(entry: Array): return String(entry[1]))
	var wanted := ["summon_count{...}　陣営の召喚物が5体未満のときだけ使える", "summon_unit{...}　並べた兵種からランダムに1種を呼ぶ",
		"skill_copy(...)　敵の技を奪って味方に渡す"]
	_check(wanted.all(func(title): return title in titles), "一覧に召喚の組み合わせの例がある")
	_check(count >= 8 and bad.is_empty(), "一覧の召喚の例 %d 件がすべて組み立てられる %s" % [count, bad])
	print("召喚の見本　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  NG: ", label)
	return ok
