# 演出の複数選択と時間編集を、三種の帯と保存・再読込で確認する。
extends "res://tests/check_story_editor.gd"

const Handles := [0.21, 0.08, 0.67, 0.94]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var workshop := MapEditor.new()
	workshop.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(workshop)
	await process_frame
	workshop._open_events()
	var editor: Control = workshop.get_child(workshop.get_child_count() - 1)
	var panel = editor._shot
	var shot: Dictionary = panel.shot
	shot.duration = 5.0
	shot.tracks[1].keys.x = [[0.2, 720, "curve", Handles.duplicate()], [0.7, 925]]
	shot.tracks[4].start = 0.1
	shot.tracks[4].keys.volume = [[0.2, 0.35, "linear"], [0.6, 0.65]]
	shot.tracks[5].keys.opacity = [[0.4, 0.25, "step"], [0.8, 0.75, "step"]]
	panel.edit_shot(shot, workshop.doc.data, "intro", "opening")
	var move := panel.find_child("StoryKeyMove", true, false) as Button
	_check(move != null, "演出タイムラインで複数のキーを移動できる")
	if move == null:
		await _finish(workshop)
		return

	# コマ表へ切り替えても、立ち絵、音量、字幕を同じ選択に持つ。
	panel._select_display(1)
	await process_frame
	panel.select_track(1)
	_click_key(panel, "x", 0.2, false)
	panel.select_track(4)
	_click_key(panel, "volume", 0.3, true)
	panel._select_display(2)
	panel.select_track(5)
	var item: TreeItem = panel._frame_table.get_root().get_first_child()
	_check(item != null and item.get_metadata(0)[1] == "opacity", "コマ表で字幕のキーを選べる")
	await process_frame
	var table_click := InputEventMouseButton.new()
	table_click.button_index = MOUSE_BUTTON_LEFT
	table_click.pressed = true
	table_click.ctrl_pressed = true
	table_click.position = panel._frame_table.get_global_transform() * panel._frame_table.get_item_area_rect(item, 0).get_center()
	root.push_input(table_click, true)
	table_click.pressed = false
	root.push_input(table_click, true)
	_check(panel._key_selection.size() == 3, "項目とコマ表をまたいで選択を維持")
	panel._select_display(0)
	var shift := panel.find_child("StoryKeyShift", true, false) as SpinBox
	shift.value = 0.1
	move.pressed.emit()
	_check(_times(shot) == [[300, 700], [300, 600], [500, 800]], "異なる帯のキーを同じ量だけ移動")
	_check(shot.tracks[1].keys.x[0].slice(1) == [720, "curve", Handles], "値とベジェの制御点を保つ")
	_check(panel.get_edit_history().position == 1 and panel.undo_edit() and panel.redo_edit(), "移動は一回で取り消し・やり直し")

	var scale_button := panel.find_child("StoryKeyStretch", true, false) as Button
	var scale := panel.find_child("StoryKeyScale", true, false) as SpinBox
	scale.value = 2.0
	scale_button.pressed.emit()
	_check(_times(shot) == [[300, 700], [400, 600], [700, 800]], "最も早いキーを支点として選択だけを二倍に伸ばす")
	var copy := panel.find_child("StoryKeyCopy", true, false) as Button
	var paste := panel.find_child("StoryKeyPaste", true, false) as Button
	panel._timeline.grab_focus()
	_keyboard_shortcut(panel, KEY_C)
	panel.seek(1.0)
	_keyboard_shortcut(panel, KEY_V)
	var expected := [[300, 700, 1000], [400, 600, 1100], [700, 800, 1400]]
	_check(_times(shot) == expected, "貼り付け先で実時刻の間隔を維持")
	var before: Dictionary = shot.duplicate(true)
	var history: int = panel.get_edit_history().position
	paste.pressed.emit()
	_check(shot == before and panel.get_edit_history().position == history and not panel._key_status.text.is_empty(),
		"重複する貼り付けは全体を取り消し、履歴に追加しない")
	panel.seek(1.35)
	_check(is_equal_approx(panel._canvas._pose.texts[0].pose.opacity, 0.75), "字幕の切り替わり前を再生で確認")
	panel.seek(1.45)
	_check(is_equal_approx(panel._canvas._pose.texts[0].pose.opacity, 0.25), "貼り付け後の字幕への切り替わりを確認")
	panel.seek(1.35)
	_check(is_equal_approx(panel._canvas._pose.texts[0].pose.opacity, 0.75), "逆再生位置でも字幕が戻る")
	var file := "user://story-key-tools-%d.json" % Time.get_ticks_usec()
	var doc := MapEditor.Document.new()
	_check(workshop.doc.save(file) == OK and doc.open(file) == OK
		and _times(doc.data.events[0].nodes[0].shot) == expected,
		"保存した作品を開き直し三種のキーを確認")
	DirAccess.remove_absolute(file)
	var text_field := LineEdit.new()
	panel.add_child(text_field)
	text_field.grab_focus()
	panel.seek(2.0)
	_keyboard_shortcut(panel, KEY_V)
	_check(shot == before, "入力欄にフォーカスがある時はキーを貼らない")
	text_field.free()
	panel._select_display(0)
	await process_frame
	_drag_band_range(panel, 0.29, 0.51)
	_check(panel._key_selection.size() == 2 and panel._key_selection.has(["captain", "x", shot.tracks[1].keys.x[0][0]])
		and panel._key_selection.has(["rain", "volume", shot.tracks[4].keys.volume[0][0]]),
		"帯のShiftドラッグで複数の帯から同じ時間範囲を選ぶ")
	history = panel.get_edit_history().position
	before = shot.duplicate(true)
	shift.value = -0.5
	move.pressed.emit()
	_check(shot == before and panel.get_edit_history().position == history and not panel._key_status.text.is_empty(),
		"一つでも帯の外へ出る移動は全件拒否")
	panel._select_display(1)
	panel.select_track(1)
	await process_frame
	_click_key(panel, "x", 0.3, false)
	copy.pressed.emit()
	panel.select_track(4)
	panel.seek(2.1)
	var paste_here := panel.find_child("StoryKeyPasteHere", true, false) as Button
	history = panel.get_edit_history().position
	paste_here.pressed.emit()
	_check(panel.get_edit_history().position == history and not panel._key_status.text.is_empty(),
		"舞台座標を音量へ貼れない")
	panel.select_track(5)
	panel._pick_timeline_key("x", 2.1, false)
	paste_here.pressed.emit()
	_check(shot.tracks[5].keys.x.size() == 1 and shot.tracks[5].keys.x[0].slice(1) == [720, "curve", Handles],
		"同じ単位の字幕の横位置へ明示的に貼れる")

	panel._select_display(0)
	await process_frame
	_click_band(panel, 1, false)
	_click_band(panel, 4, true)
	_click_band(panel, 5, true)
	var stretch_bands := panel.find_child("StoryTrackStretch", true, false) as Button
	_check(stretch_bands != null, "複数の帯を選んで区間を伸縮できる")
	if stretch_bands == null:
		await _finish(workshop)
		return
	scale.value = 1.25
	history = panel.get_edit_history().position
	stretch_bands.pressed.emit()
	_check(_spans(shot) == [[0, 3875], [125, 3875], [0, 3875]]
		and _times(shot) == [[375, 875, 1250], [500, 750, 1375], [875, 1000, 1750]],
		"効果音、立ち絵、字幕の帯と全キーを同じ支点から伸ばす")
	_check(shot.tracks[1].keys.x[0].slice(1) == [720, "curve", Handles]
		and panel.get_edit_history().position == history + 1, "一括伸縮でも補間を保ち、履歴は一回")
	panel.seek(0.375)
	var track: Dictionary = shot.tracks[4]
	_check(absf(panel._canvas._pose.audio[0].offset - 0.25) < 0.000001 and track.source.ends_with("rain_loop.wav"),
		"効果音は元の素材を等速で再生する")
	_check(workshop.doc.save(file) == OK and doc.open(file) == OK
		and _spans(doc.data.events[0].nodes[0].shot) == _spans(shot), "三種の新しい帯の範囲も再読込する")
	DirAccess.remove_absolute(file)

	scale.value = 2.0
	before = shot.duplicate(true)
	history = panel.get_edit_history().position
	stretch_bands.pressed.emit()
	_check(shot == before and panel.get_edit_history().position == history and "長さ" in panel._key_status.text,
		"一つでも演出の終わりを超える帯がある時は全変更を拒否")
	panel.seek(1.3)
	var capture := OS.get_environment("VAHREN_KEY_TOOLS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		scale.value = 1.25
		panel._key_status.hide()
		await process_frame
		panel._timeline_scroll.scroll_vertical = int(panel._timeline_scroll.get_v_scroll_bar().max_value)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "選択した三帯と伸縮操作欄を画面に記録")

	# 伸縮の候補に分割されている帯が一つでもあれば、他の帯にも適用しない。
	var trimmed: Dictionary = panel.Cuts.split_track(shot, 4, 1.0, "rain-tail")
	_check(trimmed.problem.is_empty(), "実際の分割機能で音の続きの帯を作る")
	if trimmed.problem.is_empty():
		panel.edit_shot(trimmed.shot)
		_click_band(panel, 1, false)
		_click_band(panel, 4, true)
		scale.value = 0.75
		before = panel.shot.duplicate(true)
		stretch_bands.pressed.emit()
		_check(panel.shot == before and "分割済み" in panel._key_status.text,
			"分割帯の音の連続性を壊す伸縮を全て拒否")

	await _finish(workshop)


func _click_key(panel, prop: String, at: float, add: bool) -> void:
	var row: int = panel._current_channels().find(prop)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.ctrl_pressed = add
	mouse.position = Vector2(panel._timeline.pixel(at), panel.Timeline.HEADER + row * panel.Timeline.ROW + 11)
	panel._timeline._gui_input(mouse)
	mouse.pressed = false
	panel._timeline._gui_input(mouse)


func _drag_band_range(panel, from: float, to: float) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.shift_pressed = true
	mouse.pressed = true
	mouse.position = Vector2(panel._timeline.pixel(from), panel.Timeline.HEADER + 11)
	panel._timeline._gui_input(mouse)
	mouse.position.x = panel._timeline.pixel(to)
	mouse.pressed = false
	panel._timeline._gui_input(mouse)


func _keyboard_shortcut(panel, code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.ctrl_pressed = true
	event.keycode = code
	panel._unhandled_key_input(event)


func _click_band(panel, index: int, add: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.ctrl_pressed = add
	var track: Dictionary = panel.shot.tracks[index]
	var x: float = 48.0 if add else panel._timeline.pixel((track.start + track.end) * 0.5)
	mouse.position = Vector2(x, panel.Timeline.HEADER + index * panel.Timeline.ROW + 11)
	panel._timeline._gui_input(mouse)
	mouse.pressed = false
	panel._timeline._gui_input(mouse)


func _spans(shot: Dictionary) -> Array:
	var spans := []
	for index: int in [1, 4, 5]:
		var track: Dictionary = shot.tracks[index]
		spans.append([roundi(float(track.start) * 1000.0), roundi(float(track.end) * 1000.0)])
	return spans


func _times(shot: Dictionary) -> Array:
	var result := []
	for field: Array in [[1, "x"], [4, "volume"], [5, "opacity"]]:
		var keys: Array = shot.tracks[field[0]].keys[field[1]]
		result.append(keys.map(func(key: Array) -> int: return roundi(float(key[0]) * 1000.0)))
	return result


func _finish(workshop: Control) -> void:
	workshop.free()
	await process_frame
	print("演出の複数キー　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
