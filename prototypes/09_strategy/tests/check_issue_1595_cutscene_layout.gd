extends SceneTree

const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	var track := {"id": "line", "kind": "text", "text": "渡し場", "start": 0.0, "end": 4.0}
	editor.scenario = {"sides": [], "events": [{"id": "intro", "name": "導入", "start": "scene", "nodes": [
		{"id": "scene", "kind": "shot", "shot": {"duration": 4.0, "tracks": [track]}, "next": "ending"},
		{"id": "ending", "kind": "end", "text": ""}
	]}]}
	root.add_child(editor)
	editor.select_node(0)
	var board := editor._shot
	board.select_track(0)
	board.seek(1.5)
	var toggle := editor._settings_toggle
	var panel := editor._settings_panel
	await _settle()
	_check(toggle.visible and not panel.visible and board.visible, "初期は設定を畳む")
	_check(not board._transport_bar.visible and not board._timeline_actions.visible, "補助操作バーは最初は非表示")
	board._show_aux_bars(true)
	await _settle()
	_check(board._transport_bar.is_visible_in_tree() and board._timeline_actions.is_visible_in_tree(), "上下の操作バーを表示")
	var width := board._timeline.size.x
	_check_layout(board)
	toggle.button_pressed = true
	await _settle()
	_check(panel.visible and board._timeline.size.x < width, "開くと時間軸が縮む")
	_check_layout(board)
	_check(board.selected == 0 and is_equal_approx(board.time, 1.5), "選択と時間を保持")
	editor.select_node(1)
	_check(not toggle.visible and panel.visible and not board.visible, "終了場面は設定を表示")
	editor.select_node(0)
	_check(toggle.visible and panel.visible, "戻ると開いたまま")
	toggle.button_pressed = false
	await _settle()
	_check(not panel.visible and is_equal_approx(board._timeline.size.x, width), "閉じると幅が戻る")
	editor.select_node(1)
	_check(panel.visible and not toggle.visible, "畳んだ後も終了場面は編集可能")
	editor.queue_free()
	await process_frame
	print("カットシーン設定 失敗 ", failures)
	quit(int(failures > 0))


func _settle() -> void:
	for i in 6:
		await process_frame


func _check_layout(board: Control) -> void:
	var inspector: Control = board._inspector
	print("設定全体 ", inspector.get_global_rect())
	_check(inspector.size.x >= 370 and Rect2(0, 0, 1920, 1080).encloses(inspector.get_global_rect()), "右欄が収まる")
	for id in ["StoryTransportBar", "StoryTimelineActions"]:
		var row := board.find_child(id, true, false) as Control
		var fits := Rect2(0, 0, 1920, 1080).encloses(row.get_global_rect())
		for item in row.get_children():
			if item is Control and item.visible:
				fits = fits and row.get_global_rect().encloses(item.get_global_rect())
		_check(fits, id)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("OK " if ok else "NG ", label)
