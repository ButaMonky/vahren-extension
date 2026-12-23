extends "res://tests/editor_issue_1645_effect_menus.gd"


const CAMERA_CONTROL_HEADING_TIP := "下位のレイヤーにあるオブジェクトをカメラの座標と目標点の方向にあわせて描画します"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var expected := [["カメラ制御", ["平行光源(カメラ制御)", "スポット光源(カメラ制御)", "点光源(カメラ制御)",
		"環境光(カメラ制御)", "ライトブルーム(カメラ制御)"]], ["カメラ効果", ["手ぶれ", "目標中心回転", "目標サイズ固定視野角",
		# 実機に無い自前の項目（#2673 段階6g、作者の決定）。実機の3項目の後ろに並ぶ。
		"スクリプト制御"]]]
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		board.edit_shot({"duration":6.0, "layer_order":"free", "tracks":[
			{"id":"cam","kind":"camera_control","layer":1,"start":0.0,"end":4.0,"properties":{}},
			{"id":"a","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"text":"霧の渡し場"}}]})
		board.select_track(0)
		await _settle()
		var panel := board._inspector
		_check(panel.master.text == "カメラ制御" and not panel.groups.has("drawing"), "標準描画を付けない")
		_check_camera_control_heading(board)
		_check(not board.find_child("StoryAudioMix", true, false).is_visible_in_tree(), "音量は補助欄へ")
		var rows: Dictionary = board._property_rows
		_check(rows.keys() == ["x","y","z","target_x","target_y","target_z","target_layer","focus_layer","tilt","depth_blur","fov","layers"], "カメラの12項目")
		_check(rows.focus_layer.input.step == 1 and rows.focus_layer.input.max_value == 1000 and rows.focus_layer.input.value == 0, "焦点レイヤー")
		_check(rows.depth_blur.input.max_value == 20 and rows.fov.input.max_value == 120 and is_equal_approx(rows.target_z.input.step, 0.01), "深度ぼけ・視野角・目標Z")
		panel.groups.object.button.pressed.emit()
		await _settle()
		_check(not rows.x.input.is_visible_in_tree() and not rows.focus_layer.input.is_visible_in_tree(), "まとめて折りたたむ")
		var folded_heading: Button = panel.groups.object.button
		_check(folded_heading.get_tooltip(folded_heading.size / 2.0) == CAMERA_CONTROL_HEADING_TIP, "閉じた見出しの案内")
		panel.groups.object.button.pressed.emit()
		await _settle()
		rows.focus_layer.input.value = 105
		await _settle()
		_check(board._current().properties.get("focus_layer") == 105 and board._property_rows.target_layer.input.value == 0, "焦点だけ編集")
		_check(board.undo_edit(), "焦点取消")
		await _settle()
		_check(board._property_rows.focus_layer.input.value == 0, "取消で復元")
		await _verify(board, expected)
		var popup := await _open(board, 0)
		popup.position = Vector2i(32, 10)
		var effects := await _expand(popup, FILTER)
		_check(_tree(effects) == expected, "カメラ制御とカメラ効果")
		await _expand(effects, "カメラ制御")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		popup.hide()
		await _settle()
		board.select_track(1)
		await _settle()
		var ordinary := panel._effects_menu()
		_check(_tree(_sub(ordinary, "カメラ制御")) == ["材質設定(カメラ制御)", "カメラ制御オプション"], "通常の帯に戻す")
		ordinary.free()
		var text_heading: Button = panel.groups.object.button
		_check(text_heading.get_tooltip(text_heading.size / 2.0) == "テキストを表示します\nテキストには各種制御文字が利用出来ます", "テキストの案内は従来どおり")
		board.add_track("camera")
		await _settle()
		var camera_heading: Button = panel.groups.object.button
		_check(camera_heading.get_tooltip(camera_heading.size / 2.0) == "カメラ", "通常のカメラの案内は従来どおり")
	board.edit_shot({"duration":6.0, "layer_order":"free", "tracks":[
		{"id":"cam","kind":"camera_control","layer":1,"start":0.0,"end":4.0,
		"properties":{"fov":150.0}, "keys":{"depth_blur":[[0.0,50.0,"linear"],[3.0,15.0,"linear"]]}}]})
	board.select_track(0)
	board.seek(0.0)
	await _settle()
	_check(board._property_rows.fov.input.value == 150 and board._property_rows.depth_blur.input.pair.get_child(0).value == 50, "読込値は表示")
	board._property_rows.fov.input.value = 140
	await _settle()
	_check(board._current().properties.fov == 120, "視野角の入力を制限")
	board._property_rows.depth_blur.input.pair.get_child(0).value = 40
	await _settle()
	_check(board._current().keys.depth_blur[0][1] == 20 and board._current().keys.depth_blur[1][1] == 15, "区間の変更した端点だけ制限")
	board.free()
	print("カメラ制御パネル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 個別見出しの案内と、名前を表示する上の見出しを区別する。
func _check_camera_control_heading(board: Control) -> void:
	var panel: Control = board._inspector
	var heading: Button = panel.groups.object.button
	var master: Button = panel.master
	var before: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history()
	_check(heading.name == &"StoryInspectorFold_object" and heading.text == "カメラ制御" and heading != master, "カメラ制御の個別見出し")
	_check(heading.get_tooltip(heading.size / 2.0) == CAMERA_CONTROL_HEADING_TIP, "カメラ制御の個別見出しの案内")
	_check(master.get_tooltip(master.size / 2.0) == board.track_title(board._current()), "上の見出しは帯名を維持")
	_check(board.shot == before and board.get_edit_history() == history, "案内を読んでも作品と履歴を変えない")
