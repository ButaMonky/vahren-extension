extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const BattleMap := preload("res://scripts/battle_map.gd")

var ok := 0
var ng := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	var opened := _press(editor, "技を作る…")
	_check(opened, "戦略エディターに技の制作画面への入口がある")
	if not opened:
		_finish()
		return
	var window: Window = editor.get_child(editor.get_child_count() - 1)
	_check(_press(window, "槍突きを追加"), "画面から槍突きを追加する")
	var skills: Dictionary = editor.doc.data.battle_skills
	var id: String = skills.keys()[0]
	var field := window.find_child("SkillName", true, false) as LineEdit
	field.text = "石畳の槍突き"
	field.text_changed.emit(field.text)
	var reach := window.find_child("SkillReach", true, false) as SpinBox
	reach.value = 4.75
	var seek := window.find_child("SkillPreviewTime", true, false) as Slider
	seek.value = float(skills[id].hit_start) + 0.01
	_check(window.find_child("SkillPreview", true, false).active, "発動区間で判定を下見する")
	seek.value = 0.0
	_check(not window.find_child("SkillPreview", true, false).active, "時刻を戻すと溜めに戻る")
	_check(_press(window, "選んだ人材に割り当てる") and editor.doc.data.persons[0].get("battle_skill") == id,
		"選んだ人材に技を付ける")
	var file := "user://skill-roundtrip-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	_check(editor.doc.save(file) == OK and reopened.open(file) == OK
		and reopened.data.battle_skills[id].name == "石畳の槍突き", "シナリオ保存と再読込")
	DirAccess.remove_absolute(file)
	var core = Strategy.make_core(reopened.data)
	for f: Dictionary in core.scenario.factions:
		f.player = f.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	_check(stage.squads[0].get("leader_skill", {}).get("reach") == 4.75
		and not stage.squads[1].has("leader_skill"), "出撃する本人だけに技が渡る")
	var data := Loader.load_all(stage)
	var battle_map := BattleMap.new()
	battle_map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(battle_map, data.stage, data.units, data.rules, 41902, data.gimmicks, data.effects, data.move_types)
	var leader_type: int = sim.utype[sim.squad_leader[0]]
	_check(sim.types[leader_type].range == 4.75 and sim.types[leader_type].fixed_strike.hit_start == skills[id].hit_start,
		"通常の戦闘に射程と判定の時刻が反映される")
	var trial: Dictionary = Loader.load_json("res://data/stage_motion.json")
	trial["_seed"] = 41902
	trial.squads[0]["leader_skill"] = stage.squads[0].leader_skill
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": trial}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	game.paused = true
	sim = game.sim
	var health := sim.hp[1]
	var locked := false
	var hit_at := -1.0
	for i in 240:
		sim.step()
		var strike: PackedFloat32Array = sim.native.get_fixed_strikes()
		if strike.size() >= 4 and int(strike[0]) == 0:
			if strike[3] < float(skills[id].hit_start):
				locked = locked or is_equal_approx(sim.hp[1], health)
			if sim.hp[1] < health:
				hit_at = strike[3]
				break
	_check(locked, "通常の戦闘画面で相手の位置を固定し、溜めではダメージがない")
	_check(hit_at >= float(skills[id].hit_start) and hit_at <= float(skills[id].hit_end) + 0.0001,
		"制作した判定時刻に実戦で攻撃が当たる")
	bridge.battle_request.clear()
	_finish()


func _press(parent: Node, title: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title:
			node.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(result: bool, title: String) -> void:
	if result:
		ok += 1
	else:
		ng += 1
		print("NG: " + title)


func _finish() -> void:
	print("技の制作から出撃まで　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
