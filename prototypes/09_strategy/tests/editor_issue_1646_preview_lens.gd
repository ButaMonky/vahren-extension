extends "res://tests/editor_issue_1642_preview_zoom.gd"


func _mouse(win: Window, point: Vector2, index: int, down := true, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = index
	event.pressed = down
	event.ctrl_pressed = ctrl
	win.push_input(event, true)


func _move(win: Window, point: Vector2, mask: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.button_mask = mask
	win.push_input(event, true)


func _run() -> void:
	var ops := preload("res://scripts/strategy/cutscene_common_ops.gd")
	ops.path = "user://lens_mouse_%d.cfg" % Time.get_ticks_usec()
	ops.load_settings()
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"tracks":[]})
		board.add_short_text()
		board.seek(1.0)
		var original := board.shot.duplicate(true)
		var canvas := board._canvas
		var lens := board._preview_row.lens
		await _settle()
		for separate in [false,true]:
			if separate:
				board._panel_layout._detach("preview")
				await _settle()
				canvas.get_window().size = Vector2i(1100,700)
				await _settle()
			var win := canvas.get_window()
			_check_lens_tooltip(board, win, "%dx%d / %s" % [extent.x, extent.y, "別窓" if separate else "統合"])
			var key := lens.key.get_global_rect().get_center()
			board._set_preview_percent(0)
			_mouse(win,key,MOUSE_BUTTON_LEFT)
			await _settle()
			_check(lens.readout.visible and lens.readout.text == "WindowSize","左押下で枠合わせ表示")
			_move(win,key+Vector2.UP*20,MOUSE_BUTTON_MASK_LEFT)
			_check(canvas.editor_percent > 0 and lens.readout.text.ends_with("%"),"上ドラッグで倍率表示")
			_mouse(win,key+Vector2.UP*20,MOUSE_BUTTON_LEFT,false)
			_check(not lens.readout.visible and not lens.menu.visible,"解放で閉じる")
			board._set_preview_percent(50)
			_move(win,key,0)
			_mouse(win,key,MOUSE_BUTTON_RIGHT)
			_mouse(win,key,MOUSE_BUTTON_RIGHT,false)
			await _settle()
			_check(lens.menu.visible and lens.menu.item_count == 8,"右クリック8項目")
			_check(lens.menu.is_item_checked(2) and not lens.menu.is_item_checked(0),"50%チェック")
			lens.menu.hide()
			await _settle()
			lens.menu.id_pressed.emit(200)
			await _settle()
			_check(canvas.editor_percent == 200,"倍率選択")
			var anchor := canvas.size * Vector2(0.34,0.64)
			var point := canvas.global_position + anchor
			var before: Vector2 = canvas._stage_view().affine_inverse() * anchor
			_mouse(win,point,MOUSE_BUTTON_WHEEL_UP,true,true)
			_mouse(win,point,MOUSE_BUTTON_WHEEL_UP,false,true)
			var after: Vector2 = canvas._stage_view().affine_inverse() * anchor
			_check(canvas.editor_percent == 220 and before.distance_to(after)<0.01,"ポインタ基準の拡大")
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN,true,true)
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN,false,true)
			_check(canvas.editor_percent == 198 and before.distance_to(canvas._stage_view().affine_inverse() * anchor)<0.01,"ポインタ基準の縮小")
			var pan: Vector2 = canvas.current_pan()
			_mouse(win,point,MOUSE_BUTTON_MIDDLE)
			_move(win,point+Vector2(50,20),MOUSE_BUTTON_MASK_MIDDLE)
			_mouse(win,point+Vector2(50,20),MOUSE_BUTTON_MIDDLE,false)
			_check(canvas.current_pan().distance_to(pan+Vector2(50,20))<0.01,"中ボタンで移動")
			_move(win,key,0)
			_mouse(win,key,MOUSE_BUTTON_RIGHT)
			_move(win,key-Vector2(30,10),MOUSE_BUTTON_MASK_RIGHT)
			_mouse(win,key-Vector2(30,10),MOUSE_BUTTON_RIGHT,false)
			_check(not lens.menu.visible and canvas.current_pan().distance_to(pan+Vector2(20,10))<0.01,"右ドラッグで移動")
			board._set_preview_percent(200,Vector2.ONE*9000)
			_check(canvas._stage_view().origin.length()<0.01,"端で停止")
			board._set_preview_percent(25,Vector2.ONE*9000)
			_check(canvas.current_pan().length()<0.01,"収まる軸を中央に戻す")
			var time := board.time
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN)
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN,false)
			_check(is_equal_approx(board.time,time+1.0/60),"ホイールで1コマ")
			_check(original == board.shot,"作品の値は不変")
			var drag_at := canvas.global_position + canvas.size * 0.5
			_mouse(win,drag_at,MOUSE_BUTTON_LEFT)
			_check(not board._object_guide._drag.is_empty(),"操作枠でドラッグ開始")
			var held_time := board.time
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_UP,true,true)
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_UP,false,true)
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_DOWN)
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_DOWN,false)
			_check(canvas.editor_percent == 25 and board.time == held_time,"編集ドラッグ中の倍率と時刻を保持")
			_mouse(win,drag_at,MOUSE_BUTTON_LEFT,false)
			if not separate and extent.x == 1920 and OS.get_environment("VAHREN_BAND_CAPTURE"):
				board._set_preview_percent(50)
				_mouse(win,key,MOUSE_BUTTON_LEFT)
				await _settle()
				win.get_texture().get_image().save_png(OS.get_environment("VAHREN_BAND_CAPTURE"))
				_mouse(win,key,MOUSE_BUTTON_LEFT,false)
			_check_pan_zoom(win, board)
			_check(ops.save({ops.WHEEL: true}), "中ボタンの読み替えを有効にする")
			board._set_preview_percent(200)
			_move(win, point, 0)
			await _settle()
			var hovered := win.gui_get_hovered_control()
			_check(hovered != null and board._preview_stage.is_ancestor_of(hovered) or hovered == board._preview_stage, "映像面にカーソル")
			_check(win.find_child("StoryCommonOps", true, false) != null or not separate, "別窓にも共通操作を接続")
			var base: Vector2 = canvas.current_pan()
			_mouse(win, point, MOUSE_BUTTON_MIDDLE)
			_move(win, point + Vector2(34, 16), MOUSE_BUTTON_MASK_MIDDLE)
			_mouse(win, point + Vector2(34, 16), MOUSE_BUTTON_MIDDLE, false)
			await _settle()
			_check(canvas.current_pan().distance_to(base + Vector2(34, 16)) < 0.01, "中ドラッグを優先 "+str(extent)+" 別窓 "+str(separate))
			for popup: PopupMenu in win.find_children("*", "PopupMenu", true, false):
				if popup.visible:
					_check(false, "中ドラッグでメニューを開かない "+str(popup.name))
					popup.hide()
			ops.save({})
		board._panel_layout._integrate("preview")
		await _settle()
		board.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ops.path))
	print("虫眼鏡 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))


# 中ボタンを離さずに拡縮し、次の移動が拡縮後の表示位置から始まることを確認する。
func _check_pan_zoom(win: Window, board: Control) -> void:
	var canvas: Control = board._canvas
	var model: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history()
	var time: float = board.time
	var start := canvas.global_position + canvas.size * 0.5 + Vector2(108, 76)
	var cursor := start + Vector2(26, 12)
	for wheel in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		board._set_preview_percent(200)
		_mouse(win, start, MOUSE_BUTTON_MIDDLE)
		_move(win, cursor, MOUSE_BUTTON_MASK_MIDDLE)
		var before: Vector2 = canvas._stage_view().affine_inverse() * (cursor - canvas.global_position)
		_mouse(win, cursor, wheel, true, true)
		_mouse(win, cursor, wheel, false, true)
		var after: Vector2 = canvas._stage_view().affine_inverse() * (cursor - canvas.global_position)
		var pan: Vector2 = canvas.current_pan()
		var level := 220 if wheel == MOUSE_BUTTON_WHEEL_UP else 180
		_check(canvas.editor_percent == level and before.distance_to(after) < 0.01, "中ドラッグ中の拡縮で指す点を維持")
		_move(win, cursor + Vector2.RIGHT, MOUSE_BUTTON_MASK_MIDDLE)
		_check(canvas.current_pan().distance_to(pan + Vector2.RIGHT) < 0.01, "拡縮後も右へ1pxだけ移動")
		_mouse(win, cursor + Vector2.RIGHT, MOUSE_BUTTON_MIDDLE, false)
	for direction in [Vector2.ONE, -Vector2.ONE]:
		board._set_preview_percent(200, direction * 9000)
		_mouse(win, cursor, MOUSE_BUTTON_MIDDLE)
		_mouse(win, cursor, MOUSE_BUTTON_WHEEL_DOWN, true, true)
		_mouse(win, cursor, MOUSE_BUTTON_WHEEL_DOWN, false, true)
		var edge: Vector2 = canvas.current_pan()
		_move(win, cursor - direction, MOUSE_BUTTON_MASK_MIDDLE)
		_check(canvas.current_pan().distance_to(edge - direction) < 0.01, "縮小で端に達した位置から内側に1px")
		_mouse(win, cursor - direction, MOUSE_BUTTON_MIDDLE, false)
	_check(board.shot == model and board.get_edit_history() == history and board.time == time, "中ドラッグと拡縮で作品・履歴・時刻は不変")


# 統合・別窓ともに虫眼鏡だけが実機と同じ説明を返すことを確認する。
func _check_lens_tooltip(board: Control, win: Window, case_label: String) -> void:
	const EXPECTED := "プレビュー表示の拡大率を変更"
	var row: Control = board._preview_row
	var button: Button = row.get_node("StoryPreviewLens")
	_check(button.get_window() == win and button.is_visible_in_tree() and not button.disabled
		and button.get_tooltip(button.size * 0.5) == EXPECTED, "虫眼鏡のツールチップ " + case_label)
	var neighbors_match := false
	for child in row.get_children():
		if child is Button and child != button and child.get_tooltip(child.size * 0.5) == EXPECTED:
			neighbors_match = true
	_check(not neighbors_match, "隣接ボタンには虫眼鏡の案内を付けない " + case_label)
