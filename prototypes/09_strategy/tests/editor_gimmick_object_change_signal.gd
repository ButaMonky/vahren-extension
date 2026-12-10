# 物の差し替えに合図をつけ、履歴・地図・個別台本で同じ内容を保てるかを確かめる。
extends SceneTree

const Schema := preload("res://scripts/editor/gimmick_schema.gd")

var passed := 0
var failed := 0


# 画面とオートロードの初期化後に始める。
func _initialize() -> void:
	_run.call_deferred()


# 差し替えと台本の合図を別々に編集し、画面で保存と読込を確かめる。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	if is_instance_valid(editor.autosave.recovery):
		editor.autosave.recovery.hide()
	editor._open_dict(editor.BattleMap.blank_dict(32, 24))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	(editor.find_child("GimmickEventNew", true, false) as Button).pressed.emit()
	var event_field := editor.find_child("GimmickResultSignal", true, false) as LineEdit
	event_field.text = "前兆"
	event_field.text_submitted.emit(event_field.text)
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "object_change":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var field := _field(editor)
	_check(field != null and field.text.is_empty() and not tool.tracks()[0].has("result_signal"),
		"差し替えに専用の任意欄があり、新しいトラックは項目を持たない")
	if field != null:
		_edit_track(editor, tool, field)
	await _capture(editor, tool)
	editor.queue_free()
	await process_frame
	print("差し替えの合図の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 入力の確定方法、履歴、地図・台本への保存をそれぞれ調べる。
func _edit_track(editor, tool, field: LineEdit) -> void:
	var long_name := "橋".repeat(21)
	field.text = " " + "橋".repeat(22) + " "
	field.text_submitted.emit(field.text)
	_check(field.text == long_name and tool.tracks()[0].get("result_signal") == long_name
		and tool.doc().get("result_signal") == "前兆", "長い合図を正規化し、台本の合図は維持する")
	var save_button: Button = editor._top_bar.get_child(2)
	field.grab_focus()
	field.text = "  橋の崩落  "
	save_button.grab_focus()
	_check(tool.tracks()[0].get("result_signal") == "橋の崩落", "Enterなしで入力欄を離れて確定する")
	editor.undo()
	_check(tool.tracks()[0].get("result_signal") == long_name, "編集を元に戻せる")
	editor.redo()
	_check(tool.tracks()[0].get("result_signal") == "橋の崩落", "やり直すと合図を復元する")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(editor.map_for_save()))
	editor._open_dict(snapshot)
	editor.set_mode("gimmick")
	tool.select(0)
	field = _field(editor)
	_check(field != null and field.text == "橋の崩落", "地図を書き出して開き直しても表示する")
	var exported: Dictionary = JSON.parse_string(editor.gimmick_to_text(tool.doc()))
	_check(exported.result_signal == "前兆" and exported.tracks[0].result_signal == "橋の崩落",
		"台本を単体で書き出すと両方の合図が残る")
	if field != null:
		field.text = " "
		field.text_submitted.emit(field.text)
		_check(field.text.is_empty() and not tool.tracks()[0].has("result_signal"),
			"空欄ではトラックから項目を取り除く")
	tool._add_track.get_popup().id_pressed.emit(0)
	_check(_field(editor) == null, "他の種類のトラックには表示しない")


# 見本の橋の差し替えを選び、真上・斜めの下見と作者欄を記録する。
func _capture(editor, tool) -> void:
	var path := OS.get_environment("VAHREN_OBJECT_CHANGE_SIGNAL_CAPTURE")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	if not _open_capture_map(editor):
		return
	editor.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.43,
		"centers": {"top": Vector2(23, 14), "iso": Vector2(23, 14)}, "zooms": {"top": 0.95, "iso": 0.88}})
	tool.select_event(1)
	tool.select(2)
	var field := _field(editor)
	_check(field != null, "見本の橋の差し替えに合図欄がある")
	if field == null:
		return
	field.text = "橋の崩落"
	field.text_submitted.emit(field.text)
	tool.seek(1.03)
	await process_frame
	var container := field.get_parent()
	while container != null and not container is ScrollContainer:
		container = container.get_parent()
	if container is ScrollContainer:
		container.ensure_control_visible(field)
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path) == OK, "差し替えの編集と2画面の下見を記録する")


# 見本の地図は読み込み専用に開き、変更は画面内だけに置く。
func _open_capture_map(editor) -> bool:
	var open := int(editor._read_tab("res://data/maps/town_workshop_bridge.json", false)) >= 0
	_check(open, "見本の木橋を開く")
	if open:
		editor.set_mode("gimmick")
	return open


# 選択したトラックの合図欄を探す。
func _field(editor) -> LineEdit:
	return editor.find_child("GimmickTrack_result_signal", true, false) as LineEdit


# 試験の結果を記録する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
