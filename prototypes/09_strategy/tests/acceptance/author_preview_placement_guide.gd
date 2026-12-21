# 作者の下見で配置の目安と普段の操作を確認する。GPUの線の画素はこの試験の対象外。
extends "res://tests/editor_cutscene_object_guide.gd"

const GameCanvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const CommonOps1201 := preload("res://scripts/strategy/cutscene_common_ops.gd")
const SUBTITLE := "placement-subtitle"
const BUTTON_NAME := "StoryPreviewPlacementGuideToggle"
const GUIDE_NAME := "StoryPreviewPlacementGuide"
const LABEL := "配置の目安"
const INSET := 0.05


func _settle1201() -> void:
	for frame in range(6):
		await process_frame


func _press1201(button: BaseButton) -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled or button.get_viewport() != root:
		return false
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	if button.size.x <= 0.0 or button.size.y <= 0.0 or not root.get_visible_rect().has_point(point):
		return false
	_click(point)
	return true


# Keep the same attempted root point and real click. Observe which stage actually receives it.
func _observe_toggle1201(button: CheckButton, overlay: Control) -> Dictionary:
	var logical_rect: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
	var visible_rect: Rect2 = logical_rect.intersection(root.get_visible_rect())
	var parents: Array[Dictionary] = []
	var ancestor: Node = button.get_parent()
	while ancestor != null and ancestor != root:
		var control := ancestor as Control
		if control != null:
			var parent_rect: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
			if control.clip_contents:
				visible_rect = visible_rect.intersection(parent_rect)
			parents.append({"path": str(control.get_path()), "rect": str(parent_rect),
				"visible_in_tree": control.is_visible_in_tree(), "clip_contents": control.clip_contents})
		ancestor = ancestor.get_parent()
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	var hit: Control = root.gui_get_hovered_control()
	var hover_path := str(hit.get_path()) if is_instance_valid(hit) else ""
	var events: Array[bool] = []
	var presses: Array[int] = []
	var record_input := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			events.append(event.pressed)
	var record_press := func() -> void: presses.append(1)
	button.gui_input.connect(record_input)
	button.pressed.connect(record_press)
	var pressed_before: bool = button.button_pressed
	var overlay_before: bool = overlay.visible
	var attempted: bool = _press1201(button)
	await _settle1201()
	button.gui_input.disconnect(record_input)
	button.pressed.disconnect(record_press)
	var clip := overlay.get_parent() as Control
	return {"attempted": attempted, "point": str(point), "hit": hover_path, "hit_self": hit == button,
		"button_rect": str(logical_rect), "visible_rect": str(visible_rect), "point_in_visible_rect": visible_rect.has_point(point),
		"button_path": str(button.get_path()), "parents": parents, "gui": events, "pressed": presses,
		"button_before": pressed_before, "button_after": button.button_pressed,
		"overlay_before": overlay_before, "overlay_after": overlay.visible, "overlay_in_tree": overlay.is_visible_in_tree(),
		"overlay_parent": str(clip.get_path()) if clip != null else "",
		"overlay_parent_visible": clip != null and clip.is_visible_in_tree(),
		"overlay_parent_rect": str(clip.get_global_rect()) if clip != null else ""}


func _mouse1201(point: Vector2, index: MouseButton, down: bool, control := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_MIDDLE if down and index == MOUSE_BUTTON_MIDDLE else 0
	event.pressed = down
	event.ctrl_pressed = control
	root.push_input(event, true)


func _rects1201(overlay: Control) -> Dictionary:
	var stage: Control = _work.get("_preview_stage")
	var canvas: Control = _work.get("_canvas")
	var clip: Control = stage.get("_clip")
	var view: Transform2D = canvas.call("_stage_view")
	var full := Rect2(view.origin, GameCanvas.FRAME * view.x.x)
	var clip_rect := full.intersection(Rect2(Vector2.ZERO, stage.size))
	if not clip_rect.has_area() or not Rect2(clip.position, clip.size).is_equal_approx(clip_rect) \
			or not canvas.position.is_equal_approx(-clip_rect.position):
		return {"hold": "existing movie surface or clipping geometry changed"}
	var local := Rect2(full.position - clip_rect.position, full.size)
	var inset := Rect2(local.position + local.size * INSET, local.size * (1.0 - 2.0 * INSET))
	if overlay != null:
		if not overlay.has_method("placement_rects") or not overlay.is_visible_in_tree() \
				or overlay.get_parent() != clip or overlay.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				or not clip.clip_contents:
			return {"hold": "guide must be visible in the noninteractive existing clipped surface"}
		var rectangles: Array = overlay.call("placement_rects")
		if rectangles.size() != 2 or not local.is_equal_approx(rectangles[0]) or not inset.is_equal_approx(rectangles[1]):
			return {"hold": "guide did not use the full movie surface and the same projection"}
	return {"full": full, "clip": clip_rect, "inset": inset}


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy" or CommonOps1201.enabled(CommonOps1201.WHEEL):
		await _finish1201(3, {"hold": "requires the isolated default controls and Dummy audio"})
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var folder := ProjectSettings.globalize_path("user://dot1-placement-guide-%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		await _finish1201(3, {"hold": "could not create the private portrait fixture"})
		return
	_shot = _fixture(folder)
	if _failed != 0:
		await _finish1201(3, {"hold": "could not build the inherited portrait fixture"})
		return
	_shot.tracks[0].properties = {"x": 960.0, "y": 540.0, "zoom": 1.0}
	_shot.tracks[0].keys = {"zoom": [[0.0, 1.0, "linear"], [PLAYHEAD, 1.0, "linear"], [2.75, 1.4, "linear"]]}
	_shot.tracks[2].erase("keys")
	_shot.tracks[2].properties.x = 1790.0
	# 一枚絵の立ち絵は X・Y が絵の中央。足元を前と同じ 730 に置くため、絵の高さ72×拡大率3÷2 だけ上げる。
	_shot.tracks[2].properties.y = 730.0 - 72.0 * 3.0 * 0.5
	_shot.tracks.append({"id": SUBTITLE, "kind": "text", "start": 0.0, "end": 4.0, "source": "",
		"properties": {"text": "水門へ", "x": 1750.0, "y": 140.0}})
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work.select_track(_index(SUBTITLE))
	_work.seek(PLAYHEAD)
	await _settle1201()
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	var toggle := _work.find_child(BUTTON_NAME, true, false) as CheckButton
	var owner_stage: Control = _work.get("_preview_stage")
	var owner_clip: Control = owner_stage.get("_clip")
	var overlay := owner_clip.get_node_or_null(NodePath(GUIDE_NAME)) as Control
	var old := toggle == null and overlay == null
	if _guide == null or not _guide.is_visible_in_tree() or _selected_id() != SUBTITLE \
			or ((toggle == null or overlay == null) and not old):
		await _finish1201(3, {"hold": "normal author surface failed or the new controls are incomplete"})
		return
	var original := _shot.duplicate(true)
	var history := _work.get_edit_history().duplicate(true)
	var toggles: Array[bool] = []
	if not old:
		toggle.toggled.connect(func(active: bool) -> void: toggles.append(active))
		if toggle.button_pressed or overlay.visible or toggle.text != LABEL or not toggle.tooltip_text.contains("目安"):
			await _finish1201(3, {"hold": "missing default-off author control"})
			return
		var show_input: Dictionary = await _observe_toggle1201(toggle, overlay)
		show_input["toggled"] = toggles.duplicate()
		print("PLACEMENT1201_TOGGLE_SHOW " + JSON.stringify(show_input))
		if not show_input.attempted or not show_input.hit_self or show_input.gui != [true, false] or show_input.pressed != [1]:
			await _finish1201(3, {"hold": "ordinary input did not fully reach the guide button", "toggle": show_input})
			return
		if not toggle.button_pressed or toggles != [true]:
			await _finish1201(3, {"hold": "the guide button received input but did not toggle on", "toggle": show_input})
			return
		if not overlay.visible or not overlay.is_visible_in_tree():
			await _finish1201(3, {"hold": "the toggled guide is not visible in the author tree", "toggle": show_input})
			return
	var fit_wide := _rects1201(overlay)
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	await _settle1201()
	var fit_narrow := _rects1201(overlay)
	if fit_wide.has("hold") or fit_narrow.has("hold") or fit_wide.full.size == fit_narrow.full.size:
		await _finish1201(3, {"hold": "wide and narrow preview did not preserve distinct fitted frames"})
		return
	var stage: Control = _work.get("_preview_stage")
	var canvas: Control = _work.get("_canvas")
	var middle := stage.get_global_transform_with_canvas() * (stage.size * 0.5)
	_mouse1201(middle, MOUSE_BUTTON_WHEEL_UP, true, true)
	_mouse1201(middle, MOUSE_BUTTON_WHEEL_UP, false, true)
	await _settle1201()
	var zoomed := _rects1201(overlay)
	if zoomed.has("hold") or float(canvas.get("editor_percent")) <= 0.0 or zoomed.full.size.x <= fit_narrow.full.size.x:
		await _finish1201(3, {"hold": "ordinary Ctrl-wheel did not resize the same projected rectangle"})
		return
	# 大きくはみ出す倍率は既存の拡大入口で用意し、中ボタンの入力自体は実際に流す。
	_work._set_preview_percent(200, Vector2.ZERO)
	await _settle1201()
	var before_pan: Dictionary = _rects1201(overlay)
	var before_pan_offset: Vector2 = canvas.call("current_pan")
	_mouse1201(middle, MOUSE_BUTTON_MIDDLE, true)
	var motion := InputEventMouseMotion.new()
	motion.position = middle + Vector2(50.0, 32.0)
	motion.global_position = motion.position
	motion.relative = motion.position - middle
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	root.push_input(motion, true)
	_mouse1201(motion.position, MOUSE_BUTTON_MIDDLE, false)
	await _settle1201()
	var after_pan := _rects1201(overlay)
	var after_pan_offset: Vector2 = canvas.call("current_pan")
	var before_camera: Transform2D = canvas.call("_camera_pose")
	_work.seek(2.75)
	await _settle1201()
	var after_camera: Transform2D = canvas.call("_camera_pose")
	var camera_rects := _rects1201(overlay)
	if before_pan.has("hold") or after_pan.has("hold") or camera_rects.has("hold") \
			or before_pan_offset.is_equal_approx(after_pan_offset) or before_pan.full.position.is_equal_approx(after_pan.full.position) \
			or after_camera.x.length() <= before_camera.x.length() or camera_rects != after_pan \
			or _shot != original or _work.get_edit_history() != history or _selected_id() != SUBTITLE:
		await _finish1201(3, {"hold": "preview pan, camera zoom or passive author state failed"})
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	_work._set_preview_percent(0, Vector2.ZERO)
	_work.seek(PLAYHEAD)
	await _settle1201()
	var item := _item(FRONT)
	if item.is_empty():
		await _finish1201(3, {"hold": "edge portrait absent from the normal author guide"})
		return
	_click(_screen(_center(item)))
	await _settle1201()
	if _selected_id() != FRONT or not _work._band_selection.has(FRONT):
		await _finish1201(3, {"hold": "the edge portrait could not be selected through the guide"})
		return
	var inner_right: float = GameCanvas.FRAME.x * (1.0 - INSET)
	# 選んだ一枚絵の中央は中心座標の点（回転のアンカー）なので、本体は中央から真下へ外した絵の上をつかむ。
	var at := _body(_item(FRONT))
	var x0 := _position(FRONT).x
	var edits := _history()
	_move_drag(at, at + _delta(Vector2(64.0, 8.0)))
	await _settle1201()
	if x0 >= inner_right or _position(FRONT).x <= inner_right or _history() != edits + 1 \
			or not _work.undo_edit() or _shot != original or _history() != edits:
		await _finish1201(3, {"hold": "drag across the inset and its one Undo did not work"})
		return
	await _settle1201()
	var play: Button = _work._preview_row.play
	var stop: Button = _work._preview_row.stop
	var before_play: float = _work.time
	var history_after_drag := _work.get_edit_history().duplicate(true)
	var started := _press1201(play)
	await create_timer(0.09).timeout
	var advances: bool = started and _work._playing and _work.time > before_play
	var stopped := _press1201(stop)
	await _settle1201()
	if not advances or not stopped or _work._playing or not is_equal_approx(_work.time, before_play) \
			or _shot != original or _work.get_edit_history() != history_after_drag:
		await _finish1201(3, {"hold": "ordinary author play or stop failed"})
		return
	if not old:
		if not overlay.is_visible_in_tree() or not _press1201(toggle):
			await _finish1201(3, {"hold": "the guide was lost during preview or could not be turned off"})
			return
		await _settle1201()
		if toggle.button_pressed or toggles != [true, false] or overlay.visible or _shot != original \
				or _work.get_edit_history() != history_after_drag:
			await _finish1201(3, {"hold": "turning off the guide affected editing or did not hide it"})
			return
	var runtime := GameCanvas.new()
	root.add_child(runtime)
	runtime.size = Vector2(480.0, 270.0)
	runtime.present(_shot.duplicate(true))
	runtime.seek(PLAYHEAD, false, {})
	await process_frame
	var presentation: Dictionary = runtime.get("_pose")
	var no_guide: bool = runtime.find_child(GUIDE_NAME, true, false) == null \
		and runtime.find_child(BUTTON_NAME, true, false) == null and not presentation.get("texts", []).is_empty()
	runtime.free()
	if not no_guide:
		await _finish1201(3, {"hold": "normal canvas did not play the subtitle without author controls"})
		return
	await _finish1201(1 if old else 0, {"guide_missing": old, "toggle_events": toggles, "wide_and_narrow": true,
		"lens_and_pan": true, "camera_zoom_keeps_output_rect": true, "selection_drag_and_undo": true,
		"author_play_stop": true, "render_canvas_without_author_controls": true, "shot_saved": false, "physical_pixels": false})


func _finish1201(status: int, info: Dictionary) -> void:
	var owner: int = _work.get_instance_id() if is_instance_valid(_work) else 0
	if is_instance_valid(_work):
		_work.free()
	await process_frame
	info.retired = owner == 0 or not is_instance_id_valid(owner)
	var valid: bool = info.retired and status in [0, 1]
	print(("PLACEMENT1201_RESULT " if valid else "PLACEMENT1201_HOLD ") + JSON.stringify(info))
	quit(status if valid else 3)
