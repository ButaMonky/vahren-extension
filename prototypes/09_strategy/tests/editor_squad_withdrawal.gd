# 作者画面で部隊の撤退を設定し、通常出撃で撤退部隊が帰還することを確かめる。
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
	print("撤退の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 同じ地図で撤退を設定し、編集した内容を作業地図から開き直す。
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
	tool.select_event(2)
	tool.select(0)
	var person := tool._props.find_child("GimmickTrack_person", true, false) as LineEdit
	var ready := _check(editor.split_view.enabled and person != null and tool.tracks()[0].type == "person_withdraw",
		"真上・斜めで舟着き場と撤退トラックを開く")
	if ready:
		person.text = "mio"
		person.text_submitted.emit("mio")
		_check(tool.tracks()[0].person == "mio", "撤退する人材を変更する")
		var path := "user://squad-withdrawal.work.json"
		if _check(editor._save(path) and editor._read_tab(path, false) >= 0, "別名で保存して開き直す"):
			tool.select_event(2)
			_check(tool.tracks()[0].person == "mio" and tool.doc().trigger.lua.contains("舟着き場"),
				"撤退する人材と開始条件が保存後も残る")
		editor.split_view.restore(split_state)
		tool.select(0)
		var capture := OS.get_environment("VAHREN_WITHDRAW_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "二画面を記録")
	editor.queue_free()
	await process_frame
	return ready


# ナギを舟着き場へ導き、撤退を判定した後の戦闘を保存して再開する。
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
	var attack: Dictionary = strategy.core.make_attack(["mio", "nagi"], "yard")
	if not _check(not attack.is_empty(), "戦略でナギと前衛を編成"):
		return
	strategy._open_battle_dialog(attack, "attack", false)
	if not _check(_press(strategy.dialog, "戦う（戦闘画面へ）"), "編成画面から通常出撃"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	_advance(battle, 42)
	var squad: int = battle.sim.stage_squad_ids[1]
	if not _check(squad >= 0 and battle.sim.winner == -1, "まだ舟着き場へ着いていない増援を選べる"):
		return
	battle.sim.order_move(squad, Vector2(9.5, 12.5))
	_advance(battle, 145)
	if not _check(battle.sim.battle_person_state("nagi") == "withdrawn"
			and battle.sim.battle_person_state("mio") == "alive" and battle.sim.winner == -1,
			"ナギだけが撤退し、ミオの戦闘が続く"):
		return
	if not _check(_press(battle, "保存してタイトルへ"), "ナギの撤退後に途中保存"):
		return
	await scene_changed
	current_scene._load_slot(0)
	var bridge := root.get_node("Bridge")
	if not _check(not bridge.restored_battle.is_empty(), "タイトルの通常ロードから開き直す " + bridge.load_problem):
		return
	await scene_changed
	battle = current_scene
	battle.set_process(false)
	_check(battle.sim.battle_person_state("nagi") == "withdrawn", "再開後もナギは帰還待ち")
	_advance(battle, 210)
	if not _check(battle.sim.winner == 2 and battle.end_label.visible, "ミオの戦闘は時間切れまで続く"):
		return
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await scene_changed
	_check(current_scene.core.bases.yard.owner == "partners" and current_scene.core.persons.nagi.base == "shed"
		and current_scene.core.persons.nagi.acted, "撤退済みのナギが戦略の出撃元へ戻る")
	var shown := false
	for row in current_scene.dialog.find_children("*", "Label", true, false):
		if "ナギ" in row.text and "部隊が撤退" in row.text:
			shown = true
	_check(shown, "戦果画面でナギの個別撤退を確認する")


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
