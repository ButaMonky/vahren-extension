# 二つの一覧を実画面に出し、行の入力と下見の連動を確認する。
# 独立窓に移しても同じ帯を編集できることを調べる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


# 指定した行にマウス入力を届ける。
func _click(panel: Control, x: float, row: int) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = panel.get_global_transform_with_canvas() * Vector2(x, 36 + row * 27)
		panel.get_viewport().push_input(event, true)
	await _settle()


# 表示メニューからの開閉と一覧の行を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.add_short_text()
	var objects := board._objects
	var scenes := board._scenes
	var menu := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	_check(not objects.visible and not scenes.visible, "初期配置を維持")
	menu.id_pressed.emit(3)
	menu.id_pressed.emit(4)
	await _settle()
	_check(objects.rows == [0, 1] and scenes.rows == [-1], "一覧の内容")
	print(root.size, root.get_visible_rect(), scenes.get_global_rect(), objects.get_global_rect())
	_check(scenes.position.x + scenes.size.x <= objects.global_position.x and objects.get_global_rect().end.x <= root.size.x, "左右の一覧が画面内")
	await _click(objects, 54, 0)
	_check(board.selected == 0, "行から帯を選択")
	await _click(objects, objects.size.x - 14, 0)
	_check(board._preview_state(board.shot.tracks[0]) == "非表示", "チェックで隠す")
	await _click(objects, objects.size.x - 14, 0)
	_check(board._preview_state(board.shot.tracks[0]).is_empty(), "再表示")
	await _click(objects, objects.size.x - 38, 1)
	_check(board.shot.tracks[1].get("locked", false), "鍵を掛ける")
	await _click(objects, 54, 1)
	_check(board.selected == 0, "鍵の行は選択しない")
	objects._filter(3)
	_check(objects.rows.is_empty() and board.shot.tracks.size() == 2, "表示だけ絞る")
	objects._filter(3)
	board._layer_action(1, 3)
	board._select_band(0, false)
	board._select_band(1, true)
	_check(objects._selected_ids().size() == 2, "複数選択を全行に反映")
	board._select_band(0, false)
	board.select_track(1)
	_check(not objects._selected_ids().has(board.shot.tracks[0].id), "旧選択を操作対象に残さない")
	board._select_band(0, false)
	board._layer_action(1, 3)
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	board._panel_layout._detach("objects")
	await _settle()
	_check(objects.get_window() != root, "別窓に分離")
	await _click(objects, objects.size.x - 38, 1)
	await _click(objects, 54, 1)
	_check(board.selected == 1, "別窓で解錠と選択")
	board._panel_layout._integrate("objects")
	await _settle()
	await _click(objects, objects.size.x - 10, -1)
	_check(not objects.visible and scenes.visible, "見出しで閉じる")
	var child := board._new_track(Board.Cuts.COMPOSITION)
	child.shot = {"duration": 3.0, "tracks": []}
	board._place_new_track(child)
	board._sync_timeline()
	await _settle()
	_check(scenes.rows.size() == 2, "埋め込み場面を表示")
	await _click(scenes, 48, 1)
	_check(board.find_child("StoryCompositionEdit",true,false)==null and board._navigation.parents.size()==1, "一覧から同じ画面で子を開く")
	await _click(scenes,48,0)
	_check(board._navigation.parents.is_empty() and scenes.rows.size()==2, "Rootをクリックして戻る")
	_right_click(root, scenes)
	await _settle()
	var popup := board.find_child("StoryListMenu", true, false) as PopupMenu
	_check(popup != null and popup.get_item_text(0) == "シーンを新規作成" and popup.get_item_text(popup.item_count - 1) == "ウィンドウ配置", "シーン右クリック")
	if popup:
		popup.hide()
	board.free()
	print("一覧 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 見えている行を右クリックする。
func _right_click(win: Window, panel: Control) -> void:
	var point := panel.get_global_transform_with_canvas() * Vector2(42, 36)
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
