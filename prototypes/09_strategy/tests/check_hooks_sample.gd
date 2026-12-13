# #1608 合図 H5a：見本「盾の心得」と、作者向けの一覧の「合図」の例を確かめる（画面なし）。
#   見本の作品を作者用の読み込みで開け、見本の技が正しく、兵種へ写すと合図が渡り、人材には付けていない。
#   見本「踏みとどまる真の姿」（#1677）も正しい。一覧の「合図」の例はすべて合図の Lua として組み立てられる。新しく足す常に効く技も正しい。
# 使い方：godot --headless --path . --script res://tests/check_hooks_sample.gd
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const SkillEditor := preload("res://scripts/strategy/combat_skill_editor.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"

var passed := 0
var failed := 0


func _initialize() -> void:
	var doc := Document.new()
	var opened := doc.open(SAMPLE)
	if _check(opened == OK and doc.asset_issues().is_empty(), "見本の作品を作者用の読み込みで開く（%s）" % doc.problem):
		var data: Dictionary = doc.data
		var guard: Dictionary = data.battle_skills.get("b04_guard_lesson", {})
		_check(guard.get("name") == "盾の心得" and guard.get("kind") == "passive"
			and Skill.valid(guard, data.get("effect_defs", {})), "見本「盾の心得」は正しい常に効く技")
		_check(Hooks.resolve(guard.hooks[0].on) == "attacked"
			and HitLua.new().compile("guard", guard.hooks[0].lua, "合図のLua").is_empty(), "合図は「攻撃を受けた」で、Lua を組み立てられる")
		var applied := Skill.apply({"name": "盾兵", "hp": 10, "atk": 3, "range": 1.0}, guard)
		_check(applied.get("hooks") == guard.hooks and float(applied.get("range", 0)) == 1.0,
			"兵種へ写すと合図だけが渡り、攻撃の形は変わらない")
		# #1677 H5b：見本「踏みとどまる真の姿」。常にかかる状態「踏みとどまる」と、踏みとどまったときの合図を持つ。
		var effects: Dictionary = data.get("effect_defs", {})
		var true_form: Dictionary = data.battle_skills.get("b04_true_form", {})
		var last: Dictionary = effects.get("b04_last_stand", {})
		_check(last.get("endure") == true and float(last.get("duration_sec", 0)) > 0.0,
			"見本の状態「踏みとどまる」は endure を持つ続く時間のある状態")
		_check(true_form.get("name") == "踏みとどまる真の姿" and true_form.get("kind") == "passive"
			and true_form.get("statuses") == [{"id": "b04_last_stand"}] and Skill.valid(true_form, effects),
			"見本「踏みとどまる真の姿」は常にかかる状態を持つ正しい常に効く技")
		_check(Hooks.resolve(true_form.hooks[0].on) == "endured"
			and HitLua.new().compile("true_form", true_form.hooks[0].lua, "合図のLua").is_empty(),
			"合図は「踏みとどまった」で、Lua を組み立てられる")
		var form_unit := Skill.apply({"name": "隊長", "hp": 10, "atk": 3, "range": 1.0}, true_form)
		_check(form_unit.get("passive_statuses") == true_form.statuses and form_unit.get("hooks") == true_form.hooks,
			"兵種へ写すと常にかかる状態と合図が渡る")
		var assigned := false
		for person: Variant in data.get("persons", []):
			if person is Dictionary and person.get("battle_skill") in ["b04_guard_lesson", "b04_true_form"]:
				assigned = true
		_check(not assigned, "見本の技は人材に付けない（今の稽古の編成は変わらない）")
	var bad: Array = []
	var count := 0
	for entry: Array in Reference.EXAMPLES:
		if entry[0] != "hook":
			continue
		count += 1
		var problem := HitLua.new().compile("example", entry[3], "合図のLua")
		if not problem.is_empty():
			bad.append([entry[1], problem])
	_check(Reference.CONTEXTS.get("hook") == "合図" and count >= 9 and bad.is_empty(),
		"一覧の「合図」の例 %d 件がすべて組み立てられる %s" % [count, bad])
	var fresh: Dictionary = SkillEditor._new_passive_skill("常に効く技 1")
	_check(Skill.valid(fresh), "「常に効く技を追加」で作る技は正しい")
	print("合図の見本　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  NG: ", label)
	return ok
