# 編集パネルの独立窓と親への統合を二つの解像度で描画して調べる。
# 閉じた窓の再表示、タブからの分離でも同じ台本を編集し続けられることを確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

const DETACH := "ウィンドウを分離"
const INTEGRATE := "ウィンドウを統合"

var _passed := 0
var _failed := 0


# ルートの準備後に実際の編集画面を開く。
func _initialize() -> void:
	_run.call_deferred()


# 一つの字幕を追加して、空の履歴では検出できない初期化も調べる。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = resolution
		await _settle()
		print("独立窓確認 %s" % resolution)
		_check(root.size == resolution, "指定した解像度で表示する")
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
		await _exercise(board)
		board.free()
		await process_frame
	print("独立ウィンドウ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 容器の組み替え後に子の位置と画面描画が揃うまで待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 分離した同じ部品を追跡し、台本と履歴が配置に左右されないことを確かめる。
func _exercise(board: Board) -> void:
	var panels := {}
	for id: String in ["preview", "inspector", "timeline"]:
		var panel := board.find_child("StoryPanel" + id.capitalize(), true, false) as Control
		if not _check(panel != null and panel.get_window() == root, id + " が親にある"):
			return
		panels[id] = panel
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	_check(board.selected == 0 and original.tracks.size() == 1 and history.position == 1,
		"字幕一つが選択され、履歴に残る")
	await _action(board, "preview", "ウィンドウを閉じる")
	_check(not panels.preview.is_visible_in_tree() and _shown(panels.timeline), "親内で閉じた下見の場所を時間軸が使える")
	await _restore(board)
	_check(_shown(panels.preview) and panels.preview.get_window() == root, "親内で閉じた下見を親内に戻す")
	await _preview_window(board, panels.preview)
	for id: String in panels:
		await _action(board, id, DETACH)
	for id: String in panels:
		_detached(board, id, panels[id])
	await _check_ruler(board)
	_check(board.selected == 0 and board.shot == original and board.get_edit_history() == history,
		"三枚を同時に分離しても選択、台本、履歴が変わらない")
	for id: String in panels:
		await _action(board, id, INTEGRATE)
	for id: String in panels:
		var panel: Control = panels[id]
		_check(panel.get_window() == root and _shown(panel), id + " を親へ戻せる")
	await _from_tab(board, panels.preview, panels.inspector)
	_check(board.selected == 0 and board.shot == original and board.get_edit_history() == history,
		"再統合でも選択、台本、履歴が変わらない")
	_check(board.undo_edit() and board.shot.tracks.is_empty(), "一度の取り消しで字幕が消える")
	_check(board.redo_edit() and board.shot == original, "一度のやり直しで台本を復元できる")


# 実際の別窓で移動、寸法変更、右クリック、親との連動、閉じる操作を試す。
func _preview_window(board: Board, preview: Control) -> void:
	await _action(board, "preview", DETACH)
	var win := _detached(board, "preview", preview)
	if not win:
		return
	var target := Vector2i(800, 450) if win.size != Vector2i(800, 450) else Vector2i(720, 405)
	var point := DisplayServer.screen_get_usable_rect(win.current_screen).position + Vector2i(80, 96)
	if win.position == point:
		point.x += 32
	win.size = target
	win.position = point
	await _settle()
	_check(win.position == point and win.size == target, "独立窓を移動して大きさを変えられる")
	_check(_shown(preview) and preview.size.is_equal_approx(win.get_visible_rect().size),
		"変更後の窓に下見が収まる")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty() and root.size == Vector2i(1920, 1080):
		var picture := win.get_texture().get_image()
		_check(picture != null and not picture.is_empty() and picture.save_png(capture) == OK,
			"独立窓の下見を保存する")
	var received := []
	board._panel_layout.files_received.connect(func(paths: PackedStringArray): received.append(paths))
	win.files_dropped.emit(PackedStringArray())
	_check(received.size() == 1, "分離先のドロップ通知が親に一度だけ届く")
	_right_click(win, preview)
	var menu := win.find_child("StoryPanelMenu", true, false) as PopupMenu
	if _check(menu != null and menu.visible, "独立窓の右クリックでその窓にメニューが開く"):
		var placement := _submenu(menu, "ウィンドウ配置")
		_check(placement != null and _index(placement, INTEGRATE) >= 0, "統合の入口がある")
		menu.hide()
	await _settle()
	board.hide()
	await _settle()
	_check(not win.visible, "親の非表示に連動する")
	board.show()
	await _settle()
	_check(win.visible and _shown(preview), "親の再表示に連動する")
	win.close_requested.emit()
	await _settle()
	_check(not win.visible, "窓の閉じる操作で非表示になる")
	win.files_dropped.emit(PackedStringArray())
	_check(received.size() == 1, "閉じた後のドロップ通知は取り込まない")
	board.hide()
	await _settle()
	board.show()
	await _settle()
	_check(not win.visible, "閉じた窓は親を開き直しても隠れている")
	await _restore(board)
	_detached(board, "preview", preview)
	_check(win.position == point and win.size == target, "再表示しても位置と寸法を保つ")
	await _action(board, "preview", "ウィンドウを閉じる")
	_check(not win.visible, "配置メニューでも独立窓を閉じられる")
	await _restore(board)
	await _action(board, "preview", INTEGRATE)
	_check(preview.get_window() == root and _shown(preview), "下見を親に統合できる")


# 同じタブにあった二枚が統合後は別々に見えることを確かめる。
func _from_tab(board: Board, preview: Control, inspector: Control) -> void:
	board._panel_layout.move_panel("inspector", 2)
	await _settle()
	await _action(board, "preview", "ウィンドウのグループを作成")
	await _action(board, "inspector", "[プレビュー編集]", true)
	var tab := board.find_child("StoryTab_preview", true, false) as Control
	if not _check(tab != null and _shown(tab) and _shown(inspector) and not preview.is_visible_in_tree(),
			"設定と下見が同じタブ枠にある"):
		return
	_right_click(root, tab)
	var placement := board.find_child("StoryWindowPlacement", true, false) as PopupMenu
	if not _check(placement != null and placement.visible, "タブから直接配置を開く"):
		return
	_choose(placement, DETACH)
	placement.hide()
	await _settle()
	_detached(board, "preview", preview)
	_check(_shown(inspector) and inspector.get_window() == root, "設定は親に残る")
	await _action(board, "preview", INTEGRATE)
	_check(preview.get_window() == root and _shown(preview) and _shown(inspector)
		and not preview.get_global_rect().intersects(inspector.get_global_rect())
		and board.find_child("StoryTab_preview", true, false) == null,
		"統合した下見は元のタブに入らず別枠で表示される")


# 親の中に埋め込まれた表示ではなく、独立した画面に部品があるか調べる。
func _detached(board: Board, id: String, panel: Control) -> Window:
	var win := board._panel_layout.get_node_or_null("StoryWindow_" + id) as Window
	if not _check(win != null and win.visible and not win.is_embedded() and win.get_window_id() != root.get_window_id()
			and panel.get_window() == win and _shown(panel), id + " が独立窓で見える"):
		return null
	return win


# 部品の属する窓を基準に画面内に収まるか確認する。
func _shown(panel: Control) -> bool:
	return panel.is_visible_in_tree() and panel.get_global_rect().has_area() \
		and panel.get_window().get_visible_rect().grow(1.0).encloses(panel.get_global_rect())


# 表示メニューから閉じた下見を復帰させる。
func _restore(board: Board) -> void:
	var view := board.find_child("StoryPanelView", true, false) as MenuButton
	if not _check(view != null and view.is_visible_in_tree() and view.text == "表示", "表示メニューがある"):
		return
	view.show_popup()
	_choose(view.get_popup(), "プレビュー編集")
	view.get_popup().hide()
	await _settle()


# 各パネルの配置メニューを通して操作する。
func _action(board: Board, id: String, label: String, join_group := false) -> void:
	board._panel_layout.open_menu(id)
	var panel := board.find_child("StoryPanel" + id.capitalize(), true, false) as Control
	var menu := panel.get_window().find_child("StoryPanelMenu", true, false) as PopupMenu
	if not _check(menu != null and menu.visible, id + " のメニューが開く"):
		return
	var placement := _submenu(menu, "ウィンドウ配置")
	if _check(placement != null and placement.name == &"StoryWindowPlacement", "配置メニューがある"):
		if join_group:
			placement = _submenu(placement, "ウィンドウのグループに追加")
		_choose(placement, label)
	menu.hide()
	await _settle()


# 項目番号に依存せず表示名を照合する。
func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


# 実際に親メニューからたどれる子メニューを返す。
func _submenu(menu: PopupMenu, label: String) -> PopupMenu:
	var index := _index(menu, label)
	return menu.get_item_submenu_node(index) if index >= 0 else null


# 有効な項目に限って選択を通知する。
func _choose(menu: PopupMenu, label: String) -> void:
	var index := _index(menu, label) if menu else -1
	if _check(index >= 0 and not menu.is_item_disabled(index), label + " を選べる"):
		menu.id_pressed.emit(menu.get_item_id(index))


# 個々の部品に直接渡さず、窓を通じて部品中央へマウス入力を送る。
func _right_click(win: Window, panel: Control) -> void:
	var point := panel.get_global_transform_with_canvas() * (panel.size * 0.5)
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


# 失敗した条件を示し、残りの検査も続ける。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)
	return ok

# 時間軸を別窓に置いたまま目盛りをドラッグし、同じ台本の再生位置を動かす。
func _check_ruler(board: Board) -> void:
	var line: Control = board._timeline
	var win := line.get_window()
	var start := line.get_global_transform_with_canvas() * Vector2(line.pixel(1.0), 12)
	var finish := line.get_global_transform_with_canvas() * Vector2(line.pixel(2.0), 12)
	var down := InputEventMouseButton.new()
	down.position = start
	down.global_position = start
	down.pressed = true
	down.button_index = MOUSE_BUTTON_LEFT
	win.push_input(down, true)
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.global_position = finish
	motion.relative = finish - start
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	win.push_input(motion, true)
	var up := InputEventMouseButton.new()
	up.position = finish
	up.global_position = finish
	up.button_index = MOUSE_BUTTON_LEFT
	win.push_input(up, true)
	await _settle()
	_check(absf(board.time - 2.0) < 0.01, "分離した時間軸のドラッグで親と同じ再生位置を動かす")
	line.grab_focus()
	var step_event := InputEventKey.new()
	step_event.keycode = KEY_PAGEDOWN
	step_event.pressed = true
	win.push_input(step_event, true)
	await _settle()
	_check(is_equal_approx(board.time, 2.0 + 5.0 / 60), "分離先でPageDownを押すと5コマ進む")
	var marker := win.find_child("StoryMarkerOptions", true, false) as Button
	marker.pressed.emit()
	await _settle()
	var popup := board.find_child("StoryMarkerOptionsPopup", true, false) as PopupPanel
	_check(popup.visible and win.is_ancestor_of(popup), "目印のパネルは時間軸を置いた別窓に開く")
	popup.hide()
	await _settle()
	win.size = Vector2i(320, 220)
	await _settle()
	await _settle()
	_check(_shown(board.find_child("StoryPanelTimeline", true, false)), "細い独立窓でも時間軸の下端が切れない")
