extends "res://tests/editor_issue_1645_ruler_menu.gd"

const OPTION := "中間点追加・分割を現在のフレームで行う"


func _button(line: Control, point: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	root.push_input(e, true)


func _move(line: Control, point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _band(board: Control, at: float) -> PopupMenu:
	var line: Control = board._timeline
	await _right(line, Vector2(line.pixel(at), line.HEADER + 15))
	return board.find_child("StoryBandMenu", true, false) as PopupMenu


func _press_point(menu: PopupMenu, label: String) -> void:
	_check(not _disabled(menu, label), label + " 有効")
	_choose(menu, label)
	menu.hide()
	await _settle()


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
		board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","name":"到着","layer":1,"start":0.0,"end":4.0,"properties":{"text":"霧の渡し場"}},
			{"id":"b","kind":"text","name":"出発","layer":1,"start":4.0,"end":8.0,"properties":{"text":"舟を出そう"}},
			{"id":"c","kind":"text","name":"対岸","layer":2,"start":4.0,"end":9.0,"properties":{"text":"対岸"}}]})
		board.select_track(0)
		board.seek(6.0)
		await _settle()
		var line := board._timeline
		var click := line.time_at(Vector2(line.pixel(2.0), 0).x)
		print(extent, " 2秒の座標を再変換したコマ ", "%.10f" % (click * line.FPS))
		await _press_point(await _band(board, 2.0), "中間点を追加")
		_check(board.shot.tracks[0].midpoints == [2.0] and board.time == 6.0, "再生位置を動かさず追加")
		var menu := await _band(board, 2.0)
		_check(not _disabled(menu, "中間点を追加") and not _disabled(menu, "中間点を削除"), "次の空きへの追加と現在の点の削除が可能")
		menu.hide()
		await _settle()
		await _press_point(await _band(board, 3.0), "中間点を追加")
		var start := Vector2(line.pixel(2.0), line.HEADER + 2)
		var finish := Vector2(line.pixel(1.0), start.y)
		_button(line, start, true)
		_move(line, finish)
		_button(line, finish, false)
		await _settle()
		_check(board.shot.tracks[0].midpoints == [1.0, 3.0], "逆三角を移動")
		_check(board.undo_edit() and board.shot.tracks[0].midpoints == [2.0, 3.0], "移動取消")
		_check(board.redo_edit(), "移動を再実行")
		await _settle()
		_button(line, finish, true)
		_move(line, start)
		var arrow := InputEventKey.new()
		arrow.keycode = KEY_RIGHT
		arrow.pressed = true
		root.push_input(arrow, true)
		_button(line, start, false)
		_check(is_equal_approx(board.shot.tracks[0].midpoints[0], 2.0 + 1.0 / line.FPS), "押しながら右キー")
		board.undo_edit()
		await _settle()
		_button(line, finish, true)
		_move(line, start)
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.pressed = true
		root.push_input(escape, true)
		_button(line, start, false)
		await _settle()
		_check(board.shot.tracks[0].midpoints == [1.0, 3.0], "Escで仮移動取消")
		await _right(line, finish)
		menu = board.find_child("StoryBandMenu", true, false)
		_check(menu != null, "三角の中央で右クリック")
		if not menu:
			quit(1)
			return
		menu.position = Vector2i(820, 30)
		menu.set_focused_item(_index(menu, "中間点を削除"))
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		await _press_point(menu, "中間点を削除")
		_check(board.shot.tracks[0].midpoints == [3.0], "近い点だけ削除")
		await _press_point(await _band(board, 1.5), "分割")
		_check(board.shot.tracks[0].end == 1.5 and board.time == 6.0, "メニューの位置で分割")
		var ruler := await _ruler(board)
		var options := _sub(ruler, "オプション")
		_check(not options.is_item_checked(_index(options, OPTION)), "初期オフ")
		_choose(options, OPTION)
		ruler.hide()
		await _settle()
		board.seek(2.5)
		await _press_point(await _band(board, 2.0), "中間点を追加")
		_check(board.shot.tracks[1].midpoints == [2.5, 3.0], "分割後の時刻と再生位置")
		_check(board.shot.tracks[0].midpoints == [3.0], "分割元とは独立")
		await _press_point(await _band(board, 2.0), "分割")
		_check(board.shot.tracks[1].end == 2.5, "現在フレームで分割")
		board.undo_edit()
		await _settle()
		var triangle := Vector2(line.pixel(3.0), line.HEADER + 2)
		_button(line, triangle, true)
		root.push_input(arrow, true)
		var split := InputEventKey.new()
		split.keycode = KEY_S
		split.pressed = true
		root.push_input(split, true)
		_button(line, triangle, false)
		await _settle()
		_check(is_equal_approx(board.shot.tracks[1].end, 3.0 + 1.0 / line.FPS), "押しながら右キーとSで予告位置に分割")
		_check(board.undo_edit() and board.shot.tracks[1].midpoints == [2.5, 3.0], "中間点の移動と分割をまとめて取消")
		board.free()
	print("帯の中間点 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
