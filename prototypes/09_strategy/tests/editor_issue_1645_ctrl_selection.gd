extends "res://tests/editor_issue_1619_band_selection.gd"


# 実機で保存した focus と、削除操作で消えた帯の両方を確認する。
func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tracks := []
	for data in [["a",1,40,99], ["b",1,140,199], ["c",1,240,299], ["d",2,80,159], ["e",3,190,269], ["f",4,300,379]]:
		tracks.append({"id":data[0], "kind":"text", "layer":data[1], "start":data[2]/60.0, "end":(data[3]+1)/60.0,
			"properties":{"text":"舟を待つ" if data[0] == "f" else data[0]}})
	_board.edit_shot({"duration":10.0,"layer_order":"free","tracks":tracks})
	_timeline = _board._timeline
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0)
	await process_frame
	var a := _point(1, 65.0/60)
	var b := _point(1, 165.0/60)
	var f := _point(4, 335.0/60)
	var label := Vector2(48, a.y)
	var top := _point(1, 26.0/60)
	var bottom := _point(2, 171.0/60)
	_click(f, false)
	_click(a)
	_targets("a")
	_click(a)
	_targets("f")
	_click(f)
	_click(a)
	_targets("af")
	_click(a)
	_button(top,true)
	_motion(bottom)
	_button(bottom,false)
	_targets("abdf")
	_click(f,false)
	_click(label)
	_click(label)
	_targets("abc")
	_click(a)
	_targets("bc")
	_click(f,false)
	_click(b,true,false,true)
	_targets("b")
	_click(f,true,false,true)
	_targets("bcdef")
	_click(a,true,false,true)
	_targets("abcdef")
	_click(f,false)
	_click(f)
	_click(b,true,true)
	_targets("abcf")
	_click(f,false)
	_button(bottom,true)
	_motion(top)
	_button(top,false)
	_targets("abd")
	await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if path:
		root.get_texture().get_image().save_png(path)
	_key(KEY_C, true)
	var copied := ""
	for track: Dictionary in _board._band_clipboard:
		copied += track.id
	_check(copied == "abd", "複写 " + copied)
	_key(KEY_DELETE, false)
	_check(_board.shot.tracks.map(func(t): return t.id) == ["c","e","f"], "対象だけ削除")
	_check(_board._current().get("id") == "f", "削除後の設定対象")
	_check(_board.undo_edit(), "削除を取り消す")
	_targets("abd")
	_click(a,false)
	_check(_board._current().get("id") == "a" and _board._command_band_ids() == {"a":true}, "クリックで単独に戻る")
	_click(f,false)
	_click(a)
	preload("res://scripts/strategy/cutscene_length_dialog.gd").show_for(_board, _timeline)
	await process_frame
	await process_frame
	var dialog := root.find_child("StoryLengthDialog",true,false) as Window
	if dialog:
		_check(dialog.frames.text == "60", "長さは設定対象でなく選択した帯から取得")
		dialog.frames.text = "45"
		dialog.frames.text_changed.emit("45")
		dialog.ok.pressed.emit()
		await process_frame
		_check(is_equal_approx(_board.shot.tracks[0].end,85.0/60) and _board._current().id == "f" and is_equal_approx(_board._current().end,380.0/60), "長さはaだけ変更")
		_check(_board.undo_edit(), "長さを取り消す")
	else:
		_check(false, "長さの画面を開く")
	_targets("a")
	var cleared := false
	for button in _board.find_children("*", "Button", true, false):
		if button.text == "選択を解除" and button.tooltip_text.contains("キーと帯"):
			button.pressed.emit()
			cleared = true
			break
	_check(cleared and not _board._ctrl_bands and _board._band_selection.is_empty(), "解除後は設定対象の選択枠に戻る")
	_targets("f")
	_board.free()
	print("Ctrl選択 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed > 0))


func _targets(expected: String) -> void:
	var ids := _board._command_band_ids().keys()
	ids.sort()
	_check("".join(ids) == expected, "対象 " + expected + str(ids))
	_check(_board._current().get("id") == "f", "設定欄を維持 " + expected)
