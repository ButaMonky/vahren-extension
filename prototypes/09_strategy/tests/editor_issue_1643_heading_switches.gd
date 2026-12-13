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
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
	board.select_track(-1)
	menu.about_to_popup.emit()
	_check(menu.is_item_disabled(camera) and menu.is_item_disabled(clip), "未選択")
	board.free()
	print("設定切替 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
