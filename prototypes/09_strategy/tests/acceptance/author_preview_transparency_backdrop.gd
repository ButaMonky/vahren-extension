# #1205: same normal author preview, read pixels in memory, never save a work.
extends "res://tests/acceptance/author_preview_placement_guide.gd"

const TOGGLE_1205 := &"StoryPreviewTransparencyToggle"
const CHECKER_1205 := &"StoryAuthorTransparencyChecker"
const PORTRAIT_1205 := "preview-alpha"
const BORDER_1205 := 0.025

var _game_surface1205: SubViewport
var _game_canvas1205: Control


func _mouse_motion1205(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _button1205(button: BaseButton) -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled or button.get_viewport() != root:
		return false
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	if not root.get_visible_rect().has_point(point):
		return false
	_mouse_motion1205(point)
	var releases: Array[int] = []
	var observer := func() -> void: releases.append(1)
	button.pressed.connect(observer)
	_click(point)
	await _settle1201()
	button.pressed.disconnect(observer)
	return releases == [1]


func _open_list1205() -> bool:
	if _work._scenes.is_visible_in_tree():
		return true
	var menu := _work.find_child("StoryPanelView", true, false) as MenuButton
	if not await _button1205(menu):
		return false
	var popup := menu.get_popup()
	if not popup.visible or not popup.is_embedded() or Window.get_focused_window() != popup:
		return false
	var index := -1
	for item in popup.item_count:
		if popup.get_item_text(item) == "シーンリスト":
			index = item
			break
	if index < 0 or popup.is_item_disabled(index):
		return false
	var accepted: Array[int] = []
	var record := func(id: int) -> void: accepted.append(id)
	var name_id := popup.get_item_id(index)
	popup.id_pressed.connect(record)
	popup.set_focused_item(index)
	_key(KEY_ENTER)
	await _settle1201()
	popup.id_pressed.disconnect(record)
	return accepted == [name_id] and not popup.visible and _work._scenes.is_visible_in_tree()


func _window_pointer1205(owner: Window, point: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = point
	e.global_position = point
	e.button_index = MOUSE_BUTTON_RIGHT
	e.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
	e.pressed = down
	owner.push_input(e, true)


func _window_key1205(owner: Window, key: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		owner.push_input(e, true)


func _menu_item1205(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label and not menu.is_item_disabled(i):
			return i
	return -1


# 既設のプレビュー表示列を右クリックし、通常の配置サブメニューの実IDを受け取る。
func _window_command1205(owner: Window, layout: Control, label: String, expected_id: int) -> bool:
	var button: Button = _work._preview_row.play
	var parent: Node = layout if owner == root else owner
	if button.get_window() != owner or owner.get_viewport() != owner or not owner.gui_embed_subwindows \
			or not button.is_visible_in_tree() or parent.get_node_or_null(^"StoryPanelMenu") != null:
		return false
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	if not owner.get_visible_rect().has_point(point):
		return false
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	owner.push_input(motion, true)
	if owner.gui_get_hovered_control() != button:
		return false
	_window_pointer1205(owner, point, true)
	_window_pointer1205(owner, point, false)
	await _settle1201()
	var menu := parent.get_node_or_null(^"StoryPanelMenu") as PopupMenu
	if menu == null or not menu.visible or not menu.is_embedded() or Window.get_focused_window() != menu:
		return false
	var header := _menu_item1205(menu, "ウィンドウ配置")
	if header < 0:
		return false
	var submenu := menu.get_item_submenu_node(header)
	if submenu == null or submenu.name != &"StoryWindowPlacement":
		return false
	menu.set_focused_item(header)
	_window_key1205(owner, KEY_RIGHT)
	await _settle1201()
	if not is_instance_valid(submenu) or not submenu.visible or not submenu.is_embedded() \
			or Window.get_focused_window() != submenu:
		return false
	var index := _menu_item1205(submenu, label)
	if index < 0 or submenu.get_item_id(index) != expected_id:
		return false
	var observed: Array[int] = []
	var record := func(id: int) -> void: observed.append(id)
	submenu.id_pressed.connect(record)
	submenu.set_focused_item(index)
	_window_key1205(owner, KEY_ENTER)
	await _settle1201()
	if is_instance_valid(submenu) and submenu.id_pressed.is_connected(record):
		submenu.id_pressed.disconnect(record)
	return observed == [expected_id] and not is_instance_valid(menu)


func _detach1205(stage: Control, toggle: CheckButton, checker: Control) -> Dictionary:
	var layout: Control = _work._panel_layout
	var toolbar: Control = _work._preview_row
	var before := _shot.duplicate(true)
	var history: Dictionary = _work.get_edit_history().duplicate(true)
	var time: float = _work.time
	var selection: int = _work.selected
	var views: Dictionary = layout.get("_windows")
	if not views.is_empty() or not checker.is_visible_in_tree() or not toggle.button_pressed \
			or stage.get_window() != root or toolbar.get_window() != root:
		return {"hold": "main preview must be docked, stopped, and actively checkered before reparent"}
	var own_enter: Array[Dictionary] = []
	var observe := func() -> void:
		var win := toolbar.get_window()
		if win != null and win.name == &"StoryWindow_preview":
			own_enter.append({"toggle_hidden": not toggle.visible, "pressed_off": not toggle.button_pressed,
				"checker_off": not checker.visible, "same_window": stage.get_window() == win})
	toolbar.tree_entered.connect(observe)
	print("TRANSPARENCY1205_NATIVE_EXPECT " + JSON.stringify({"pid": OS.get_process_id(), "role": "author_preview", "maximum_children": 1}))
	await _settle1201()
	var detached_input := await _window_command1205(root, layout, "ウィンドウを分離", 102)
	toolbar.tree_entered.disconnect(observe)
	var native := views.get("preview") as Window
	if not detached_input or not is_instance_valid(native) or not native.visible or native.is_embedded() \
			or not native.force_native or native.name != &"StoryWindow_preview" or native.get_parent() != layout \
			or not native.gui_embed_subwindows or native.get_window_id() == root.get_window_id() \
			or stage.get_window() != native or toolbar.get_window() != native or views.size() != 1:
		return {"hold": "actual placement menu did not produce the one owned native preview"}
	if own_enter != [{"toggle_hidden": true, "pressed_off": true, "checker_off": true, "same_window": true}] \
			or toggle.is_visible_in_tree() or toggle.button_pressed or checker.is_visible_in_tree():
		return {"hold": "checked preview must be hidden and off both in native reparent and after settlement", "enter": own_enter}
	print("TRANSPARENCY1205_NATIVE_ACTIVE " + JSON.stringify({"pid": OS.get_process_id(), "role": "author_preview",
		"godot_window_id": native.get_window_id(), "window_name": String(native.name)}))
	var native_id := native.get_instance_id()
	if not await _window_command1205(native, layout, "ウィンドウを統合", 103):
		return {"hold": "actual placement menu in native preview did not integrate"}
	if is_instance_id_valid(native_id) or not views.is_empty() or stage.get_window() != root or toolbar.get_window() != root \
			or not toggle.is_visible_in_tree() or toggle.disabled or toggle.button_pressed or checker.is_visible_in_tree() \
			or _shot != before or _work.get_edit_history() != history or _work.time != time or _work.selected != selection:
		return {"hold": "integration did not retire the exact window and restore the same author data and unchecked control"}
	print("TRANSPARENCY1205_NATIVE_RETIRED " + JSON.stringify({"pid": OS.get_process_id(), "role": "author_preview"}))
	return {"detached_native_window": true, "immediate_off_and_hidden": true, "reintegrated_same_author": true}


func _scene1205(wanted: Dictionary) -> bool:
	var list: Control = _work._scenes
	var rows: Array = list.get("rows")
	var standalone: Dictionary = list.get("_standalone")
	var index := -1
	for i in rows.size():
		var row := int(rows[i])
		if (wanted.is_empty() and row == -2 and not standalone.has(row)) or \
				(not wanted.is_empty() and standalone.has(row) and is_same(standalone[row], wanted)):
			index = i
			break
	if index < 0 or not list.is_visible_in_tree() or list.get_viewport() != root:
		return false
	var scroll: VScrollBar = list.get("_scroll")
	var local := Vector2(45.0, 25.0 + (index + 0.5) * 28.0 - roundf(scroll.value * 28.0))
	if not Rect2(Vector2.ZERO, list.size).has_point(local) or int(list.call("_row_at", local)) != index:
		return false
	var point: Vector2 = list.get_global_transform_with_canvas() * local
	if not root.get_visible_rect().has_point(point):
		return false
	_mouse_motion1205(point)
	_click(point)
	await _settle1201()
	if wanted.is_empty():
		return _work._navigation.parents.is_empty()
	_shot = _work.shot
	return is_same(_work._navigation.current_scene(_work), wanted) and is_same(_shot, wanted.shot)


func _pixels1205(stage: Control, canvas: Control) -> Dictionary:
	await _settle1201()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		return {}
	var clip: Control = stage.get("_clip")
	var out: Array[Color] = []
	var expected: Array[Color] = []
	var counters: Array[int] = [0, 0, 0]
	var half_dark_max := -1.0
	var half_light_min := 2.0
	var canvas_to_root: Transform2D = canvas.get_global_transform_with_canvas() * canvas.call("_stage_view")
	var clip_to_root: Transform2D = clip.get_global_transform_with_canvas()
	for stripe in range(3):
		for x in range(16, 120, 4):
			var point: Vector2 = canvas_to_root * Vector2(960.0 - 210.0 + 140.0 * stripe + x, 620.0)
			var clip_point: Vector2 = clip_to_root.affine_inverse() * point
			var rect := Rect2(Vector2.ZERO, clip.size)
			var inset := Vector2(fposmod(clip_point.x, 12.0), fposmod(clip_point.y, 12.0))
			if not rect.has_point(clip_point) or inset.x < 1.5 or inset.x > 10.5 or inset.y < 1.5 or inset.y > 10.5:
				continue
			var coord := Vector2i(root.get_final_transform() * point)
			if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(coord):
				return {}
			var palette := (floori(clip_point.x / 12.0) + floori(clip_point.y / 12.0)) % 2
			var square := Color("#414a58") if palette == 0 else Color("#313844")
			var weight := 1.0 if stripe == 0 else (127.0 / 255.0 if stripe == 1 else 0.0)
			var pixel := image.get_pixelv(coord)
			out.append(pixel)
			if stripe == 1:
				if palette == 0:
					half_light_min = minf(half_light_min, pixel.b)
				else:
					half_dark_max = maxf(half_dark_max, pixel.b)
			expected.append(Color(square.r * weight, square.g * weight, square.b * weight))
			counters[stripe] |= 1 << palette
	return {"colors": out, "on": expected, "counters": counters,
		"half_palette_separation": half_light_min - half_dark_max if counters[1] == 3 else -1.0}


func _uniform1205(sample: Dictionary, colors: Array[Color]) -> bool:
	return not sample.is_empty() and sample.counters == [3, 3, 3] \
		and sample.colors.size() > 6 and _close1205(sample.colors, colors)


func _close1205(a: Array[Color], b: Array[Color]) -> bool:
	if a.size() != b.size() or a.is_empty():
		return false
	for i in a.size():
		if maxf(absf(a[i].r - b[i].r), maxf(absf(a[i].g - b[i].g), absf(a[i].b - b[i].b))) >= BORDER_1205:
			return false
	return true


func _filled1205(sample: Dictionary, color: Color) -> Array[Color]:
	var result: Array[Color] = []
	result.resize(sample.get("colors", []).size())
	result.fill(color)
	return result


func _game1205() -> PackedByteArray:
	await _settle1201()
	await RenderingServer.frame_post_draw
	var image := _game_surface1205.get_texture().get_image()
	return image.get_data() if image != null and not image.is_empty() else PackedByteArray()


func _done1205(status: int, result: Dictionary) -> void:
	var board_id := _work.get_instance_id() if is_instance_valid(_work) else 0
	var game_id := _game_surface1205.get_instance_id() if is_instance_valid(_game_surface1205) else 0
	if is_instance_valid(_game_surface1205):
		_game_surface1205.free()
	if is_instance_valid(_work):
		_work.free()
	await process_frame
	result.retired = not is_instance_id_valid(board_id) and not is_instance_id_valid(game_id)
	var accepted: bool = result.retired and status in [0, 1]
	print(("TRANSPARENCY1205_RESULT " if accepted else "TRANSPARENCY1205_HOLD ") + JSON.stringify(result))
	quit(status if accepted else 3)


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy" or DisplayServer.get_name() != "Windows" \
			or "--1205-owned-native-preview" not in OS.get_cmdline_user_args():
		await _done1205(3, {"hold": "needs external approval for the owned Windows preview child, a real rendering fence, and Dummy audio"})
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var folder := ProjectSettings.globalize_path("user://dot1-preview-alpha-%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		await _done1205(3, {"hold": "private synthetic fixture directory"})
		return
	var file := folder.path_join("transparent-half-opaque.png")
	var blue_file := folder.path_join("real-background.png")
	var rgba := Image.create_empty(420, 140, false, Image.FORMAT_RGBA8)
	rgba.fill(Color.TRANSPARENT)
	rgba.fill_rect(Rect2i(140, 0, 140, 140), Color(0, 0, 0, 128.0 / 255.0))
	rgba.fill_rect(Rect2i(280, 0, 140, 140), Color.BLACK)
	var fill := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	fill.fill(Color("#2478ad"))
	if rgba.save_png(file) != OK or fill.save_png(blue_file) != OK:
		await _done1205(3, {"hold": "private synthetic PNG input"})
		return
	var art := {"id": PORTRAIT_1205, "kind": "portrait", "source": file, "layer": 2, "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 690.0, "scale": 1.0}}
	var background := {"id": "real-background", "kind": "background", "source": blue_file, "layer": 1,
		"start": 0.0, "end": 4.0, "properties": {}}
	var unsupported := art.duplicate(true)
	unsupported["blend"] = "multiply"
	var first := {"id": "independent-alpha", "shot": {"scene_name": "透過", "duration": 4.0, "layer_order": "free",
		"tracks": [art]}}
	var second := {"id": "independent-background", "shot": {"scene_name": "実背景", "duration": 4.0,
		"layer_order": "free", "tracks": [background.duplicate(true)]}}
	var third := {"id": "unsupported-alpha", "shot": {"scene_name": "非通常合成", "duration": 4.0,
		"layer_order": "free", "tracks": [background.duplicate(true), unsupported]}}
	var parent := {"duration": 4.0, "layer_order": "free", "tracks": [background.duplicate(true)], "editor_scenes": [first, second, third]}
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(parent)
	await _settle1201()
	var stage: Control = _work._preview_stage
	var canvas: Control = _work._canvas
	var parent_before := await _pixels1205(stage, canvas)
	if not _uniform1205(parent_before, _filled1205(parent_before, Color("#2478ad"))) or not await _open_list1205():
		await _done1205(3, {"hold": "ordinary parent author RGB and visible scene list"})
		return
	parent_before = await _pixels1205(stage, canvas)
	if not _uniform1205(parent_before, _filled1205(parent_before, Color("#2478ad"))):
		await _done1205(3, {"hold": "parent pixels after opening the actual scene list"})
		return
	var parent_toggle := _work._preview_row.find_child(String(TOGGLE_1205), false, false) as CheckButton
	if parent_toggle != null and parent_toggle.is_visible_in_tree():
		await _done1205(3, {"hold": "tool must not appear on the normal parent"})
		return
	if not await _scene1205(first):
		await _done1205(3, {"hold": "real scene list click did not open the independent author scene"})
		return
	_work.seek(PLAYHEAD)
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	var before := await _pixels1205(stage, canvas)
	if not _uniform1205(before, _filled1205(before, Color.BLACK)) or _guide == null or _item(PORTRAIT_1205).is_empty():
		await _done1205(3, {"hold": "ordinary PNG and initial opaque author preview"})
		return
	var toggle := _work._preview_row.find_child(String(TOGGLE_1205), false, false) as CheckButton
	if toggle == null:
		await _done1205(1, {"only_transparency_check_missing": true, "ordinary_independent_author": true, "ordinary_off_pixels": true})
		return
	_game_surface1205 = SubViewport.new()
	_game_surface1205.size = Vector2i(1920, 1080)
	_game_surface1205.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_game_canvas1205 = GameCanvas.new()
	root.add_child(_game_surface1205)
	_game_surface1205.add_child(_game_canvas1205)
	_game_canvas1205.size = Vector2(1920, 1080)
	_game_canvas1205.call("present", _shot)
	var game_before := await _game1205()
	var pose_before := _shot.duplicate(true)
	var history_before := _work.get_edit_history().duplicate(true)
	var initial_time: float = _work.time
	var transparent_before := not toggle.button_pressed
	if game_before.is_empty() or not transparent_before or not await _button1205(toggle) or not toggle.button_pressed:
		await _done1205(3, {"hold": "real isolated author checkbox was not initially off or did not toggle"})
		return
	var clip: Control = stage.get("_clip")
	var checker := clip.get_node_or_null(NodePath(String(CHECKER_1205))) as Control
	var on := await _pixels1205(stage, canvas)
	var game_on := await _game1205()
	if checker == null or not checker.is_visible_in_tree() or checker.get_index() >= canvas.get_index() \
			or not _uniform1205(on, on.get("on", [])) or float(on.get("half_palette_separation", -1.0)) < 4.0 / 255.0 \
			or game_on != game_before \
			or _shot != pose_before or _work.get_edit_history() != history_before or _work.time != initial_time:
		await _done1205(3, {"hold": "transparent squares, half-alpha, opaque black, actual game and no-edit boundaries"})
		return
	var detachment := await _detach1205(stage, toggle, checker)
	if detachment.has("hold"):
		await _done1205(3, detachment)
		return
	var restored := await _pixels1205(stage, canvas)
	if not _uniform1205(restored, _filled1205(restored, Color.BLACK)) or not await _button1205(toggle) \
			or not toggle.button_pressed or not checker.is_visible_in_tree():
		await _done1205(3, {"hold": "ordinary dock pixels and fresh opt-in after native integration"})
		return
	var again := await _pixels1205(stage, canvas)
	if not _uniform1205(again, again.get("on", [])) or float(again.get("half_palette_separation", -1.0)) < 4.0 / 255.0:
		await _done1205(3, {"hold": "actual selected scene must regain both half-alpha checker colors after integration"})
		return
	var at := _center(_item(PORTRAIT_1205))
	_mouse_motion1205(_screen(at))
	_click(_screen(at))
	await _settle1201()
	var old_x := _position(PORTRAIT_1205).x
	var history_pos := _history()
	_move_drag(at, at + _delta(Vector2(64.0, 0.0)))
	await _settle1201()
	if _selected_id() != PORTRAIT_1205 or _position(PORTRAIT_1205).x <= old_x + 16.0 \
			or _history() != history_pos + 1 or not _work.undo_edit() or _shot != pose_before:
		await _done1205(3, {"hold": "ordinary selection, move and Undo no longer work"})
		return
	if not await _scene1205(second) or toggle.button_pressed or not await _button1205(toggle):
		await _done1205(3, {"hold": "same control should default off in the separate real-background scene"})
		return
	var real_bg := await _pixels1205(stage, canvas)
	if not toggle.button_pressed or not checker.is_visible_in_tree() \
			or not _uniform1205(real_bg, _filled1205(real_bg, Color("#2478ad"))):
		await _done1205(3, {"hold": "opaque authored background must cover the active checker"})
		return
	if not await _scene1205(third) or toggle.button_pressed or not toggle.disabled or checker.is_visible_in_tree():
		await _done1205(3, {"hold": "a nonnormal screen-read blend must never receive the checker"})
		return
	if not await _scene1205({}) or toggle.is_visible_in_tree() or checker.is_visible_in_tree():
		await _done1205(3, {"hold": "parent boundary and view-destruction ownership failed"})
		return
	var parent_after := await _pixels1205(stage, canvas)
	var player: Control = _work._scene_player
	var player_stage: Control = player.get("stage")
	var player_clip: Control = player_stage.get("_clip")
	if parent_before.colors != parent_after.get("colors", []) or player_clip.get_node_or_null(NodePath(String(CHECKER_1205))) != null:
		await _done1205(3, {"hold": "parent pixels and independent player ownership must stay separate"})
		return
	await _done1205(0, {"real_author_inputs": true, "actual_pixels": true, "transparent_half_opaque": true,
		"real_background_covers_checker": true, "ordinary_selection_move_undo": true, "same_game_pixels": true,
		"parent_pixels_and_player_checker_absent": true, "unsupported_blend_stays_off": true,
		"half_palette_blue_gap": on.half_palette_separation, "detached_preview_reparent_exercised": true,
		"immediate_preview_hidden_and_off": true, "dock_restore_off_then_explicit_on": true,
		"scenario_saved": false, "physical_mouse": false, "actual_speaker_sound": false})
