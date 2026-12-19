# 全18枚について「表示」と別窓の状態を照合する。
extends "res://tests/editor_issue_1631_panel_windows.gd"

const Layout := preload("res://scripts/strategy/cutscene_panel_layout.gd")


func _exercise(board: Board) -> void:
	var view := board.find_child("StoryPanelView", true, false) as MenuButton
	var original := board.shot.duplicate(true)
	_check(Layout.VIEW_IDS.size() == 18, "通常14枚とメディア4枚")
	for id: String in Layout.VIEW_IDS:
		var menu := view.get_popup()
		if id.begins_with("media"):
			menu = _submenu(menu, "メディアエクスプローラー")
		# 「レイアウト」の子メニューとレイヤー編集は番号が重なる。
		var index := _index(menu, Layout.TITLES[id])
		if id.begins_with("media"):
			index = menu.get_item_index(Layout.VIEW_IDS.find(id))
		if not _check(index >= 0 and menu.is_item_checkable(index), id + " の表示項目"):
			continue
		menu.about_to_popup.emit()
		var opened := menu.is_item_checked(index)
		if not opened:
			menu.id_pressed.emit(menu.get_item_id(index))
			await _settle()
		var panel: Control = board._panel_layout._panels[id]
		_check(panel.get_window() == root and _shown(panel), id + " を親に表示")
		await _context(board, id, DETACH)
		var win := _detached(board, id, panel)
		if not win:
			continue
		var expected := str(Layout.TITLES[id])
		match id:
			"layer":
				_check(win.title == "Layer%d" % panel.target, "分離直後の対象段")
				panel.show_layer(7)
				_check(win.title == "Layer7", "表示中の段変更に追従")
				panel.show_layer(1)
				expected = "Layer1"
			"player":
				expected = "Root"
				board.shot.scene_name = "渡し場"
				panel.sync_frame()
				_check(win.title == "渡し場", "シーン名変更に追従")
				board.shot.erase("scene_name")
				panel.sync_frame()
			"text": expected = "テキスト編集 [テキスト]"
			"color": expected = panel.title.text.strip_edges()
			"curve": expected = "時間制御"
		_check(win.title == expected, id + " の別窓見出し " + win.title)
		_check(menu.get_item_text(index) == Layout.TITLES[id] or id.begins_with("media"), id + " 表示名は固定")
		if id == "color":
			win.size = Vector2i(316, 420)
			await _settle()
			_check(win.size.x == 316, "色設定を初期幅より狭くできる")
		var rect := Rect2i(win.position, win.size)
		if id == "color" and root.size.x == 1920:
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				win.get_texture().get_image().save_png(path)
		await _context(board, id, "ウィンドウを閉じる")
		menu.about_to_popup.emit()
		_check(not win.visible and not menu.is_item_checked(index), id + " を閉じる")
		menu.id_pressed.emit(menu.get_item_id(index))
		await _settle()
		menu.about_to_popup.emit()
		_check(win.visible and panel.get_window() == win and _shown(panel)
			and menu.is_item_checked(index), id + " を同じ窓で再表示")
		_check(rect == Rect2i(win.position, win.size), id + " の場所と大きさ")
		await _context(board, id, INTEGRATE)
		_check(panel.get_window() == root and _shown(panel), id + " を親に統合")
		if id == "color":
			await _context(board, id, DETACH)
			win = _detached(board, id, panel)
			_check(win != null and win.size == rect.size, "色設定の再分離で手動の窓サイズを維持")
			await _context(board, id, INTEGRATE)
		if not opened:
			menu.id_pressed.emit(menu.get_item_id(index))
			await _settle()
	_check(board.shot == original, "配置操作で台本を変えない")
	await _target_titles(board)


# 三枚を同時に分離し、選択中と解除後で対象が残らないか調べる。
func _target_titles(board: Board) -> void:
	var layout := board._panel_layout
	for id: String in ["color", "curve", "text"]:
		layout._set_open(id, true)
		layout._detach(id)
		await _settle()
	board._open_property_details("color")
	await _settle()
	var wins: Dictionary = layout._windows
	_check(wins.color.title == "テキスト [文字色]", "文字色に変更 " + wins.color.title)
	_check(wins.text.title == "テキスト編集 [テキスト]", "本文に連動")
	board._current().keys = {"x": [[0.0, 420.0, "curve", [0.1, 0.5, 0.9, 0.55]], [1.0, 710.0, "linear"]]}
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	await _settle()
	_check(wins.curve.title.begins_with("テキスト [") and wins.curve.title.contains("X"), "曲線に連動 " + wins.curve.title)
	board.select_track(-1)
	await _settle()
	_check(wins.color.title == "色設定" and wins.curve.title == "時間制御"
		and wins.text.title == "テキスト編集", "解除時の三つの見出し")


# 本体・別窓それぞれに移動、右押下、解放を送り、実際に開いたメニューから選ぶ。
func _context(board: Board, id: String, label: String) -> void:
	var panel: Control = board._panel_layout._panels[id]
	var win := panel.get_window()
	var local := Vector2(12, 10)
	if id in ["timeline", "preview"]:
		local = panel.size * 0.5
	var point := panel.get_global_transform_with_canvas() * local
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	win.push_input(hover, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		win.push_input(event, true)
	await _settle()
	var menus: Array[PopupMenu] = []
	for node in win.find_children("*", "PopupMenu", true, false):
		if node.visible and node.get_parent().get_window() == win:
			menus.append(node)
	if _check(menus.size() == 1, id + " 右クリック " + label + " " + str(menus)):
		if win == root and id in ["timeline", "preview"]:
			var rect := Rect2i(menus[0].position, menus[0].size)
			_check(rect.grow(2).has_point(Vector2i(point)), id + " クリック位置に表示 " + str(rect, point))
		var index := _index(menus[0], "ウィンドウ配置")
		_check(index >= 0 and not menus[0].is_item_disabled(index), id + " の配置項目が有効")
		if id == "timeline" and win == root and root.size.x == 1920:
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				root.get_texture().get_image().save_png(path.get_basename() + "-context.png")
		var placement := _submenu(menus[0], "ウィンドウ配置")
		if _check(placement != null, id + " のウィンドウ配置 " + label):
			if win != root:
				_check(placement.item_count == 3 and _index(placement, INTEGRATE) == 0
					and placement.is_item_separator(1) and _index(placement, "ウィンドウを閉じる") == 2,
					id + " の別窓は統合と閉じるのみ")
			_choose(placement, label)
	for menu in menus:
		menu.hide()
	await _settle()



# 非既定のネイティブポップアップは Windows の隔離描画で明示的に検査する。
func _run() -> void:
	if "--native-ruler-anchor" not in OS.get_cmdline_user_args():
		await super._run()
		return
	var extent := Vector2i(1366, 768)
	var screen := root.current_screen
	var work := DisplayServer.screen_get_usable_rect(screen)
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless" \
			or work.size.x < extent.x or work.size.y < 880:
		printerr("時間目盛りの別窓試験には Windows の独立画面と十分な作業領域が必要")
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = extent
	await _settle()
	_check(root.size == extent, "分離した目盛りの試験寸法")
	print("目盛りの別窓 ", root.size, " dpi=", DisplayServer.screen_get_dpi(screen), " work=", work)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	await _settle()
	await _native_ruler_positions(board, work)
	board.free()
	await _settle()
	print("非埋込の目盛りメニュー　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _native_ruler_positions(board: Board, work: Rect2i) -> void:
	var before := [board.shot.duplicate(true), board.selected, board.time, board.get_edit_history()]
	var layout := board._panel_layout
	var panel: Control = layout._panels.timeline
	layout._detach("timeline")
	await _settle()
	var win := _detached(board, "timeline", panel)
	if not win:
		return
	win.size = Vector2i(840, 700)
	var results: Array[Dictionary] = []
	for offset: Vector2i in [Vector2i(65, 65), Vector2i(225, 145)]:
		if not root.gui_embed_subwindows:
			win.hide()
			await _settle()
			root.gui_embed_subwindows = true
			win.show()
		win.gui_embed_subwindows = false
		win.position = work.position + offset
		await _settle()
		var sample := await _native_ruler_popup(board._timeline, win, work)
		if not sample.is_empty():
			results.append(sample)
		_check([board.shot, board.selected, board.time, board.get_edit_history()] == before,
			"別窓のメニューを開閉しても台本・選択・時刻・履歴を保つ")
	if _check(results.size() == 2, "別窓の2位置で実際に表示"):
		_check(results[1].actual - results[0].actual == results[1].owner - results[0].owner,
			"目盛りメニューも別窓の移動量だけ動く")


func _native_ruler_popup(line: Control, win: Window, work: Rect2i) -> Dictionary:
	# OSカーソルを動かさず、合成移動が実際の目盛りに当たったことを確認。
	# ホバーだけ埋込側の解決を使い、押下前に両方の窓の埋込を外す。
	var local := Vector2(float(line.LABELS) + 64.0, 8.0)
	var point := line.get_global_transform_with_canvas() * local
	var events: Array[Vector2] = []
	var witness := func(input: InputEvent):
		if input is InputEventMouse:
			events.append(input.position)
	line.gui_input.connect(witness)
	var motion := InputEventMouseMotion.new()
	motion.window_id = win.get_window_id()
	motion.position = point
	motion.global_position = point
	win.push_input(motion, true)
	var ruler_hover := win.gui_get_hovered_control() == line and events == [local]
	root.gui_embed_subwindows = false
	if not _check(ruler_hover and win.gui_get_hovered_control() == line and not win.is_embedded()
			and not win.gui_embed_subwindows and not root.gui_embed_subwindows,
			"非埋込に切替後も独立窓の実際の目盛りを指す"):
		line.gui_input.disconnect(witness)
		return {}
	var requested: Array[Vector2i] = []
	var watch := func(node: Node):
		var menu := node as PopupMenu
		if menu and menu.name == &"StoryRulerMenu" and menu.get_parent() == win:
			menu.about_to_popup.connect(func(): requested.append(menu.position), CONNECT_ONE_SHOT)
	node_added.connect(watch)
	for pressed: bool in [true, false]:
		var input := InputEventMouseButton.new()
		input.window_id = win.get_window_id()
		input.button_index = MOUSE_BUTTON_RIGHT
		input.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
		input.position = point
		input.global_position = point
		input.pressed = pressed
		win.push_input(input, true)
	node_added.disconnect(watch)
	line.gui_input.disconnect(witness)
	await _settle()
	_check(events == [local, local, local], "移動・右押下・解放が同じ目盛りの座標に届く")
	var menu := win.get_node_or_null("StoryRulerMenu") as PopupMenu
	if not _check(menu != null and menu.visible and not menu.is_embedded(), "OS別窓の目盛りメニューが開く"):
		return {}
	# 要求位置とは別に、OSのクライアント原点と実際に届いた入力から期待位置を求める。
	var owner := DisplayServer.window_get_position(win.get_window_id())
	var expected := owner + Vector2i(win.get_final_transform() * (line.get_global_transform_with_canvas() * events[0]))
	var actual := DisplayServer.window_get_position(menu.get_window_id())
	var size := DisplayServer.window_get_size(menu.get_window_id())
	print("目盛りの位置　別窓 ", owner, " 期待 ", expected, " 要求 ", requested, " 表示 ", actual)
	_check(work.encloses(Rect2i(expected, size)), "画面端補正を必要としない位置")
	_check(requested == [expected], "メニュー要求位置を別窓のクライアント原点から求める")
	_check((actual - expected).length() <= 2.0, "実際のOSポップアップが右クリック地点に出る")
	menu.hide()
	await _settle()
	return {"owner": owner, "actual": actual}