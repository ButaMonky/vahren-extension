# 成長表の読み替え、技の習得・解除と試験値の独立を自作のデータで確かめる。
extends SceneTree
const Edits := preload("res://scripts/test_unit_edits.gd")
const Builder := preload("res://scripts/test_battle_squads.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("失敗 ", label)

func _initialize() -> void:
	var edits := Edits.new()
	edits.forms = {
		"a": {"change":[15,"b"]},
		"b": {"root":"a","growth":{"hp":[100,5,218],"attack":[10,2,null]},
			"variants":[{"level":1,"classic_skills":[],"classic_status":[]},
				{"level":25,"classic_skills":["new"],"classic_status":[]}]}}
	edits.graphs = {"new":{"kind":"classic","entry":"p","name":"試験","sortkey":1,
		"parts":{"p":{"func":"heal","attr":"attack","range":120,"str":{"type":"fix","pct":10}}}}}
	var defs := {"a":{"name":"初","hp":90},"b":{"name":"上","hp":100,"classic_move_scale":0.015}}
	var stage := {"unit_defs":defs,"squads":[]}
	var slot := {"leader":"a","test_edit":{"level":25,"stats":{"attack":500}},"troops":[
		{"type":"a","count":1,"test_edit":{"level":24,"stats":{"move":160}}}]}
	var teams := [[slot],[{"leader":"a","troops":[]}]]
	var saved := stage.duplicate(true)
	var battle := edits.battle_stage(stage, teams)
	var row: Dictionary = battle.squads[0]
	var leader: Dictionary = battle.unit_defs[row.leader]
	var soldier: Dictionary = battle.unit_defs[row.troops[0].type]
	check(leader.attack == 500 and leader.hp == 218 and leader.profile.level == 25, "上限と手動変更")
	check(row.get("leader_skill_id") == "new" and not row.leader_skill.has("sortkey"), "習得した個人技を戦闘へ")
	check(soldier.classic_skills.is_empty() and soldier.attack == 56 and is_equal_approx(soldier.move, 2.4), "部下の習得前と移動倍率")
	check(stage == saved and slot.leader == "a" and battle.squads[1].leader == "a", "元データと相手の独立")
	var loaded := Builder.clean_teams(teams, defs)
	loaded[0][0].test_edit.level = 14
	check(edits.preview(defs, loaded[0][0]).hp == 90 and slot.test_edit.level == 25, "編成を再読込して降格")
	Builder.add_troop(loaded[0][0], "a", 1)
	check(loaded[0][0].troops.size() == 2, "未編集の追加兵と分ける")
	print("check_test_unit_edits 6件 失敗 ", failures)
	quit(1 if failures else 0)
