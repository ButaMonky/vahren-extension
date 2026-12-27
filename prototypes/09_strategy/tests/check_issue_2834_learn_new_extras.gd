# #2834（系統A のレビューの残り②）：兵種の技（classic_skills）が無く、人材の新方式のほかの技（#1112）を持つ隊長が
#   レベルで原作式の技を覚えても、新方式のほかの技が消えないことを画面なしで確かめる。
#   原作式の技と新方式の技は1つの型に混ぜられない（C++ の set_unit_type_skill_alternates が断る）ので、
#   1つ目の技が新方式の隊長（leader_skill が新方式）と同じく、覚える技（learn）は足さずに知らせる。
#   決め事：コーディネーター判断 2026-12-27「覚えた後も新方式のほかの技を残す」（後で変えられる）。
#   戦場の作りは tests/check_issue_2672_learn_skills.gd を使う。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_2834_learn_new_extras.gd
extends "res://tests/check_issue_2672_learn_skills.gd"

const WARN := "覚える技（learn）は足せません"


func _initialize() -> void:
	data = Loader.load_all()
	for combat: String in ["vt", "ex"]:
		_check_keep(combat)
	print("覚えても新方式のほかの技を残す（#2834）　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 作品の見本の新方式の攻撃の技。
func _new_style() -> Dictionary:
	var skills: Dictionary = Loader.load_json("res://data/strategy/b04_skill_sample/scenario.json").battle_skills
	return {"id": "b04_volley", "skill": skills.b04_volley}


func _check_keep(combat: String) -> void:
	var hero := {"classic_skills": [], "learn": [{"level": 2, "skill": "new"}]}
	var extra := {"leader_extra_skills": [_new_style()]}
	var high := _make(combat, hero, extra.merged({"leader_level": 2}))
	_check(_held(high, 0).is_empty(), "%s 開始時に閾値以上でも原作式の技に替えない（新方式のほかの技を残す） %s" % [combat, _held(high, 0)])
	_check(high.target_warnings.any(func(text: String) -> bool: return WARN in text), "%s 覚えない理由を知らせる %s" % [combat, high.target_warnings])
	var low := _make(combat, hero, extra.merged({"leader_level": 1}), _level_stage())
	var kind: int = low.utype[0]
	var list: Array = []
	low.growth._gain(0, 100.0, "script", false, list)
	low._apply_level_ups(list)
	_check(low.utype[0] == kind and _held(low, 0).is_empty(), "%s レベルアップでも型を替えない %s" % [combat, _held(low, 0)])
	# 対照：新方式のほかの技が無ければ、今までどおり覚える。
	var plain := _make(combat, hero, {"leader_level": 2})
	_check(_held(plain, 0) == ["new"], "%s 対照：ほかの技が無ければ覚える %s" % [combat, _held(plain, 0)])
