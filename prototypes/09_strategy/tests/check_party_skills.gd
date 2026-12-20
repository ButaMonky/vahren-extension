# 開戦時の追加技だけを架空の編成で確認する。作品のデータは不要。
extends SceneTree
const Edits := preload("res://scripts/test_unit_edits.gd")
var failed := 0
var checked := 0


func check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		print("失敗 ", label)


func _initialize() -> void:
	var edits := Edits.new()
	edits.forms = {"lower":{"change":[10,"upper"]},"upper":{"root":"lower"}}
	var g := {"kind":"classic","entry":"p","name":"試験","parts":{"p":{"func":"missile","range":100}}}
	edits.graphs = {"bonus":g,"present":g,"absent":g}
	edits.party = {"graphs": edits.graphs, "cards":{"bonus":["追加",[],{"id":"bonus"}]}, "rules":[
		{"target":"a","allies":["upper","b"],"front":true,"grants":["bonus","bonus"]},
		{"target":"a","any_present":["z","c"],"grants":["present"]},
		{"target":"a","none_present":["z","c"],"grants":["absent"]}]}
	var defs := {"a":{"classic_skills":["old"],"profile":{"skills":["元"],"skill_icons":[[]],"skill_details":[{}]}},
		"lower":{},"upper":{},"b":{},"c":{}}
	var stage := {"squads":[],"unit_defs":defs,"_battle_transform_skills":{"old":g}}
	var trainee := {"type":"lower","count":1,"test_edit":{"level":10}}
	var lead := {"leader":"a","troops":[trainee]}
	var teams := [[lead,{"leader":"b","troops":[]}],[{"leader":"c","troops":[{"type":"a","count":1}]}]]
	var before := teams.duplicate(true)
	var active := edits.party_grants(defs,teams)
	var preview := edits.preview(defs,lead,active[0])
	check(preview.classic_skills == ["bonus","old","present"],"転職済みの部下と別の部隊の隊長が揃う")
	check(preview.profile.skills == ["追加","元"],"追加技の表示を重複させない")
	var battle := edits.battle_stage(stage,teams)
	check(battle.squads[0].leader_skill_id == "bonus","実際の隊長の先頭に追加")
	check(battle.unit_defs[battle.squads[0].leader].classic_skills == preview.classic_skills,"表示と配備の一致")
	check(battle.unit_defs[battle.squads[2].troops[0].type].classic_skills == ["old","present"],"敵側の同じ兵種へ漏れない")
	check(teams == before and defs.a.classic_skills == ["old"] and defs.a.profile.skills == ["元"],"元データを維持")
	teams[1] = []
	trainee.test_edit.level = 9
	check(edits.preview(defs,lead,edits.party_grants(defs,teams)[0]).classic_skills == ["old","absent"],"条件が外れた再編成")
	edits.load_for("unused_party_test.json")
	check(edits.party.is_empty(),"別の戦場への持ち越しなし")
	print("check_party_skills ",checked,"件 失敗 ",failed)
	quit(1 if failed else 0)
