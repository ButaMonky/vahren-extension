# 作者画面で護衛条件を編集し、通常出撃で到着による勝利を確かめる。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORK := "res://data/strategy/north_ferry_hold/scenario.json"
const CONDITION := 'return (battle_person_in_area("nagi", "抜け道"))'
var passed := 0
var failed := 0


# 画面に必要なオートロードの準備後に始める。
func _initialize() -> void:
	_run.call_deferred()


# 編集と戦略からの出撃を確認し、結果を実行器へ返す。
func _run() -> void:
	if await _author():
		await _play()
	print("護衛の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 同じ地図のもう一つのイベントを独立して編集する。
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
	tool.select_event(1)
	tool.select(0)
	var source := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
	var apply := editor.find_child("GimmickTriggerApply", true, false) as Button
	var side := tool._props.find_child("GimmickTrack_side", true, false) as OptionButton
	var ready := _check(editor.split_view.enabled and source != null and apply != null and side != null,
		"真上・斜めで護衛のLua欄と勝敗トラックを開く")
	if ready:
		_check(source.text != CONDITION, "保存済みのものと異なるLua本文を使う")
		source.text = CONDITION
		apply.pressed.emit()
		side = tool._props.find_child("GimmickTrack_side", true, false) as OptionButton
		var defense := 1 if side.get_item_text(1) == "守り側の勝ち" else 0
		side.select(defense)
		side.item_selected.emit(defense)
		_check(tool.tracks()[0].side == "defend" and tool.doc().trigger.lua == CONDITION,
			"条件を適用し、守り側勝利に切り替えられる")
		var path := "user://escort-outcome.work.json"
		if _check(editor._save(path) and editor._read_tab(path, false) >= 0, "別名で保存して開き直す"):
			tool.select_event(1)
			_check(tool.tracks()[0].side == "defend" and tool.doc().trigger.lua == CONDITION,
				"別イベントの勝敗と条件が保存後も残る")
		editor.split_view.restore(split_state)
		tool.select(0)
		var capture := OS.get_environment("VAHREN_ESCORT_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "二画面を記録")
	editor.queue_free()
	await process_frame
	return ready


# ナギを抜け道へ導き、通常の戦闘結果として戦略に取り込む。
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
	if not _check(squad >= 0 and battle.sim.winner == -1, "増援が来ても抜け道の外では継続"):
		return
	battle.sim.order_move(squad, Vector2(9.5, 2.5))
	if not _check(_press(battle, "保存してタイトルへ"), "抜け道へ指示した直後に途中保存"):
		return
	await scene_changed
	current_scene._load_slot(0)
	var bridge := root.get_node("Bridge")
	if not _check(not bridge.restored_battle.is_empty(), "タイトルの通常ロードから開き直す " + bridge.load_problem):
		return
	await scene_changed
	battle = current_scene
	battle.set_process(false)
	_advance(battle, 145)
	if not _check(battle.sim.winner == 0 and battle.sim.battle_person_in_area("nagi", "抜け道")
			and "勝利！" in battle.end_label.text and battle.end_label.visible,
			"ナギの到着で制限時間を待たずに勝利"):
		return
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await scene_changed
	_check(current_scene.core.bases.yard.owner == "ferrymen" and current_scene.core.persons.nagi.base == "yard",
		"戦略で占領とナギの移動が反映される")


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
