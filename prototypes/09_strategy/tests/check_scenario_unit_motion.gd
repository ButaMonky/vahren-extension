extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "user://scenario-motion-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var custom := folder.path_join("captain.json")
	var scenario := folder.path_join("scenario.json")
	var rig := Rig.load_file(SAMPLE)
	rig.name = "水路の守り手"
	rig.clips.spear.spear.hit_start = 0.21
	for part: Dictionary in rig.parts:
		for key: String in ["image", "image_far"]:
			if not String(part.get(key, "")).is_empty():
				part[key] = Rig.image_path(SAMPLE, part[key])
	for expression: Dictionary in rig.get("expressions", {}).values():
		for id in expression:
			expression[id] = Rig.image_path(SAMPLE, expression[id])
	_check(Rig.save_file(custom, rig) == OK, "保存した動きの見本を用意")

	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop()
	game._open_strategy_workshop()
	var workshop: Control = game.get_child(game.get_child_count() - 1)
	if not preload("res://tests/strategy_menu_test_input.gd").press_item(workshop, "人材の動き…"):
		_check(false, "戦略地図のメニューから人材の動きを開く")
		_finish(folder)
		return
	var window: AcceptDialog = workshop.get_child(workshop.get_child_count() - 1)
	var content: VBoxContainer = window.get_child(0)
	var pick: OptionButton
	for child in content.get_children():
		if child is OptionButton:
			pick = child
	var choose := _button_in(content, "ボーン・動きのファイルを選ぶ…")
	if pick == null or choose == null:
		_check(false, "人材とファイルの選択欄")
		_finish(folder)
		return
	var leader: Dictionary = workshop.doc.data.persons[0]
	_check(leader.id == "pilot" and pick.get_item_text(0).ends_with("（pilot）"), "人材を選ぶ")
	workshop._save(scenario)
	choose.pressed.emit()
	var chooser: FileDialog = window.get_child(window.get_child_count() - 1)
	chooser.file_selected.emit(ProjectSettings.globalize_path(scenario))
	_check(not leader.has("leader_motion"), "シナリオJSONには差し替えない")
	await process_frame
	choose.pressed.emit()
	chooser = window.get_child(window.get_child_count() - 1)
	var external := ProjectSettings.globalize_path(custom)
	chooser.file_selected.emit(external)
	_check(leader.get("leader_motion") == external and workshop._dirty, "ファイルを人材に割り当てる")
	await process_frame
	var reset := _button_in(content, "兵種の既定に戻す")
	if reset == null:
		_finish(folder)
		return
	reset.pressed.emit()
	_check(not leader.has("leader_motion"), "兵種の既定に戻せる")
	choose.pressed.emit()
	chooser = window.get_child(window.get_child_count() - 1)
	chooser.file_selected.emit(external)
	await process_frame
	window.get_ok_button().pressed.emit()
	# 同じ兵種の別の隊長がいても、その人の動きには影響しない。
	for person: Dictionary in workshop.doc.data.persons:
		if person.id == "keeper":
			person.leader = leader.leader
	workshop._save(scenario)
	workshop._load(scenario)
	_check(workshop.doc.data.persons[0].get("leader_motion") == external, "シナリオを開き直すと割当が残る")
	workshop._play()
	await process_frame
	game._start_new("blue")
	var core = game.core
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 41902
	var stage := Battle.build_stage(core, attack, "attack")
	_check(stage.squads[0].get("leader_motion") == external
		and stage.squads.filter(func(squad: Dictionary): return squad.has("leader_motion")).size() == 1,
		"通常戦闘へ指定した隊長だけの動きを渡す")
	game._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var first: int = sim.utype[sim.squad_leader[0]]
	var other_i: int = stage._owners.find("keeper")
	var other: int = sim.utype[sim.squad_leader[other_i]]
	_check(first != other and sim.type_ids[first] == sim.type_ids[other], "同じ兵種の隊長ごとに別の動き")
	_check(sim.motion_rigs[first].data.name == rig.name and sim.motion_rigs[first].path == external
		and is_equal_approx(sim.types[first].fixed_strike.hit_start, 0.21), "選んだ動きと槍の判定時刻で戦う")
	_check(sim.motion_rigs[other].path == SAMPLE, "指定していない隊長は既定の動き")
	_check(not sim.motion_rigs.has(sim.utype[sim.squad_members[0][1]]), "一般兵の動きは既定のまま")
	for i in 5:
		sim.step()
	battle.queue_free()
	root.get_node("Bridge").core = null
	await process_frame
	_finish(folder)


func _button_in(parent: Node, title: String) -> Button:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title:
			return node
	_check(false, "ボタン「%s」がある" % title)
	return null


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)


func _finish(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("人材の動き　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
