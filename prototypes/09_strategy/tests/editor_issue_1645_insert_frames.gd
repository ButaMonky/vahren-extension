extends "res://tests/editor_issue_1645_object_length.gd"


func _insert(board: Control, at := 1.25) -> Window:
	board._open_add_menu(2, at)
	await _settle()
	await _use(board.find_child("StoryAddObjectMenu", true, false), "空のフレームを挿入")
	return root.find_child("StoryInsertFrames", true, false)


# OK の直属の吹き出しを、取得用の文字列とは別に調べる。
func _visible_reason(button: Button) -> String:
	for panel in button.get_children(true):
		if panel is PopupPanel and panel.visible and panel.theme_type_variation == &"TooltipPanel":
			for label in panel.get_children(true):
				if label is Label:
					return label.text
	return ""


# 埋め込み窓の OK を指してからは、入力欄やチェック欄をキーだけで操作する。
func _point_at(dialog: Window, control: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(dialog.position) + control.get_global_rect().get_center()
	motion.global_position = motion.position
	motion.relative = Vector2.RIGHT
	root.push_input(motion, true)
	await _settle()


# 文字の入力とスペースによる伸長切替を、同じ窓で試す。
func _type_in(dialog: Window, value: String) -> void:
	for letter in value:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = letter.unicode_at(0)
			event.unicode = event.keycode
			event.pressed = down
			dialog.push_input(event, true)
	await _settle()
	await _settle()


# 施錠した右片と重なる伸長を拒否した後、訂正時の表示と再確定の結果を照合する。
func _correct_insert(board: Control, mode: String, path: String) -> void:
	board.edit_shot({"duration":3.0, "layer_order":"free", "tracks":[
		{"id":"a","kind":"text","layer":1,"split_group":"a","start":0.0,"end":1.0,"properties":{"text":"左"}},
		{"id":"b","kind":"text","layer":3,"split_group":"a","start":1.5,"end":2.5,"locked":true,"properties":{"text":"右"}}]})
	board.seek(0.0)
	await _settle()
	var before: Dictionary = board.shot.duplicate(true)
	var dialog := await _insert(board, 0.5)
	_set_count(dialog, "60")
	dialog.stretch.button_pressed = true
	await _apply(dialog)
	_check(is_instance_valid(dialog) and dialog.visible, "伸長の重複は窓を閉じず拒否")
	if not is_instance_valid(dialog) or not dialog.visible:
		return
	var reason: String = dialog.ok.get_tooltip()
	_check(reason.contains("分割グループ") and reason.contains("重な"), "重複の理由")
	if mode == "コマ":
		_set_count(dialog, "060")
		_check(dialog.ok.get_tooltip() == reason, "同じコマ数なら案内を保持")
		_set_count(dialog, "-1")
		_check(dialog.ok.disabled and dialog.ok.get_tooltip().is_empty(), "無効入力で旧案内だけ消す")
		_set_count(dialog, "60")
		await _apply(dialog)
		_check(dialog.ok.get_tooltip() == reason, "再拒否で案内を戻す")
	var focus: Control = {"コマ":dialog.frames, "秒":dialog.seconds, "伸長":dialog.stretch}[mode]
	focus.grab_focus()
	if focus is LineEdit:
		focus.edit()
		focus.select_all()
	await _point_at(dialog, focus)
	await _point_at(dialog, dialog.ok)
	await create_timer(0.95).timeout
	await _settle()
	_check(_visible_reason(dialog.ok) == reason and not reason.is_empty(), mode + "：拒否理由の実表示")
	if path and mode == "コマ":
		root.get_texture().get_image().save_png(path.get_basename() + "-refused-%d.png" % root.size.y)
	await _type_in(dialog, {"コマ":"30", "秒":"0.5", "伸長":" "}[mode])
	_check(focus.has_focus() and not dialog.ok.disabled and dialog.gui_get_hovered_control() == dialog.ok,
		mode + "：入力先とOK上のマウス位置を保持")
	_check(dialog.ok.get_tooltip().is_empty(), mode + "：訂正した条件に古い案内を返さない")
	_check(_visible_reason(dialog.ok).is_empty(), mode + "：マウスを動かさず古い吹き出しが消える")
	if path and mode == "コマ":
		root.get_texture().get_image().save_png(path.get_basename() + "-corrected-%d.png" % root.size.y)
	_check(board.shot == before and board.time == 0.0 and board._history.is_empty(), "拒否・訂正では作品と履歴不変")
	if mode == "コマ":
		_check(dialog.frames.text == "30" and dialog.seconds.text == "0.5", "キーで30コマへ訂正")
		_set_count(dialog, "45")
		await _apply(dialog)
		_check(dialog.ok.get_tooltip() == reason and board.shot == before, "別の重複も拒否して理由を再設定")
		await _point_at(dialog, focus)
		await _point_at(dialog, dialog.ok)
		await create_timer(0.95).timeout
		await _settle()
		_check(_visible_reason(dialog.ok) == reason, "再拒否して戻ると再表示")
		_set_count(dialog, "30")
	if mode == "伸長":
		_check(not dialog.stretch.button_pressed, "伸長だけを解除")
	else:
		_check(dialog.frames.text == "30" and dialog.seconds.text == "0.5", "訂正した秒とコマの連動")
	await _apply(dialog)
	_check(not is_instance_valid(dialog) or not dialog.visible, mode + "：訂正後の確定")
	if mode == "伸長":
		_check(board.shot == before and not board.undo_edit(), "伸長解除では変更も履歴もなし")
	else:
		var after: Dictionary = board.shot.duplicate(true)
		_check(after.tracks[0].end == 1.5 and after.tracks[1] == before.tracks[1], "左だけ伸長して右は施錠を維持")
		_check(board.undo_edit() and board.shot == before and not board.undo_edit()
			and board.redo_edit() and board.shot == after, "訂正後の確定だけを一度で取消・再実行")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var model := {"duration":2.7, "layer_order":"free", "tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":2.7,"properties":{"text":"渡し舟"}}]}
		board.edit_shot(model.duplicate(true))
		board.seek(0.0)
		await _settle()
		var before := board.shot.duplicate(true)
		var dialog := await _insert(board)
		_check(dialog.visible and dialog.exclusive and not dialog.stretch.button_pressed, "モーダルと初期OFF")
		_set_count(dialog, "60")
		_check(dialog.seconds.text == "1", "60コマから1秒")
		await _apply(dialog)
		_check(board.shot == before and board.time == 0.0, "伸長なしなら変化なし")
		dialog = await _insert(board)
		dialog.seconds.text = "1"
		dialog.seconds.text_changed.emit("1")
		dialog.stretch.button_pressed = true
		await _settle()
		_check(dialog.frames.text == "60", "1秒から60コマ")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _apply(dialog)
		_check(board.shot.duration == 3.7 and board.shot.tracks[0].end == 3.7 and board.time == 0.0, "別段の帯だけ伸長し現在コマを保持")
		_check(board.undo_edit() and board.shot == before and board.redo_edit() and board.shot.duration == 3.7, "伸長の取消とやり直し")
		model.tracks[0].midpoints = [0.5,1.25,2.0]
		model.tracks[0].keys = {"x":[[0.5,50.0],[2.0,100.0]]}
		model.tracks.append({"id":"b","kind":"text","layer":3,"start":1.25,"end":3.0,"properties":{"text":"岸辺"}})
		model.duration = 3.0
		board.edit_shot(model.duplicate(true))
		await _settle()
		before = board.shot.duplicate(true)
		dialog = await _insert(board)
		_set_count(dialog, "30")
		dialog.stretch.button_pressed = true
		await _apply(dialog)
		var tracks: Array = board.shot.tracks
		_check(tracks[0].midpoints == [0.5,1.75,2.5] and tracks[0].keys.x[1][0] == 2.5, "基準以降の中間点とキー")
		_check(tracks[1].start == 1.75 and tracks[1].end == 3.5 and board.shot.duration == 3.5, "基準から始まる帯を移動")
		_check(board.undo_edit() and board.shot == before, "全段を一度で戻す")
		dialog = await _insert(board)
		_set_count(dialog, "30")
		await _apply(dialog)
		_check(board.shot.tracks[0] == before.tracks[0] and board.shot.tracks[1].start == 1.75, "OFFでも後続は移動")
		model.tracks.resize(1)
		model.tracks[0].erase("midpoints")
		model.tracks[0].end = 0.2
		model.tracks[0].keys = {"x":[[0.2,100.0]]}
		model.duration = 0.2
		for stretch in [false, true]:
			board.edit_shot(model.duplicate(true))
			await _settle()
			dialog = await _insert(board, 0.1 if stretch else 0.0)
			_set_count(dialog, "6")
			dialog.stretch.button_pressed = stretch
			await _apply(dialog)
			_check(board.shot.duration == 0.3 and board.Cuts.validate(board.shot).is_empty(), "最終キーとコマ境界を両立")
		# 分割するとキー未設定の字幕にも元の開始が曲線の起点として記録される。
		for first: int in [9, 18]:
			board.edit_shot({"duration":3.0, "layer_order":"free", "tracks":[
				{"id":"a","kind":"text","layer":1,"start":first / 60.0,"end":3.0,"properties":{"text":"橋"}}]})
			board.select_track(0)
			board.seek(1.0)
			await _settle()
			board._split_current_track()
			await _settle()
			before = board.shot.duplicate(true)
			_check(before.tracks.size() == 2 and board.Cuts.validate(before).is_empty(), "挿入前の分割が有効")
			dialog = await _insert(board, 0.0)
			_set_count(dialog, str(first * 2))
			await _apply(dialog)
			var moved := board.shot.duplicate(true)
			var expected := first * 3 / 60.0
			var rejected := is_instance_valid(dialog) and dialog.visible
			_check(not rejected and moved.tracks[0].start == expected and moved.tracks[0].key_start == expected,
				"分割後の左片は開始と起点が同じコマに移動")
			_check(moved.tracks[1].start == 1.0 + first * 2 / 60.0 and is_equal_approx(moved.tracks[1].key_start, expected)
				and board.Cuts.validate(moved).is_empty(), "右片の起点は右片の開始より前を保つ")
			if rejected:
				dialog.close_requested.emit()
				await _settle()
			_check(not rejected and board.undo_edit() and board.shot == before and board.redo_edit() and board.shot == moved,
				"分割後の挿入を一度で取消・再実行")
		for mode in ["コマ","秒","伸長"]:
			await _correct_insert(board, mode, path)
		board.free()
	print("空のフレームを挿入 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
