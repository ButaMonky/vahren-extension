# 設定見出しの左3個を実寸で押し、編集メニューの状態と比べる。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	var panel := board._inspector
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	await _settle()
	var menu_bar := board.find_child("StoryMainMenu", true, false)
	var menu := (menu_bar.get_child(1) as MenuButton).get_popup()
	var camera := menu.get_item_index(41231)
	var clip := menu.get_item_index(41230)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var before := board.shot.duplicate(true)
		var origin := panel.global_position
		_check(panel.title.size == Vector2(296, 24), "実機の見出し寸法")
		_check(panel.switches.camera.button_pressed and panel.switches.link.button_pressed and not panel.switches.light.button_pressed, "初期状態")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path)
		await _click(origin + Vector2(150, 62))
		_check(not panel.switches.camera.button_pressed and not panel.switches.light.button_pressed, "カメラだけ解除")
		await _click(origin + Vector2(172, 62))
		await _click(origin + Vector2(194, 62))
		menu.about_to_popup.emit()
		_check(not panel.switches.camera.button_pressed and not panel.switches.link.button_pressed and panel.switches.light.button_pressed, "実機と同じ位置で切替")
		_check(not menu.is_item_checked(camera) and menu.is_item_checked(clip), "メニューに反映")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-active.png")
		menu.index_pressed.emit(clip)
		menu.index_pressed.emit(camera)
		_check(panel.switches.camera.button_pressed and not panel.switches.light.button_pressed and not panel.switches.link.button_pressed, "逆方向に反映")
		menu.index_pressed.emit(clip)
		_check(panel.switches.light.button_pressed and not panel.switches.camera.button_pressed, "クリッピングでカメラを解除")
		await _click(origin + Vector2(150, 62))
		_check(panel.switches.camera.button_pressed and not panel.switches.light.button_pressed and not panel.switches.link.button_pressed, "カメラでクリッピングを解除、鎖は独立")
		# #1563 O1：切り替えは作品に保存する（鎖を外した状態だけが既定と違う）。
		_check(board.shot != before and board._current().get("heading", {}).get("link") == false, "作品に保存する")
		board.add_short_text()
		await _settle()
		_check(panel.switches.link.button_pressed, "別の帯は初期状態")
		board.select_track(0)
		await _settle()
		_check(not panel.switches.link.button_pressed, "再選択で復元")
		var deleted: String = board._current().id
		board._remove_bands(false)
		await _settle()
		_check(not board._heading_flags.has(deleted) and board.shot.tracks.size() == 1, "削除した帯の状態をクリア")
		board.undo_edit()
		board.select_track(0)
		await _settle()
		_check(board._current().id == deleted and not panel.switches.link.button_pressed, "元に戻すと保存した切り替えも戻る")
		await _click(panel.global_position + Vector2(172, 62))
		_check(panel.switches.link.button_pressed and not board._current().has("heading"), "押し直すと既定に戻す")
		await _camera_lock(board, menu, camera)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
	board.select_track(-1)
	menu.about_to_popup.emit()
	_check(menu.is_item_disabled(camera) and menu.is_item_disabled(clip), "未選択")
	board.free()
	print("設定切替 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 設定対象Aを変えずに、同組Bと別組Cの段の鍵を切り替える。
func _camera_lock(board: Board, menu: PopupMenu, index: int) -> void:
	var tracks := []
	for i in 4:
		var id: String = ["a", "b", "c", "d"][i]
		tracks.append({"id": id, "kind": "text", "layer": i + 1, "band_group": "ab" if i < 2 else "cd",
			"start": 0.0, "end": 5.0, "properties": {"text": id}})
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": tracks})
	board.seek(1.25)
	await _settle()
	var panel := board._inspector
	_camera_state(board, menu, index, false, "全員解錠")
	_layer_lock(board, 2)
	_camera_state(board, menu, index, false, "別組のCを施錠")
	var before := board.shot.duplicate(true)
	await _click(panel.switches.camera.get_global_rect().get_center())
	_check(board.shot.tracks[0].get("heading", {}).get("camera") == false and board.shot.tracks.slice(1) == before.tracks.slice(1), "別組の鍵はAのカメラを妨げない")
	_check(board.undo_edit() and board.shot == before, "カメラだけを元に戻す")
	_layer_lock(board, 1)
	_camera_state(board, menu, index, true, "同組のBを施錠")
	_check(board.undo_edit() and board.shot == before, "Bの施錠を元に戻す")
	_camera_state(board, menu, index, false, "施錠を取り消した直後")
	_check(board.redo_edit() and board.shot.tracks[1].locked, "Bを再施錠")
	_camera_state(board, menu, index, true, "施錠をやり直した直後")
	_layer_lock(board, 1)
	_camera_state(board, menu, index, false, "Bを解錠")
	_check(board.undo_edit() and board.shot.tracks[1].locked, "Bの解錠を取り消す")
	_camera_state(board, menu, index, true, "解錠を取り消した直後")
	_check(board.redo_edit() and not board.shot.tracks[1].locked, "Bの解錠をやり直す")
	_camera_state(board, menu, index, false, "解錠をやり直した直後")
	_check(board.undo_edit() and board.can_redo_edit(), "再び施錠中で解錠をやり直せる")
	board.mark_edit_saved()
	await _settle()
	before = board.shot.duplicate(true)
	var history := board.get_edit_history()
	await _click(panel.switches.camera.get_global_rect().get_center())
	_check(board.shot == before and board.get_edit_history() == history and not board.is_edit_dirty(), "施錠中の押下で作品と履歴を変えない")
	# 見た目の無効化だけに依存せず、押下信号が遅れても編集しない。
	panel.switches.camera.pressed.emit()
	_check(board.shot == before and board.get_edit_history() == history and not board.is_edit_dirty(), "施錠中の信号でやり直しを失わない")
	var previous: Button = panel.switches.camera
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "kind": "text", "layer": 1, "start": 0.0, "end": 5.0, "properties": {"text": "別の場面"}}]})
	before = board.shot.duplicate(true)
	history = board.get_edit_history()
	previous.pressed.emit()
	_check(board.selected == 0 and board.shot == before and board.get_edit_history() == history, "前の見出しの信号で別の場面の同じIDを変更しない")


# 段名メニューに登録された操作を使う。
func _layer_lock(board: Board, row: int) -> void:
	var popup := preload("res://scripts/strategy/cutscene_layer_menu.gd").build(board, row, row + 1)
	_check(popup.get_item_text(0) == "レイヤーのロック" and not popup.is_item_disabled(0), "段名の鍵を操作できる")
	popup.index_pressed.emit(0)
	popup.free()


# 再生時刻と選択を維持し、編集メニューと設定欄が同じ可否を示す。
func _camera_state(board: Board, menu: PopupMenu, index: int, disabled: bool, label: String) -> void:
	menu.about_to_popup.emit()
	var button: Button = board._inspector.switches.camera
	_check(board.selected == 0 and board.time == 1.25 and menu.is_item_disabled(index) == disabled, label + "：編集の対象と可否")
	_check(button.disabled == disabled and button.button_pressed, label + "：設定の可否と値")
