# #1610：項目の値の隣の「この答えの条件をコピー」。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Condition := preload("res://scripts/strategy/cutscene_choice_condition.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "tracks": [], "markers": []})
	await process_frame
	board.add_track("choice")
	await process_frame
	var band: Dictionary = board.shot.tracks.back()
	var copy := _find(board, "ChoiceConditionCopy") as Button
	var value := _find(board, "ChoiceItemValue") as LineEdit
	var name_field := _find(board, "ChoiceResultName") as LineEdit
	check(copy != null and value != null and name_field != null, "ボタンと欄がある")
	if copy == null or value == null or name_field == null:
		finish()
		return
	check(copy.get_parent() == value.get_parent(), "値の欄の隣にある")
	check(copy.disabled and copy.tooltip_text.contains("結果の名前"), "結果の名前が空なら押せない")
	_type(name_field, "route")
	_type(value, "")
	check(copy.disabled and copy.tooltip_text.contains("値"), "値が空なら押せない")
	_type(value, "北\"の")
	await process_frame
	check(not copy.disabled and band.items[0].value == "北\"の" and band.properties.result_name == "route", "入れれば押せる")
	var before: Dictionary = board.shot.duplicate(true)
	DisplayServer.clipboard_set("")
	copy.pressed.emit()
	await process_frame
	var expected := "return " + Condition.comparison("route", "北\"の")
	if DisplayServer.get_name() != "headless":
		check(DisplayServer.clipboard_get() == expected, "クリップボード：%s" % DisplayServer.clipboard_get())
	check(board._track_status.text == Condition.COPIED_MESSAGE, "案内が出る：%s" % board._track_status.text)
	check(board.shot == before, "コピーは作品を変えない")
	finish()


func _find(board: Node, id: String) -> Node:
	return board._fields.find_child(id, true, false)


func _type(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func finish() -> void:
	print("結果：成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)
