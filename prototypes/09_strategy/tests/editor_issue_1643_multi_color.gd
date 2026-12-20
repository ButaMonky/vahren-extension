# 項目名の色設定アイコンから複数の文字色をまとめて編集する。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	for i in 3:
		board.add_short_text()
		var track := board._current()
		track.properties.text = ["夜明け", "港町", "出航"][i]
		track.properties.x = 480 + i * 480
		track.properties.color = ["#ff000080", "#00ffffff", "#ffffffff"][i]
	var before := board.shot.duplicate(true)
	board.edit_shot(before.duplicate(true))
	board.seek(0.4)
	board._select_band(0, false)
	board._select_band(1, true)
	await _settle()
	var panel := board._color_panel
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _open_group(board)
		_check(panel.is_visible_in_tree() and panel.title.text.ends_with("×2"), "設定アイコンで2件")
		_check(board.shot == before, "開いただけでは編集しない")
		var picker := panel.picker
		var point := picker.global_position + picker.palette.position + picker.palette.size * Vector2(0.5, 4.5) / 8
		await _click(point)
		var tracks: Array = board.shot.tracks
		_check(tracks[0].properties.color == "#00ffff80" and tracks[1].properties.color == "#00ffffff", "主対象と同色を選び他方を変更")
		_check(tracks[2].properties.color == "#ffffffff", "未選択は維持")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_check(board.undo_edit() and board.shot == before, "一度で元に戻る")
		await _settle()
		await _open_group(board)
		await _click(picker.global_position + picker.palette.position + picker.palette.size * Vector2(0.5, 2.5) / 8)
		_check(board.shot.tracks[0].properties.color == "#ffff0080" and board.shot.tracks[1].properties.color == "#ffff00ff", "2件のRGB変更")
		_check(board.undo_edit() and board.shot == before, "2件まとめて戻す")
		await _settle()
		await _click(board._property_rows.color.input.get_global_rect().get_center())
		picker.color_changed.emit(Color.BLUE)
		_check(board.shot.tracks[0].properties.color == "#ff000080" and board.shot.tracks[1].properties.color == "#0000ffff", "色見本は単体編集")
		board.undo_edit()
		await _settle()
	await _open_group(board)
	panel.picker.hex_visible = true
	await _settle()
	panel.picker.hex.grab_focus()
	panel.picker.hex.release_focus()
	_check(board.shot == before, "欄を離れただけでは編集しない")
	panel.picker.hex.grab_focus()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = down
		root.push_input(event, true)
	await _settle()
	_check(board.shot.tracks[0].properties.color == "#00ffff80" and board.shot.tracks[1].properties.color == "#00ffffff", "表示中の6桁をそのまま確定しても一括反映（透明度は各帯のまま）")
	_check(board.undo_edit() and board.shot == before, "コードの一括確定を戻す")
	panel.picker.hex_visible = false
	await _settle()
	await _open_group(board)
	await _click(panel.dropper.get_global_rect().get_center())
	var green := panel.picker.global_position + panel.picker.palette.position + panel.picker.palette.size * Vector2(0.5, 3.5) / 8
	await _click(green)
	_check(board.shot.tracks[0].properties.color == "#00ff0080" and board.shot.tracks[1].properties.color == "#00ff00ff", "スポイトで複数変更")
	_check(board.undo_edit() and board.shot == before, "採色をまとめて戻す")
	await _settle()
	var caption: Button = board._property_rows.color.caption
	_check(not caption.key.get_global_rect().intersects(caption.color_icon.get_global_rect()), "時計と色設定が重ならない")
	await _click(caption.key.get_global_rect().get_center())
	_check(board._current().get("keys", {}).has("color"), "時計で色キーを追加")
	var keyed := before.duplicate(true)
	keyed.tracks[0].keys = {"color": [[0.0, "#000000ff"], [1.0, "#ffffffff"]]}
	board.edit_shot(keyed)
	board._select_band(0, false)
	board._select_band(1, true)
	board.seek(0.5)
	await _settle()
	await _open_group(board)
	_check(panel.source == null, "片方がキー間なら一括編集しない")
	board.seek(1.0)
	await _open_group(board)
	panel.picker.color_changed.emit(Color.RED)
	_check(board.shot.tracks[0].keys.color[1][1] == "#ff0000ff" and board.shot.tracks[0].keys.color[0][1] == "#000000ff" and board.shot.tracks[1].properties.color == "#ff0000ff", "現在キーと固定の色")
	var snapshot := board.shot.duplicate(true)
	board.seek(0.0)
	panel.picker.color_changed.emit(Color.GREEN)
	_check(board.shot == snapshot, "時刻変更後の誤編集を防ぐ")
	await _check_group_lock_color(board)
	board.free()
	print("複数色 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(int(failed > 0))


func _open_group(board: Board) -> void:
	var icon: Button = board._property_rows.color.caption.color_icon
	await _click(icon.get_global_rect().get_center())
	await _settle()


# 同じ組の別の帯に付いた鍵も、一括の色変更を止める。
func _check_group_lock_color(board: Board) -> void:
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		for mode: String in ["prelocked", "late", "protected_current", "unlocked"]:
			await _group_color_lock_case(board, "%s %s" % [extent, mode], mode)


func _group_color_lock_case(board: Board, title: String, mode: String) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "kind": "text", "layer": 1, "start": 0.0, "end": 5.0, "band_group": "pair",
			"properties": {"text": "A", "color": "#ff000080", "x": 540.0, "y": 450.0}},
		{"id": "b", "kind": "text", "layer": 2, "start": 0.0, "end": 5.0,
			"properties": {"text": "B", "color": "#00ff0040", "x": 720.0, "y": 450.0}},
		{"id": "mate", "kind": "frame_clip", "layer": 3, "start": 0.0, "end": 5.0, "band_group": "pair",
			"figure": {"type": "四角形", "rounded": false}}]})
	board.seek(0.4)
	board._panel_layout._set_open("objects", true)
	board._panel_layout._set_open("inspector", true)
	board._panel_layout._set_open("color", true)
	await _settle()
	if mode != "late":
		if not await _color_lock_object_click(board, 2, false, true):
			return
		if mode == "unlocked" and not await _color_lock_object_click(board, 2, false, true):
			return
	var prior_lock := mode not in ["late", "unlocked"]
	_check(board.shot.tracks[2].get("locked", false) == prior_lock
		and not board.shot.tracks[0].get("locked", false)
		and board._can_edit_target(board.shot.tracks[0]) != prior_lock, title + " 同組別帯の鍵で元帯の編集可否を設定")
	var a_first := mode != "protected_current"
	if not await _color_lock_object_click(board, 0 if a_first else 1, false, false):
		return
	if not await _color_lock_object_click(board, 1 if a_first else 0, true, false):
		return
	_check(board.selected == (1 if a_first else 0) and board._band_selection.has("a")
		and board._band_selection.has("b"), title + " 実一覧で2帯を選択")
	var caption: Control = board._property_rows.get("color", {}).get("caption") as Control
	var icon: Button = caption.get("color_icon") as Button if is_instance_valid(caption) else null
	_check(is_instance_valid(icon) and icon.is_visible_in_tree(), title + " 既存色アイコン")
	if not is_instance_valid(icon) or not icon.is_visible_in_tree():
		return
	var scroll: ScrollContainer = board._inspector.contents
	scroll.ensure_control_visible(icon)
	await _settle()
	var fired := [0]
	icon.pressed.connect(func(): fired[0] += 1)
	await _color_lock_click(icon.get_global_transform_with_canvas() * (icon.size * 0.5))
	_check(fired[0] == 1, title + " 色アイコンの通常押下")
	var panel: Control = board._color_panel
	if mode == "protected_current":
		_check(not is_instance_valid(panel.source) and panel._color_group.is_empty(),
			title + " 施錠された現在帯から色を開かない")
		return
	_check(is_instance_valid(panel.source) and panel.is_visible_in_tree(), title + " 実色設定")
	if not is_instance_valid(panel.source) or not panel.is_visible_in_tree():
		return
	if mode == "late":
		_check(panel._color_group.has("a") and panel._color_group.has("b"), title + " 開始時の2帯")
		if not await _color_lock_object_click(board, 2, false, true):
			return
		_check(board.shot.tracks[2].get("locked", false) and not board._can_edit_target(board.shot.tracks[0])
			and is_instance_valid(panel.source) and not panel._color_group.is_empty(),
			title + " 開いたまま同組相手だけが施錠")
		if not is_instance_valid(panel.source):
			return
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var picker: Control = panel.picker
	var area: Rect2 = picker.palette
	var at := picker.get_global_transform_with_canvas() * (area.position + area.size * Vector2(0.5, 2.5) / 8.0)
	_check(area.has_area() and root.get_visible_rect().has_point(at) and picker._cell(0, 2).to_html(false) == "ffff00",
		title + " 既存の黄色マスと実座標")
	if not area.has_area() or not root.get_visible_rect().has_point(at):
		return
	await _color_lock_click(at)
	var expected := before.duplicate(true)
	if mode != "late":
		expected.tracks[1].properties.color = "#ffff0040"
		if mode == "unlocked":
			expected.tracks[0].properties.color = "#ffff0080"
	_check(board.shot == expected and board.get_edit_history().position == history + int(mode != "late"),
		title + " 施錠帯のデータ・各alpha・別帯・確定履歴を保持")
	if mode == "late":
		_check(not is_instance_valid(panel.source), title + " 古い一括編集状態を閉じる")
	elif board.get_edit_history().position == history + 1:
		_check(board.undo_edit() and board.shot == before and board.get_edit_history().position == history,
			title + " 変更だけを1回で戻す")
	await _settle()


func _color_lock_object_click(board: Board, index: int, ctrl: bool, lock: bool) -> bool:
	var list: Control = board._objects
	var row := int(list.rows.find(index))
	var local := Vector2(float(list._width()) - 38.0 if lock else 27.0,
		float(list._row_top()) + (row + 0.5 - list._scroll.value) * list.LIST_ROW)
	var supported: bool = list.is_visible_in_tree() and list.get_viewport() == root and row >= 0 \
		and Rect2(Vector2.ZERO, list.size).has_point(local) and list._row_at(local) == row
	_check(supported, "実一覧の対象行と座標")
	if supported:
		await _color_lock_click(list.get_global_transform_with_canvas() * local, ctrl)
	return supported


func _color_lock_click(point: Vector2, ctrl := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		event.ctrl_pressed = ctrl
		root.push_input(event, true)
	await _settle()
