extends "res://tests/editor_issue_1645_right_cursor.gd"

const FOCUS := "シングルクリックでオブジェクトをフォーカス(レイヤー)"
const LAYER := "オブジェクトのクリック時にレイヤーを選択"


func _option(board: Control, label: String, value: bool) -> void:
	var menu := preload("res://scripts/strategy/cutscene_blank_menu.gd").build(board, 3, 0, true)
	board.add_child(menu)
	var options := _sub(menu, "オプション")
	var i := _index(options, label)
	_check(i >= 0 and not options.is_item_disabled(i), label)
	if options.is_item_checked(i) != value:
		options.index_pressed.emit(i)
	menu.free()


func _click_band(line: Control, twice := false) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = _row(line, 2, 3.0)
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.double_click = twice and down
		line._gui_input(event)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":5.0,"properties":{"text":"渡し舟"}},
			{"id":"b","kind":"text","layer":2,"start":1.0,"end":5.0,"properties":{"text":"夜明け","y":700.0}}]})
		await _settle()
		var line := board._timeline
		var bar := board.find_child("StoryMainMenu", true, false)
		var before := board.shot.duplicate(true)
		_check(line.focus_on_click and line.select_layer_on_click, "既定で両方有効")
		for focus in [false,true]:
			for layer in [false,true]:
				board._select_band(0,false)
				board.seek(2.0)
				_option(board,FOCUS,focus)
				_option(board,LAYER,layer)
				await _click_band(line)
				_check(board.selected == (1 if focus else 0), "設定対象 %s %s" % [focus,layer])
				_check(bar._current_layer() == (2 if focus and layer else 1), "対象段 %s %s" % [focus,layer])
				_check(board.time == 2.0 and before == board.shot and not board.can_undo_edit(), "再生位置と履歴を保持")
				if not focus:
					await _click_band(line,true)
					_check(board.selected == 1 and board.time == 2.0, "ダブルクリックでフォーカス")
				elif path:
					var suffix := "" if extent.x == 1920 else "-small"
					root.get_texture().get_image().save_png(path.get_basename() + suffix + (".png" if layer else "-keep.png"))
		board.free()
	print("帯のフォーカス 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
