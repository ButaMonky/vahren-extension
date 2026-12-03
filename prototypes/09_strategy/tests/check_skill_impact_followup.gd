# 作品で選んだ着弾先の技を、別に保存し通常出撃の準備に渡す。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Loader := preload("res://scripts/data_loader.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var document := Document.new()
	document.data = Loader.load_json("res://data/strategy/city_workshop.json")
	var parent := Skill.homing_shot("燈の追尾弾")
	parent.on_hit_effect = "poison"
	var child := Skill.ground_field("水門の冷光")
	child.on_hit_effect = "chill"
	child.radius = 1.6
	document.data.battle_skills = {"lamp": parent, "cold_circle": child}
	document.data.persons[0].battle_skill = "lamp"
	_check(Document.validate(document.data).is_empty(), "以前の追尾弾も設置技も引き続き有効")
	parent.impact_followup = {"skill": "missing", "delay": 0.4}
	var missing := Document.validate(document.data)
	_check(missing.contains("lamp") and missing.contains("missing"), "見つからない技を名前で案内する")
	parent.impact_followup.skill = "lamp"
	_check(not Document.validate(document.data).is_empty(), "自身の技を参照できない")
	parent.impact_followup.skill = "cold_circle"
	parent.impact_followup.delay = -0.2
	_check(not Document.validate(document.data).is_empty(), "負の遅れを受け付けない")
	parent.impact_followup.delay = 0.4
	child.impact_followup = {"skill": "lamp", "delay": 0.1}
	_check(not Document.validate(document.data).is_empty(), "今回の経路で使わない子からの再発動は拒否する")
	child.erase("impact_followup")

	var path := "user://impact-followup-%d.json" % Time.get_ticks_usec()
	var reopened := Document.new()
	_check(document.save(path) == OK and reopened.open(path) == OK
		and reopened.data.battle_skills.lamp.impact_followup.skill == "cold_circle",
		"作品に参照と遅れを保存する")
	DirAccess.remove_absolute(path)

	var core = Strategy.make_core(reopened.data)
	core.new_game(304)
	var stage := Battle.build_stage(core, {"from": "workshop_west", "to": "workshop_city",
		"attackers": ["pilot", "escort"], "defenders": ["keeper"], "seed": 304}, "attack")
	var captain: Dictionary = stage.squads[0]
	var followup: Dictionary = captain.get("leader_impact_followup", {})
	var field: Dictionary = followup.get("field", {})
	_check(not followup.is_empty() and is_equal_approx(float(followup.get("delay", -1)), 0.4)
		and is_equal_approx(float(field.get("radius", -1)), 1.6) and field.get("on_hit_effect") == "chill",
		"通常出撃に遅れと発動時に使う子の値を渡す")
	_check(captain.leader_skill.on_hit_effect == "poison" and not stage.squads[1].has("leader_impact_followup"),
		"親の毒と次の冷えを別にし、技のない同行者には足さない")
	print("着弾後の技の保存と出撃　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		push_error(label)
		failed += 1
