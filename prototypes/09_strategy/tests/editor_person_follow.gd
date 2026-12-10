# 作者画面で追従の設定・保存と通常出撃での再開を確かめる。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORK := "res://data/strategy/north_ferry_hold/scenario.json"
var passed := 0
var failed := 0


# 画面に必要なオートロードの準備後に始める。
func _initialize() -> void:
	_run.call_deferred()


# 編集と戦略からの出撃を確認し、結果を実行器へ返す。
func _run() -> void:
	if await _author():
		await _play()
	print("追従の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 追従相手を編集し、作業地図として保存して再読する。
func _author() -> bool:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await process_frame
	editor._open_dict(Loader.load_json(WORK.get_base_dir().path_join("assets/ferry.json")))
	editor.set_mode("gimmick")
	var split_state := {"enabled": true, "active": "iso", "linked": false, "ratio": 0.5,
		"centers": {"top": Vector2(12, 8), "iso": Vector2(12, 8)}, "zooms": {"top": 1.3, "iso": 1.1}}
	editor.split_view.restore(split_state)
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(3)
	tool.select(0)
	var person := tool._props.find_child("GimmickTrack_target", true, false) as LineEdit
	var ready := _check(editor.split_view.enabled and person != null and tool.tracks()[0].type == "person_follow",
		"真上・斜めで追従と解除のトラックを開く")
	if ready:
		person.text = "mio"
		person.text_submitted.emit("mio")
		_check(tool.tracks()[0].target == "mio", "追従相手を変更する")
		var path := "user://person-follow.work.json"
		if _check(editor._save(path) and editor._read_tab(path, false) >= 0, "別名で保存して開き直す"):
			tool.select_event(3)
			_check(tool.tracks()[0].target == "mio" and tool.tracks()[1].type == "person_release",
				"追従する相手と解除のトラックが保存後も残る")
		editor.split_view.restore(split_state)
		tool.select(0)
		var capture := OS.get_environment("VAHREN_FOLLOW_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "二画面を記録")
	editor.queue_free()
	await process_frame
	return ready


# ナギに追従するスズを通常戦闘で進め、保存後に相手の進路を変える。
func _play() -> void:
	var doc := Authoring.new()
	if not _check(doc.open(WORK) == OK, "見本の作品を選ぶ"):
		return
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var strategy := current_scene
	strategy._workshop_scenario = doc.data
	strategy._workshop_portable_work = Assets.portable_identity(ProjectSettings.globalize_path(WORK))
	strategy._start_new("ferrymen")
	var attack: Dictionary = strategy.core.make_attack(["mio", "suzu", "nagi"], "yard")
	if not _check(not attack.is_empty(), "戦略でナギとスズと前衛を編成"):
		return
	strategy._open_battle_dialog(attack, "attack", false)
	if not _check(_press(strategy.dialog, "戦う（戦闘画面へ）"), "編成画面から通常出撃"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	_advance(battle, 42)
	var guide: int = battle.sim.stage_squad_ids[2]
	var escort: int = battle.sim.stage_squad_ids[1]
	if not _check(guide >= 0 and escort >= 0 and battle.sim.winner == -1, "ナギが増援として現れる"):
		return
	battle.sim.order_move(guide, Vector2(20.5, 5.5))
	_advance(battle, 80)
	if not _check(battle.sim.squad_order[escort] == 1 and battle.sim.squad_goal[escort].x > 6,
			"スズの部隊はナギを追従"):
		return
	if not _check(_press(battle, "保存してタイトルへ"), "追従中に途中保存"):
		return
	await scene_changed
	current_scene._load_slot(0)
	var bridge := root.get_node("Bridge")
	if not _check(not bridge.restored_battle.is_empty(), "タイトルの通常ロードから開き直す " + bridge.load_problem):
		return
	await scene_changed
	battle = current_scene
	battle.set_process(false)
	battle.sim.order_move(guide, Vector2(19.5, 14.5))
	_advance(battle, 145)
	_check(battle.sim.squad_goal[escort].y > 7.5, "再開後にナギが向きを変えると追従先も更新")
	_advance(battle, 155)
	_check(battle.sim.squad_order[escort] == 0, "予定時刻に追従を解除")
	_advance(battle, 210)
	if not _check(battle.sim.winner == 2 and battle.end_label.visible, "追従を終えてから時間切れで決着"):
		return
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await scene_changed
	_check(current_scene.core.persons.suzu.base == "shed" and current_scene.core.persons.nagi.base == "shed",
		"スズとナギは出撃元に帰る")


# 製品の更新処理で、停止条件または指定の刻みまで進める。
func _advance(battle: Node, until: int) -> void:
	battle.paused = false
	while battle.sim.tick < until and battle.sim.winner == -1:
		battle._process(battle.sim.dt)
	battle.paused = true


# 本来の画面と同じボタンの信号を使う。
func _press(parent: Node, label: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return false


# 操作の結果を集計する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
