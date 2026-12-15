# #2156 統合ログとシステム情報の見出しアイコンを実際にクリックする。
# 左の押下・分離／タブグループだけの項目・従来の右メニューを別々に確認する。
extends "res://tests/editor_issue_1639_monitor_panels.gd"


# 二つの表示寸法で、対象パネルの統合・別窓・再統合を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 5.0, "tracks": []})
		var layout: Variant = board._panel_layout
		for id: String in ["log", "system"]:
			layout._set_open(id, true)
			await _settle()
			var panel: Control = layout._panels[id]
			var log_panel: Control = layout._panels.log
			var tag := "%s / %dx%d" % [id, extent.x, extent.y]
			if id == "log":
				# 空ログの右コピーは無効。OSクリップボードは一切扱わない。
				await _header_click(root, (panel.scroll as Control).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
				var empty := _header_popups(layout)
				_check(log_panel.lines.is_empty() and empty.size() == 1
					and empty[0].get_item_text(0) == "ログをコピー" and empty[0].is_item_disabled(0),
					tag + " 空ログの既存右コピーは無効")
				await _header_dispose_popup(layout)
			log_panel.append_message("見出し配置の確認用の行")
			await _settle()
			await _check_header_route(board, panel, tag)
			# 既存の×は押さずに比較していた手順と分け、通常の閉じる操作も通す。
			var close := panel.get_child(0).get_child(1) as Button
			await _header_click(root, close.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			_check(layout._closed.has(id) and not panel.is_visible_in_tree(), tag + " 既存の×で閉じる")
			await _header_dispose_popup(layout)
		layout._set_open("histogram", true)
		await _settle()
		var graph: Control = layout._panels.histogram
		await _header_click(root, _title_point(graph, 1), MOUSE_BUTTON_LEFT)
		_check(_header_popups(layout).is_empty(), "%s ヒストグラムの左アイコンは対象外" % str(extent))
		await _header_dispose_popup(layout)
		await _check_edge(board, str(extent))
		await _check_group_and_selection(board, str(extent))
		board.free()
		await _settle()
	print("見出し配置 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 既存配置は操作せず、同じヘッダを切り離してから戻す。
func _check_header_route(board: Board, panel: Control, tag: String) -> void:
	var layout: Variant = board._panel_layout
	var id: String = panel.panel_id
	var before := _header_state(board)
	var icon := _title_point(panel, 1)
	var title := _title_point(panel, 4)
	var body := (panel.scroll as Control).get_global_rect().get_center()
	_check(panel.get_window() == root and icon.x < title.x, tag + " 統合見出しに対象字形")
	await _header_click(root, title, MOUSE_BUTTON_LEFT)
	_check(_header_popups(layout).is_empty(), tag + " タイトルの左クリックは開かない")
	await _header_click(root, body, MOUSE_BUTTON_LEFT)
	_check(_header_popups(layout).is_empty(), tag + " 本文の左クリックは開かない")
	_header_mouse(root, icon, MOUSE_BUTTON_LEFT, false)
	await _settle()
	_check(_header_popups(layout).is_empty(), tag + " 押下を伴わない解放では開かない")
	_header_mouse(root, title, MOUSE_BUTTON_LEFT, true)
	await process_frame
	_header_mouse(root, icon, MOUSE_BUTTON_LEFT, false)
	await _settle()
	_check(_header_popups(layout).is_empty(), tag + " 字形の外で押して字形へ移動しても開かない")
	await _header_click(root, body, MOUSE_BUTTON_RIGHT)
	await _assert_existing_context(panel, layout, tag + " 統合本文")
	await _header_click(root, icon, MOUSE_BUTTON_RIGHT)
	await _assert_existing_context(panel, layout, tag + " 統合アイコン右")
	await _assert_left_popup(panel, layout, tag + " 統合")
	_check(_header_state(board) == before, tag + " 表示・取消で配置と作品等は不変")
	layout._detach(id)
	await _settle()
	var detached := panel.get_window()
	_check(detached != root and detached.visible, tag + " 既存の分離は別窓")
	if detached != root and detached.visible:
		await _header_click(detached, _title_point(panel, 1), MOUSE_BUTTON_LEFT)
		_check(_header_popups(detached).is_empty() and _header_popups(layout).is_empty(), tag + " 別窓の左クリックは対象外")
		await _header_click(detached, (panel.scroll as Control).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await _assert_existing_context(panel, detached, tag + " 別窓本文")
	layout._integrate(id)
	await _settle()
	_check(panel.get_window() == root and layout._panels[id] == panel, tag + " 同じ部品を再統合")
	var returned := _header_state(board)
	await _assert_left_popup(panel, layout, tag + " 再統合")
	_check(_header_state(board) == returned, tag + " 再統合後も取消で状態不変")


# 同フレームに残る右座標を上書きせず、左字形の実入力に応答する。
func _assert_left_popup(panel: Control, owner: Control, tag: String) -> void:
	var icon := _title_point(panel, 1)
	var stale := Vector2(root.size.x * 0.87, 35.0)
	_header_mouse(root, stale, MOUSE_BUTTON_RIGHT, false)
	_header_mouse(root, icon, MOUSE_BUTTON_LEFT, true)
	await process_frame
	var menus := _header_popups(owner)
	_check(menus.size() == 1, tag + " 左アイコン押下で解放前に実ポップアップを一つ開く")
	if menus.size() != 1:
		_header_mouse(root, icon, MOUSE_BUTTON_LEFT, false)
		await _header_dispose_popup(owner)
		return
	var menu := menus[0]
	var old_popup := menu.get_instance_id()
	_check(menu.get_parent() == owner and owner.get_window() == root, tag + " 配置メニューは統合窓の所属")
	_assert_left_items(menu, tag, false, false)
	var where := Vector2(menu.position)
	_check(where.distance_squared_to(icon) < where.distance_squared_to(stale), tag + " 左の位置を使い古い右位置を使わない")
	# 画面端で調整されても、元のクリック点はメニュー項目に重ならない。
	_check(not Rect2(Vector2(menu.position), Vector2(menu.size)).has_point(icon), tag + " 組み込みメニューは起点を覆わない")
	var layout_state := _header_state(panel.board)
	# OSではなく自分の試験内で400msを超える長押しの解放を再現する。
	if tag.ends_with("統合") and not tag.ends_with("再統合"):
		await create_timer(0.45).timeout
	_header_mouse(root, icon, MOUSE_BUTTON_LEFT, false)
	await _settle()
	var after_release := _header_popups(owner)
	_check(after_release.size() == 1 and after_release[0].get_instance_id() == old_popup
		and _header_state(panel.board) == layout_state, tag + " 起動クリックの解放で項目を選ばず同じメニューを保つ")
	await _header_escape(root, menu)
	_check(_header_popups(owner).is_empty(), tag + " Escで配置を選ばず閉じる")
	await _header_click(root, icon, MOUSE_BUTTON_LEFT)
	var reopened := _header_popups(owner)
	_check(reopened.size() == 1 and reopened[0].get_instance_id() != old_popup, tag + " 閉じたポップアップを使い回さない")
	await _header_dispose_popup(owner)


# 右の5エリア・移動・閉じるや本文操作は、空の場所も含め左には混ぜない。
func _assert_left_items(menu: PopupMenu, tag: String, has_group: bool, grouped: bool) -> void:
	var labels: Array[String] = []
	for i in menu.item_count:
		if not menu.is_item_separator(i):
			labels.append(menu.get_item_text(i))
	var expected: Array[String] = ["ウィンドウを分離"]
	if has_group:
		expected.append("ウィンドウのグループに追加")
	expected.append_array(["ウィンドウのグループを作成", "ウィンドウのグループから外す"])
	_check(labels == expected, tag + " 項目は分離とタブグループに限定")
	_check(not menu.is_item_disabled(0) and menu.is_item_disabled(menu.item_count - 1) == not grouped,
		tag + " 分離は有効、グループ解除は所属時だけ有効")
	if has_group:
		var choices := menu.get_item_submenu_node(2)
		_check(choices != null and choices.item_count == 1 and choices.is_item_checked(0) == grouped,
			tag + " 同じエリアの既存グループへの入口と所属表示")


# 通常の論理窓内で見出しだけ表示下端へ寄せ、押下点への重なりを避ける。
func _check_edge(board: Board, tag: String) -> void:
	var layout: Variant = board._panel_layout
	layout._set_open("log", true)
	await _settle()
	var panel: Control = layout._panels.log
	var saved_position: Vector2 = board.position
	board.position.y += root.get_visible_rect().end.y - 18.0 - _title_point(panel, 1).y
	await _settle()
	var point := _title_point(panel, 1)
	_check(is_equal_approx(root.get_visible_rect().end.y - point.y, 18.0), tag + " 見出しを表示下端へ移した")
	_header_mouse(root, point, MOUSE_BUTTON_LEFT, true)
	await process_frame
	var menus := _header_popups(layout)
	_check(menus.size() == 1, tag + " 下端でも押下からメニューを表示")
	if menus.size() == 1:
		var opened := menus[0]
		_check(float(opened.position.y + opened.size.y) <= point.y, tag + " 下端では元のクリック点より上に表示")
		await create_timer(0.45).timeout
		_header_mouse(root, point, MOUSE_BUTTON_LEFT, false)
		await _settle()
		var after_release := _header_popups(layout)
		_check(after_release.size() == 1 and after_release[0] == opened and not layout._windows.has("log"),
			tag + " 下端で長押し後の同じ場所の解放は分離しない")
		await _header_dispose_popup(layout)
	else:
		_header_mouse(root, point, MOUSE_BUTTON_LEFT, false)
	board.position = saved_position
	await _settle()


# 条件付きタブグループを実表示し、後続の意図的な操作だけを配置に渡す。
func _check_group_and_selection(board: Board, tag: String) -> void:
	var layout: Variant = board._panel_layout
	layout._set_open("log", true)
	layout._set_open("histogram", true)
	layout._join("histogram", {})
	await _settle()
	var panel: Control = layout._panels.log
	await _header_click(root, _title_point(panel, 1), MOUSE_BUTTON_LEFT)
	var outside := _header_popups(layout)
	_check(outside.size() == 1, tag + " 所属外の既存グループを提示")
	if outside.size() == 1:
		_assert_left_items(outside[0], tag + " 所属外", true, false)
		await _header_escape(root, outside[0])
	await _header_dispose_popup(layout)
	layout._join("log", layout._group_of("histogram"))
	await _settle()
	await _header_click(root, _title_point(panel, 1), MOUSE_BUTTON_LEFT)
	var inside := _header_popups(layout)
	_check(inside.size() == 1, tag + " 所属中にも配置を表示")
	if inside.size() == 1:
		_assert_left_items(inside[0], tag + " 所属中", true, true)
		layout._detach("log")
		await _settle()
		_check(_header_popups(layout).is_empty(), tag + " 別窓への移動で古い左メニューを閉じる")
		layout._integrate("log")
		await _settle()
	await _header_dispose_popup(layout)
	await _header_click(root, _title_point(panel, 1), MOUSE_BUTTON_LEFT)
	var choice := _header_popups(layout)
	_check(choice.size() == 1, tag + " 再統合後の配置を選択できる")
	if choice.size() == 1:
		var old_shot: Dictionary = board.shot.duplicate(true)
		var old_history := board.get_edit_history()
		await _header_popup_key(root, choice[0], KEY_DOWN)
		await _header_popup_key(root, choice[0], KEY_ENTER)
		_check(panel.get_window() != root and layout._windows.has("log") and not layout._windows.has("system")
			and board.shot == old_shot and board.get_edit_history() == old_history, tag + " 実メニューで分離のみを選ぶとログだけ別窓")
	await _header_dispose_popup(layout)


# 既存本文の右メニューで、コピーなどを実行せず項目と窓だけを見る。
func _assert_existing_context(panel: Control, owner: Node, tag: String) -> void:
	var menus := _header_popups(owner)
	_check(menus.size() == 1, tag + " 既存の右メニューを表示")
	if menus.size() == 1:
		var menu := menus[0]
		var has_log := _has_menu_text(menu, "ログをコピー") and _has_menu_text(menu, "ログをクリア") and _has_menu_text(menu, "オプション")
		_check(_has_menu_text(menu, "ウィンドウ配置") and has_log == (panel.panel_id == "log"), tag + " 既存の項目構成")
		await _header_escape(panel.get_window(), menu)
		_check(_header_popups(owner).is_empty(), tag + " 実際のEsc入力で既存メニューを閉じる")
	await _header_dispose_popup(owner)


# 実ラベルの字形から窓内のクリック点を取る。
func _title_point(panel: Control, index: int) -> Vector2:
	var title := panel.get_child(0).get_child(0) as Label
	return title.get_global_transform_with_canvas() * title.get_character_bounds(index).get_center()


# 専用のGodot窓にのみ合成入力を送る。
func _header_click(win: Window, point: Vector2, button: MouseButton) -> void:
	_header_mouse(win, point, button, true)
	await process_frame
	_header_mouse(win, point, button, false)
	await _settle()


# イベント位置は窓内。物理マウスは動かさない。
func _header_mouse(win: Window, point: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = down
	event.button_mask = ((MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0)
	win.push_input(event, true)


# 実PopupにEscを送る。OSの入力やクリップボードへの書き込みではない。
func _header_escape(owner: Window, popup: PopupMenu) -> void:
	await _header_popup_key(owner, popup, KEY_ESCAPE)


# 実メニューが受け取るキーを送り、項目のcallbackは直接呼ばない。
func _header_popup_key(owner: Window, popup: PopupMenu, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	if popup.is_embedded():
		owner.push_input(event, true)
	else:
		event.window_id = popup.get_window_id()
		Input.parse_input_event(event)
	await _settle()


# 対象窓の直下に実際に表示されたポップアップだけを採る。
func _header_popups(owner: Node) -> Array[PopupMenu]:
	var found: Array[PopupMenu] = []
	for child in owner.get_children():
		if child is PopupMenu and child.visible:
			found.append(child)
	return found


# 対照の残存ポップアップを試験内で後始末する。
func _header_dispose_popup(owner: Node) -> void:
	for menu in _header_popups(owner):
		menu.hide()
	await _settle()


# 表示されたメニューの文字を読み、項目は起動しない。
func _has_menu_text(menu: PopupMenu, caption: String) -> bool:
	for i in menu.item_count:
		if menu.get_item_text(i) == caption:
			return true
	return false


# 作品・ログ・レイアウトなどを比較する。OSクリップボードは読み書きしない。
func _header_state(board: Board) -> Array:
	var layout: Variant = board._panel_layout
	var log_panel: Control = layout._panels.log
	return [layout._areas.duplicate(true), layout._groups.duplicate(true), layout._closed.duplicate(true),
		log_panel.log_text(), log_panel.get_log_settings().duplicate(true), (log_panel.output as RichTextLabel).text,
		board.shot.duplicate(true), board.get_edit_history(), board.selected, board.time, board._playing,
		AudioServer.get_bus_volume_db(0)]
