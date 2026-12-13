extends "res://tests/editor_issue_1645_object_selection.gd"

const NEXT := "次のオブジェクトを選択"
const PREV := "前のオブジェクトを選択"


func _press(code: Key, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		e.shift_pressed = shift
		root.push_input(e, true)


# 実機の30fpsで測った0始まりのコマ番号に換算する。
func _at(board: Control, id: String, frame: int) -> bool:
	return board._current().get("id", "") == id and is_equal_approx(board.time * 30, float(frame))


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 9.0, "layer_order": "free", "tracks": [
		_track("A", 1, 0, 1), _track("B", 1, 3, 4),
		_track("E", 2, 8, 9), _track("C", 2, 1, 2), _track("D", 2, 4, 5),
		_track("F", 3, 1.5, 2.5), _track("G", 3, 2.5, 4.7)]})
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var line := board._timeline
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		line.fit_view()
		board.select_track(-1)
		board.seek(35.0 / 30)
		await _settle()
		line.grab_focus()
		_press(KEY_PERIOD)
		_press(KEY_COMMA)
		_check(board.selected == -1 and is_equal_approx(board.time, 35.0 / 30), "未選択を維持")
		_tab()
		_check(_at(board, "C", 35), "Tabは時刻を維持")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		await _settle()
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-before.png")
		_press(KEY_PERIOD)
		_check(_at(board, "D", 120), "別段を飛ばして次の開始点")
		await _settle()
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_tab()
		_check(_at(board, "G", 120), "同じコマの下段")
		_tab()
		_check(_at(board, "D", 120), "Tabは先頭へ循環")
		line.set_scale_level(27)
		_press(KEY_PERIOD)
		_check(_at(board, "E", 240), "配列の順序に依存しない")
		_check(line.pixel(board.time) >= line.LABELS and line.pixel(board.time) < line.size.x, "移動先を拡大中も表示")
		_press(KEY_PERIOD)
		_check(_at(board, "E", 240), "最後で停止")
		edit.about_to_popup.emit()
		_check(edit.is_item_disabled(_index(edit, NEXT)), "末尾で次を無効化")
		_press(KEY_COMMA)
		_check(_at(board, "D", 120), "前の開始点")
		board.seek(6.0)
		_choose(edit, PREV)
		_check(_at(board, "C", 30), "再生線が帯の外でも主選択が基準")
		_press(KEY_COMMA)
		_check(_at(board, "C", 30), "先頭で停止")
		_choose(edit, NEXT)
		_check(_at(board, "D", 120), "メニューから順送り")
		_press(KEY_PERIOD, true)
		_check(_at(board, "D", 120), "Shift併用は対象外")
		var field := LineEdit.new()
		board.add_child(field)
		field.grab_focus()
		_press(KEY_COMMA)
		_check(_at(board, "D", 120), "入力中は移動しない")
		field.free()
		_check(board.shot == before and history == board.get_edit_history().position, "作品と履歴を維持")
	board.free()
	print("同段の前後選択 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
