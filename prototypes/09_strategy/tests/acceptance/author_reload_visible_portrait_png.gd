# #1212: 同じ外部PNGを選び直さず、通常の作者操作だけで下見を更新する。
extends "res://tests/editor_cutscene_object_guide.gd"

const RED_1212 := Color("cb3438")
const BLUE_1212 := Color("238ad8")
const GREEN_1212 := Color("36ad72")
const OTHER_1212 := Color("be8322")
const AUX_1212 := "補助操作バーを表示"
const RELOAD_1212 := "StoryReloadPortraitPng"
const STATUS_1212 := "StoryReloadPortraitPngStatus"
var _edited_1212: Array[int] = []


func _wait1212() -> void:
	for frame in range(5):
		await process_frame


func _find_text_1212(parent: Node, kind: String, text: String, suffix := false) -> BaseButton:
	for node: Node in parent.find_children("*", kind, true, false):
		var button := node as Button
		if button != null and (button.text.ends_with(text) if suffix else button.text == text):
			return button
	return null


func _left1212(button: BaseButton, scroller: ScrollContainer = null) -> Dictionary:
	if button == null or not button.is_visible_in_tree() or button.disabled or button.get_viewport() != root:
		return {"hold": "button absent, hidden, disabled or in a different viewport"}
	if scroller != null:
		scroller.ensure_control_visible(button)
		await _wait1212()
	var control_area := button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
	var shown := control_area.intersection(root.get_visible_rect())
	if scroller != null:
		shown = shown.intersection(scroller.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, scroller.size))
	if not shown.has_area():
		return {"hold": "button has no visible area", "name": String(button.name), "rect": str(control_area)}
	var click := shown.get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = click
	motion.global_position = click
	root.push_input(motion, true)
	var hovered: Control = root.gui_get_hovered_control()
	var hover_path: String = str(hovered.get_path()) if is_instance_valid(hovered) else ""
	var same_hit: bool = hovered == button
	var events: Array[bool] = []
	var presses: Array[int] = []
	var observe := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			events.append(event.pressed)
	var on_pressed := func() -> void: presses.append(1)
	button.gui_input.connect(observe)
	button.pressed.connect(on_pressed)
	_click(click)
	await _wait1212()
	if is_instance_valid(button):
		button.gui_input.disconnect(observe)
		button.pressed.disconnect(on_pressed)
	return {"events": events, "pressed": presses, "hover": hover_path,
		"viewport_rect": str(shown), "same_hit": same_hit}


func _enter1212() -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = down
		root.push_input(event, true)


func _open_author_materials1212() -> Dictionary:
	var board_menu := _work.get_node_or_null(^"StoryMainMenu")
	if board_menu == null:
		return {"hold": "ordinary author menu not started"}
	var button := _find_text_1212(board_menu, "MenuButton", "その他") as MenuButton
	var opener := await _left1212(button)
	if button == null or true not in opener.get("events", []) or opener.get("pressed") != [1]:
		return {"hold": "author auxiliary menu input", "open": opener}
	var menu := button.get_popup()
	if not menu.visible or not menu.is_embedded():
		return {"hold": "regular auxiliary popup not visible", "open": opener}
	var index := -1
	for i in menu.item_count:
		if menu.get_item_text(i) == AUX_1212:
			index = i
	if index < 0 or menu.is_item_disabled(index):
		return {"hold": "ordinary auxiliary item missing"}
	if Window.get_focused_window() != menu:
		menu.grab_focus()
		await _wait1212()
	if Window.get_focused_window() != menu:
		return {"hold": "root did not give the ordinary popup keyboard focus"}
	var chosen: Array[int] = []
	var inputs: Array[bool] = []
	menu.index_pressed.connect(func(i: int) -> void: chosen.append(i), CONNECT_ONE_SHOT)
	var observe := func(event: InputEvent) -> void:
		if event is InputEventKey and event.keycode == KEY_ENTER:
			inputs.append(event.pressed)
	menu.window_input.connect(observe)
	menu.set_focused_item(index)
	if menu.get_focused_item() != index:
		return {"hold": "the exact auxiliary item did not become focused"}
	_enter1212()
	await _wait1212()
	menu.window_input.disconnect(observe)
	if chosen != [index] or true not in inputs or menu.visible or not _work._transport_bar.visible:
		return {"hold": "normal auxiliary selection not accepted", "chosen": chosen, "input": inputs}
	var panel: ScrollContainer = _work._inspector.contents
	var author_choice := _find_text_1212(_work._fields, "Button", "素材と時間", true)
	var settings := await _left1212(author_choice, panel)
	if settings.get("events") != [true, false] or settings.get("pressed") != [1] or not _work._settings_open:
		return {"hold": "the ordinary material disclosure did not open", "click": settings}
	var choose_asset := _find_text_1212(_work._fields, "Button", "素材を選ぶ…")
	if choose_asset == null or not choose_asset.is_visible_in_tree():
		return {"hold": "existing author material picker must be visible"}
	return {"normal_picker": true, "aux_index": index}


func _rewrite1212(path: String, color: Color, dims: Vector2i) -> bool:
	var image := Image.create_empty(dims.x, dims.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png(path) == OK


func _texture1212(canvas: Control, path: String) -> Dictionary:
	var texture: Texture2D = canvas.call("_texture", path)
	if texture == null:
		return {}
	var image := texture.get_image()
	if image == null or image.is_empty():
		return {}
	return {"id": texture.get_instance_id(), "size": image.get_size(), "color": image.get_pixel(0, 0).to_html(false)}


func _state1212(canvas: Control) -> Dictionary:
	var view: Transform2D = canvas.call("_stage_view")
	var streams: Dictionary = canvas.get("_sounds")
	var before_play: Dictionary = canvas.get("_playing")
	return {"model": _shot.duplicate(true), "history": _work.get_edit_history().duplicate(true),
		"dirty": _work.is_edit_dirty(), "id": _selected_id(), "time": _work.time,
		"view": view, "timeline_x": _work._timeline._view_start, "timeline_zoom": _work._timeline.scale_level(),
		"timeline_y": _work._timeline_scroll.scroll_vertical, "sounds": streams.duplicate(),
		"audio_running": before_play.duplicate(), "playing": _work._playing, "edited": _edited_1212.size()}


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		await _finish1212(3, {"hold": "this isolated author fixture needs Dummy audio"})
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var folder := OS.get_temp_dir().path_join("dot1-reload-png-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not ProjectSettings.localize_path(folder).is_absolute_path() \
			or ProjectSettings.localize_path(folder).contains("://"):
		await _finish1212(3, {"hold": "cannot create an independent external fixture"})
		return
	var main := _portrait(folder, FRONT, RED_1212, Vector2(805.0, 720.0))
	var neighbor := _portrait(folder, REAR, OTHER_1212, Vector2(1115.0, 750.0))
	var path: String = main.source
	var other: String = neighbor.source
	main.keys = {"x": [[0.0, 805.0, "linear"], [3.0, 825.0, "linear"]]}
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 8000
	var pcm := PackedByteArray()
	pcm.resize(64000)
	pcm.encode_s16(8000, 8192)
	wave.data = pcm
	var clip := folder.path_join("independent.wav")
	if _failed != 0 or wave.save_to_wav(clip) != OK:
		await _finish1212(3, {"hold": "private portrait/WAV fixtures were not created"})
		return
	_shot = {"duration": 4.0, "layer_order": "free", "tracks": [neighbor, main,
		{"id": "independent-wav", "kind": "audio", "source": clip, "start": 0.0, "end": 4.0, "properties": {}}]}
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	# 既存の履歴と変更あり印を一件持たせ、空の履歴が紛れても合格にしない。
	_work.add_short_text()
	_work._settings_open = false
	_work.select_track(_index(FRONT))
	_work.seek(PLAYHEAD)
	await _wait1212()
	var controls := await _open_author_materials1212()
	if controls.has("hold"):
		await _finish1212(3, controls)
		return
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	if _guide == null or not _guide.is_visible_in_tree():
		await _finish1212(3, {"hold": "normal author object border is unavailable"})
		return
	_work.edited.connect(func() -> void: _edited_1212.append(1))
	var canvas: Control = _work.get("_canvas")
	var a := _texture1212(canvas, path)
	var a_geometry: Rect2 = _item(FRONT).get("source_rect", Rect2())
	var adjacent := _texture1212(canvas, other)
	var audio: AudioStream = canvas.call("_audio_source_stream", clip)
	var original := _state1212(canvas)
	if a.get("color") != RED_1212.to_html(false) or adjacent.get("color") != OTHER_1212.to_html(false) \
			or audio == null or original.sounds.is_empty() or not original.dirty or original.history.position != 1 or original.id != FRONT or a_geometry.size != Vector2(a.get("size", Vector2i.ZERO)):
		await _finish1212(3, {"hold": "initial cached/adjacent portrait or nonempty sound and edit controls"})
		return
	if not _rewrite1212(path, BLUE_1212, Vector2i(81, 75)):
		await _finish1212(3, {"hold": "same-name fixture rewrite failed"})
		return
	var src_blue := FileAccess.get_sha256(path)
	var disk := Image.load_from_file(path)
	if disk == null or disk.is_empty() or disk.get_size() != Vector2i(81, 75) \
			or disk.get_pixel(0, 0).to_html(false) != BLUE_1212.to_html(false):
		await _finish1212(3, {"hold": "independent file decode does not contain the new PNG"})
		return
	var src_other := FileAccess.get_sha256(other)
	var src_audio := FileAccess.get_sha256(clip)
	_work.seek(2.1)
	_work.seek(PLAYHEAD)
	await _wait1212()
	if src_blue.is_empty() or _texture1212(canvas, path) != a or _state1212(canvas) != original:
		await _finish1212(3, {"hold": "the existing seek did not preserve the old cached picture and edit state"})
		return
	var reload := _work.find_child(RELOAD_1212, true, false) as Button
	var status := _work.find_child(STATUS_1212, true, false) as Label
	if reload == null and status == null:
		await _finish1212(1, {"only_missing_reload": true, "closed_loop_cold_cache": true, "state_unchanged": true,
			"texture_color": a.color, "other_color": adjacent.color, "real_viewport_pixels": false})
		return
	if reload == null or status == null:
		await _finish1212(3, {"hold": "part of the author reload controls is missing"})
		return
	var panel: ScrollContainer = _work._inspector.contents
	var b_click := await _left1212(reload, panel)
	var b := _texture1212(canvas, path)
	var b_geometry: Rect2 = _item(FRONT).get("source_rect", Rect2())
	if b_click.get("events") != [true, false] or b_click.get("pressed") != [1] \
			or b.get("color") != BLUE_1212.to_html(false) or b.get("size") != Vector2i(81, 75) \
			or b.get("id") == a.id or b_geometry.size != Vector2(81, 75) or FileAccess.get_sha256(path) != src_blue or _state1212(canvas) != original:
		await _finish1212(3, {"hold": "same-name PNG reload did not replace the selected texture only", "click": b_click,
			"texture": b, "status": status.text})
		return
	var damaged := FileAccess.open(path, FileAccess.WRITE)
	if damaged == null:
		await _finish1212(3, {"hold": "failed to inject the broken private test image"})
		return
	damaged.store_string("not a PNG (private fixture)")
	damaged.close()
	var src_bad := FileAccess.get_sha256(path)
	var reject := await _left1212(reload, panel)
	if reject.get("events") != [true, false] or reject.get("pressed") != [1] \
			or _texture1212(canvas, path) != b or _item(FRONT).get("source_rect") != b_geometry \
			or not status.is_visible_in_tree() or not status.text.contains("開けません") \
			or FileAccess.get_sha256(path) != src_bad or _state1212(canvas) != original:
		await _finish1212(3, {"hold": "broken PNG rejected without keeping exactly the previous cache/state", "click": reject,
			"status": status.text})
		return
	if not _rewrite1212(path, GREEN_1212, Vector2i(60, 67)):
		await _finish1212(3, {"hold": "same-name recovery edit failed"})
		return
	var src_green := FileAccess.get_sha256(path)
	var retry := await _left1212(reload, panel)
	var c := _texture1212(canvas, path)
	var c_geometry: Rect2 = _item(FRONT).get("source_rect", Rect2())
	if retry.get("events") != [true, false] or retry.get("pressed") != [1] \
			or c.get("color") != GREEN_1212.to_html(false) or c.get("size") != Vector2i(60, 67) \
			or c.get("id") == b.id or c_geometry.size != Vector2(60, 67) \
			or _texture1212(canvas, other) != adjacent or _state1212(canvas) != original \
			or FileAccess.get_sha256(path) != src_green or FileAccess.get_sha256(other) != src_other \
			or FileAccess.get_sha256(clip) != src_audio:
		await _finish1212(3, {"hold": "source recovery or independent image/audio/file/edit protection", "click": retry,
			"texture": c, "status": status.text})
		return
	await _finish1212(0, {"only_missing_reload": false, "ordinary_clicks": 3, "loaded_then_rejected_then_recovered": true,
		"state_unchanged": true, "other_image_audio_files_unchanged": true, "before_rgb": a.color, "new_rgb": b.color,
		"recovered_rgb": c.color, "real_viewport_pixels": false})


func _finish1212(status: int, detail: Dictionary) -> void:
	var owner_id: int = _work.get_instance_id() if is_instance_valid(_work) else 0
	if is_instance_valid(_work):
		_work.free()
	await process_frame
	detail.retired = owner_id == 0 or not is_instance_id_valid(owner_id)
	var valid: bool = detail.retired and status in [0, 1]
	print(("RELOAD1212_RESULT " if valid else "RELOAD1212_HOLD ") + JSON.stringify(detail))
	quit(status if valid else 3)
