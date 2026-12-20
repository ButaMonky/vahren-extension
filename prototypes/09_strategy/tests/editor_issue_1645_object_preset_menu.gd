extends "res://tests/editor_issue_1645_band_menu.gd"

const Cmd := preload("res://scripts/strategy/cutscene_object_preset_menu.gd")


func _presets(parent: PopupMenu) -> PopupMenu:
	parent.set_focused_item(_index(parent, Cmd.COMMAND))
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_RIGHT
	root.push_input(event, true)
	await create_timer(0.35).timeout
	await _settle()
	return _sub(parent, Cmd.COMMAND)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var examples := Cmd.Presets.examples()
	var custom: Dictionary = examples[1].duplicate(true)
	var library := ProjectSettings.globalize_path(Cmd.Presets.DIRECTORY).replace("\\", "/")
	var isolated := path.replace("\\", "/").get_base_dir().get_file().begins_with("blank94-") and library.begins_with(path.replace("\\", "/").get_base_dir() + "/")
	if isolated:
		custom.name = "水辺のしぶき"
		_check(Cmd.Presets.save_new(Cmd.Presets.DIRECTORY, custom).is_empty(), "隔離ライブラリに登録")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "particle", "layer": 1, "start": 0.0, "end": 4.0, "emitter": examples[2].emitter.duplicate(true)},
			{"id": "b", "kind": "particle", "layer": 2, "start": 1.0, "end": 5.0, "emitter": examples[2].emitter.duplicate(true), "keys": {"x": [[0.0, 42.0], [2.0, 70.0]]}},
			{"id": "c", "kind": "text", "layer": 3, "start": 0.0, "end": 3.0, "properties": {"text": "水辺"}}]})
		await _settle()
		board._select_band(0, false)
		board.seek(1.5)
		var original: Dictionary = board.shot.duplicate(true)
		var menu := await _open(board, 2)
		_check(_disabled(menu, Cmd.COMMAND), "字幕への誤適用を防ぐ")
		menu.hide()
		await _settle()
		menu = await _open(board, 1)
		var popup := await _presets(menu)
		if not is_instance_valid(popup):
			_check(false, "右クリックから候補を開く")
			break
		_check(popup.visible and popup.get_item_text(0) == examples[0].name, "見本を表示")
		if isolated:
			_check(popup.is_item_separator(examples.size()) and popup.get_item_text(examples.size()+1) == custom.name, "登録済み候補を区切る")
		popup.position = Vector2i(420, 320)
		popup.set_focused_item(0)
		await _settle()
		if not path.is_empty():
			root.get_texture().get_image().get_region(Rect2i(400, 300, popup.size.x+40, popup.size.y+40)).save_png(path.replace(".png", "-%d.png" % extent.y))
		menu.hide()
		await _settle()
		_check(board.shot == original and board.selected == 0, "閉じても元の選択を維持")
		menu = await _open(board, 1)
		popup = await _presets(menu)
		popup.set_focused_item(0)
		var key := InputEventKey.new()
		key.pressed = true
		key.keycode = KEY_ENTER
		root.push_input(key, true)
		await _settle()
		_check(board.shot.tracks[0] == original.tracks[0] and board.shot.tracks[1].emitter == examples[0].emitter, "Enterで右クリックした帯のみ変更")
		_check(board.shot.tracks[1].keys.x == original.tracks[1].keys.x and board.shot.tracks[1].start == 1.0, "位置と時刻を保持")
		var single: Dictionary = board.shot.duplicate(true)
		board.undo_edit()
		_check(board.shot == original, "一度で戻す")
		board.redo_edit()
		_check(board.shot == single, "やり直し")
		var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		board._ctrl_bands = true
		board._band_selection.assign({"a": true, "c": true})
		edit.about_to_popup.emit()
		_check(_disabled(edit, Cmd.COMMAND), "字幕との混合選択を無効にする")
		board._band_selection.assign({"a": true, "b": true})
		_choose(edit, Cmd.COMMAND)
		await _settle()
		popup = board.find_child("StoryObjectPresets", true, false)
		if not is_instance_valid(popup):
			_check(false, "編集から候補を開く")
			break
		board.shot.tracks[1].locked = true
		await _press(popup, custom.name)
		board.shot.tracks[1].erase("locked")
		_check(board.shot == single, "選択後にロックされた場合は一部も変更しない")
		board._begin_edit_group()
		board.shot.tracks[0].properties = {"x": 73.0}
		board._changed("直前の位置調整")
		var adjusted: Dictionary = board.shot.duplicate(true)
		_choose(edit, Cmd.COMMAND)
		await _settle()
		await _press(board.find_child("StoryObjectPresets", true, false), custom.name)
		_check(board.shot.tracks[0].emitter.seed == custom.emitter.seed and board.shot.tracks[1].emitter.seed == custom.emitter.seed and board.shot.tracks[2] == original.tracks[2], "編集から複数帯へ適用")
		board.undo_edit()
		_check(board.shot == adjusted, "複数帯の適用だけを一度で戻す")
		board.undo_edit()
		_check(board.shot == single, "直前の位置調整は別の履歴")
		board.free()
	print("帯プリセット 成功 %d 失敗 %d 隔離登録 %s" % [passed, failed, isolated])
	quit(int(failed > 0))
