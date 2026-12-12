# 見本の作品 b04_skill_sample に入れた常に効く技「盾の心得」（#1608 段階 H5）を、画面なしで確かめる。
#   技が valid で、人材には付けていないこと、今の見本の編成・件数（人材4・兵種4・状態5・勢力2・拠点2）が変わらないこと、
#   作者向けの一覧の「合図」の例（盾の心得ほか）が Lua として組み立てられ、見本と同じ本文であること。
# 使い方：godot --headless --path . --script res://tests/check_hooks_sample.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"
const SKILL_ID := "b04_guard_lesson"
# 見本に今ある人材と、付けてある技（変えない）。
const ASSIGNED := {"mio": "b04_heal", "suzu": "b04_mark", "nagi": "b04_volley", "ao": ""}

var passed := 0
var failed := 0


func _initialize() -> void:
	var scenario: Dictionary = Loader.load_json(SAMPLE)
	var effects: Dictionary = EffectData.effects_v2(Loader.load_all().effects)
	effects.merge((scenario.get("effect_defs", {}) as Dictionary).duplicate(true), true)
	var skills: Dictionary = scenario.get("battle_skills", {})
	var skill: Dictionary = skills.get(SKILL_ID, {})
	_check(not skill.is_empty() and skill.name == "盾の心得" and skill.kind == "passive", "見本に常に効く技「盾の心得」がある")
	_check(Skill.valid(skill, effects), "盾の心得は正しい技（valid）")
	var hooks: Array = skill.get("hooks", [])
	_check(hooks.size() == 1 and Hooks.resolve(hooks[0].get("on")) == "attacked"
		and HitLua.new().compile("盾の心得", hooks[0].lua, "合図のLua").is_empty(), "合図は「攻撃を受けた」の1件で、Lua を組み立てられる")
	var kept := true
	for person: Dictionary in scenario.persons:
		kept = kept and String(person.get("battle_skill", "")) == ASSIGNED.get(person.id, "?")
	_check(kept and scenario.persons.size() == ASSIGNED.size(), "人材には付けていない（人材の編成は今のまま）")
	_check(scenario.unit_defs.size() == 4 and scenario.effect_defs.size() == 5 and scenario.factions.size() == 2
		and scenario.bases.size() == 2, "兵種4・状態5・勢力2・拠点2のまま")
	_check(skills.size() == 8, "技は見本1件を足した8件")
	var valid_all := true
	for id: String in skills:
		valid_all = valid_all and Skill.valid(skills[id], effects)
	_check(valid_all, "見本のどの技も valid")
	_check(Reference.CONTEXTS.get("hook") == "合図", "一覧の場所に「合図」がある")
	var bad := []
	var found := {}
	var same := false
	for entry: Array in Reference.EXAMPLES:
		if entry[0] != "hook":
			continue
		found[String(entry[1])] = true
		if not HitLua.new().compile(entry[1], entry[3], "合図のLua").is_empty():
			bad.append(entry[1])
		if String(entry[1]).begins_with("盾の心得") and entry[3] == hooks[0].lua:
			same = true
	_check(bad.is_empty(), "合図の例はどれも組み立てられる %s" % [bad])
	_check(same, "「盾の心得」の例は見本と同じ本文")
	var missing := []
	for head: String in ["watch", "unwatch", "hook_unit", "hook_amount", "hook_name", "hit_attacker", "battle_event", "origin_of", "合図の一覧", "盾の心得", "憑りついた味方が倒れたら"]:
		var present := false
		for title: String in found:
			present = present or title.begins_with(head)
		if not present:
			missing.append(head)
	_check(missing.is_empty(), "一覧に合図の関数・一覧・2つの例が載る %s" % [missing])
	var listed := ""
	for entry: Array in Reference.EXAMPLES:
		if entry[0] == "hook" and String(entry[1]).begins_with("合図の一覧"):
			listed = String(entry[2])
	var unlisted := []
	for id: String in Hooks.NAMES:
		if not listed.contains(id):
			unlisted.append(id)
	_check(unlisted.is_empty(), "合図の一覧に、今ある合図のID が全部ある %s" % [unlisted])
	print("合図の見本　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok
