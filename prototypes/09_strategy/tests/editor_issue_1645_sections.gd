extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const ADD_POINT := "オブジェクトの中間点を追加"
const REMOVE_POINT := "オブジェクトの中間点を削除"
const FORWARD := "次のセクションに移動"
const BACKWARD := "前のセクションに移動"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 100.0 / 60, "layer_order": "free", "tracks": [
			{"id": "one", "kind": "text", "layer": 1, "start": 10.0 / 60, "end": 50.0 / 60, "properties": {"text": "夜明け"}},
			{"id": "two", "kind": "text", "layer": 2, "start": 0.0, "end": 100.0 / 60, "properties": {"text": ""}}]})
		await _settle()
		board._select_band(0, false)
		board.seek(22.0 / 60)
		var bar := board.find_child("StoryMainMenu", true, false)
		var button := bar.get_child(1) as MenuButton
		var edit := button.get_popup()
		var nav := _sub(edit, "移動")
		_check(not _disabled(edit, ADD_POINT) and _disabled(edit, REMOVE_POINT), "追加前")
		_choose(edit, ADD_POINT)
		await _settle()
		_check(_disabled(edit, ADD_POINT) and not _disabled(edit, REMOVE_POINT), "追加後")
		button.show_popup()
		await _settle()
		edit.set_focused_item(_index(edit, REMOVE_POINT))
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		edit.hide()
		await _settle()
		board.seek(23.0 / 60)
		_check(_disabled(edit, REMOVE_POINT), "隣のフレームの印は消せない")
		for pair in [[BACKWARD, 22], [BACKWARD, 10], [BACKWARD, 10], [FORWARD, 22], [FORWARD, 49], [FORWARD, 49], [BACKWARD, 22]]:
			_choose(nav, pair[0])
			_check(is_equal_approx(board.time, pair[1] / 60.0), str(pair))
			if pair[1] != 22:
				_check(_disabled(edit, ADD_POINT) and _disabled(edit, REMOVE_POINT), "両端は追加削除不可")
		_choose(edit, REMOVE_POINT)
		_check(not board._current().has("midpoints"), "現在の印だけ削除")
		board.seek(0.0)
		_choose(nav, FORWARD)
		_check(is_equal_approx(board.time, 10.0 / 60), "帯の手前から開始へ")
		board.seek(99.0 / 60)
		_choose(nav, BACKWARD)
		_check(is_equal_approx(board.time, 49.0 / 60), "帯の後ろから最終フレームへ")
		_check(board.undo_edit() and board._current().has("midpoints"), "削除を取り消す")
		board.free()
	print("セクション移動 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
