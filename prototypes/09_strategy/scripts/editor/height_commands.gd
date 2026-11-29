# 高さモードのメニューとキーに割り当てた編集操作。
# 地図と履歴は、ほかのモードでも使っているエディターの処理で更新する。
extends RefCounted

const ResizeMap := preload("resize_map.gd")
const SelectionMenu := preload("selection_menu.gd")
const Catalog := preload("height_workbench_catalog.gd")
const Search := preload("height_command_search.gd")


# メニューとキーから、同じ地図・表示・窓の操作を呼ぶ。
static func run(ed, action: String, value = null) -> void:
	if ed.mode == "terrain" and action in ["erase_height", "fill_fg", "fill_bg", "stroke_selection"]:
		_fill_terrain(ed, action)
		return
	var was_zoom: Vector2 = ed.camera.zoom
	match action:
		"new": ed._ask_new()
		"open": ed._ask_open()
		"recent":
			if int(value) >= 0 and int(value) < ed.files.paths.size():
				ed.files._selected(int(value))
		"backup": ed._open_dialog(true)
		"save": ed._save_current()
		"save_as": ed._ask_save_as()
		"close", "close_all": ed.close_from_menu(action == "close_all")
		"stroke_path": ed.path_tool.stroke_path()
		"undo": ed.undo()
		"redo": ed.redo()
		"cut", "copy", "paste":
			if not ed._section.is_dragging():
				if action == "paste": ed.layer_ops.paste(ed)
				else: ed.layer_ops.copy_cells(ed,false,action == "cut")
		"terrain_blend": ed.set_terrain_blend_enabled(not ed.terrain_blend_enabled)
		"grid": ed.view.set_grid(not ed.view.show_grid)
		"view": ed._toggle_view_mode()
		"overlay":
			ed.display.flags ^= 1 << int(value)
			ed.display.clear()
		"contour_step": ed.display.set_contour_step(int(value))
		"zoom_in", "zoom_out": ed.step_zoom(action == "zoom_in")
		"zoom_one":
			ed.zoom_i = ed.ZOOMS.find(1)
			ed._apply_zoom()
		"fit", "center": ed.frame_map(action == "fit")
		"path_selection": ed.path_tool.command("選択範囲に")
		"selection_path": ed.path_tool.command("選択範囲をパスに")
		"carve_path":
			if ed.mode=="height": preload("path_carve.gd").show_for(ed)
		"autosaves": ed.autosave.open_list()
		"guides": ed.guides.menu()
		"rulers": ed.guides.rulers=not ed.guides.rulers
		"show_guides": ed.guides.shown=not ed.guides.shown
		"snap_guides": ed.guides.snap_enabled=not ed.guides.snap_enabled
		"resize": ResizeMap.ask(ed)
		"map_settings": ed.open_data_window(0)
		"terrain_types": ed.open_data_window(1)
		"effects": ed.open_data_window(2)
		"clear_auto_marks": preload("auto_object_actions.gd").clear_marks(ed)
		"check_map":
			ed.open_data_window(0)
			ed._map_panel.run_check()
		"symmetry": _symmetry_dialog(ed)
		"battle": ed._test_battle()
		"section":
			ed._section.finish_drag()
			ed.set_bottom_panel(null if ed._section.is_visible_in_tree() else ed._section)
		"minimap": ed.minimap.visible = not ed.minimap.visible
		"panels": ed._height_ui.panels.toggle_temporary()
		"help": ed._help()
		"guide": _guide(ed)
		"export", "export_as": ed._export_current(action == "export_as")

		"paste_in_place":
			ed.layer_ops.paste(ed,true)
		"erase_height": _fill_selection(ed, 0, "選択範囲を消去")
		"fill_fg": _fill_selection(ed, ed._height_ui.foreground_height, "描画の高さで塗る")
		"fill_bg": _fill_selection(ed, ed._height_ui.background_height, "背景の高さで塗る")
		"select_all", "select_none", "invert": _select(ed, action)
		"make_void", "make_ground": ed.footprint.set_selected(ed,action == "make_ground")
		"selection_visible": ed.toggle_selection_visibility()
		"feather", "shrink", "grow", "border", "round", "sharpen", "remove_holes":
			SelectionMenu.run(ed, action)
		"quick_mask": ed.selection_extras.toggle()
		"float_selection": ed.selection_extras.float_selection()
		"save_channel": ed.selection_extras.channel("保存")
		"mask_editor": ed.selection_extras.selection_editor()
		"distort_selection": ed.selection_extras.distortion_dialog()
		"swap_values": ed._height_ui.swap_paint_values()
		"reset_values": ed._height_ui.reset_paint_values()
		"previous_zoom":
			var previous: Vector2 = ed.docs[ed.doc_i].previous_zoom
			if previous.x > 0:
				ed.set_zoom_scale(previous.x)
		"fullscreen":
			var window: Window = ed.get_window()
			if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
				window.mode = window.get_meta("height_previous_window_mode", Window.MODE_WINDOWED)
			else:
				window.set_meta("height_previous_window_mode", window.mode)
				window.mode = Window.MODE_FULLSCREEN
		"search":
			var search := Search.new()
			ed._ui.add_child(search)
			search.open(ed._height_ui.menu_bar)
	if action in ["zoom_one", "zoom_in", "zoom_out", "fit", "previous_zoom"] and ed.doc_i >= 0 and was_zoom != ed.camera.zoom:
		ed.docs[ed.doc_i].previous_zoom = was_zoom


# 四つの方向は画面上の方向で指定し、拡大率にかかわらず同じ量だけ見える範囲をずらす。
static func pan(ed, direction: Vector2, fast: bool) -> void:
	ed.camera.position += direction * (192.0 if fast else 48.0) / ed.camera.zoom
	ed.camera.force_update_scroll()


# 貼り付けの高さ補正と断面の入力を除き、地図上のホイールを上下・左右・倍率に振り分ける。
static func wheel(ed, event: InputEventMouseButton) -> bool:
	if event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: return false
	if event.pressed:
		var up := event.button_index == MOUSE_BUTTON_WHEEL_UP
		if event.ctrl_pressed:
			run(ed, "zoom_in" if up else "zoom_out")
		else:
			var direction := Vector2.LEFT if event.shift_pressed else Vector2.UP
			pan(ed, direction * (1.0 if up else -1.0) * event.factor, false)
	return true


# 4方向のキー番号から、画面の向きを得る。
static func _direction(key: Key) -> Vector2:
	match key:
		KEY_LEFT: return Vector2.LEFT
		KEY_RIGHT: return Vector2.RIGHT
		KEY_UP: return Vector2.UP
		KEY_DOWN: return Vector2.DOWN
	return Vector2.ZERO


# 旧操作を Alt を添えたキーで呼ぶ。断面には従来と同じ向き変更の指定だけを渡す。
static func _relocated(ed, event: InputEventKey) -> bool:
	var key := event.keycode
	if event.ctrl_pressed:
		if key == KEY_V and not event.shift_pressed:
			run(ed, "paste_in_place")
			return true
		return false
	if key == KEY_I:
		var old_key := event.duplicate() as InputEventKey
		old_key.alt_pressed = false
		ed._section.handle_section_key(old_key, ed._hover)
		return true
	if event.shift_pressed: return false
	if Catalog.MOVED_TOOLS.has(key):
		ed._select_tool(ed._tool_numbers[Catalog.MOVED_TOOLS[key]])
		return true
	match key:
		KEY_1: ed.set_mode("terrain")
		KEY_G: run(ed, "grid")
		KEY_U: ed._ruler_held = true
		KEY_DELETE:
			var selection = ed.selection_tool()
			if ed.tools[ed.tool_i] == selection:
				selection.handle_key(event)
		_: return false
	return true


# 高さモードのキーは修飾キーを含めて完全一致させ、別の組み合わせが誤作動しないようにする。
static func shortcut(ed, event: InputEventKey) -> bool:
	if event.meta_pressed: return false
	if ed.mode=="terrain" and not (event.shift_pressed or event.ctrl_pressed):
		if event.alt_pressed and event.keycode==KEY_1:
			run(ed,"zoom_one")
			return true
		if not event.alt_pressed:
			if event.keycode>=KEY_0 and event.keycode<=KEY_9:
				var slot:=9 if event.keycode==KEY_0 else event.keycode-KEY_1
				var entries:Array=ed._height_ui.palette.ids()
				if slot<entries.size(): ed._height_ui.palette.select(entries[slot])
				return true
			if event.keycode==KEY_X:
				ed._height_ui.palette.swap_previous()
				return true
			if event.keycode==KEY_D:return true
	if event.alt_pressed: return _relocated(ed, event)
	var key := event.keycode
	var chord := event.get_keycode_with_modifiers()
	if Catalog.TOOL_KEYS.has(chord):
		var id: String = Catalog.TOOL_KEYS[chord]
		if ed.mode == "terrain":
			if not Catalog.terrain_has(id): return false
			if id == "eraser" and ed._height_ui.selected_id == "eraser": id = "brush"
		ed._height_ui.select_tool(id)
		return true
	if not event.ctrl_pressed and _direction(key) != Vector2.ZERO:
		pan(ed, _direction(key), event.shift_pressed)
		return true
	if key==KEY_V and event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
		run(ed,"path_selection")
		return true
	var action := ""
	if event.ctrl_pressed:
		if not event.shift_pressed and key >= KEY_1 and key <= KEY_9:
			run(ed, "recent", key - KEY_1)
			return true
		if event.shift_pressed:
			match key:
				KEY_A: action = "select_none"
				KEY_E: action = "export_as"
				KEY_J: action = "fit"
				KEY_L: action = "float_selection"
				KEY_R: action = "rulers"
				KEY_T: action = "show_guides"
				KEY_S: action = "save_as"
				KEY_W: action = "close_all"
				KEY_Z: action = "redo"
		else:
			match key:
				KEY_A: action = "select_all"
				KEY_I: action = "invert"
				KEY_T: action = "selection_visible"
				KEY_COMMA: action = "fill_fg"
				KEY_PERIOD:
					if ed.mode=="terrain":return false
					action = "fill_bg"
				KEY_N: action = "new"
				KEY_O: action = "open"
				KEY_S: action = "save"
				KEY_W: action = "close"
				KEY_Z: action = "undo"
				KEY_Y: action = "redo"
				KEY_E: action = "export"
	elif key == KEY_PLUS or key == KEY_KP_ADD or (key == KEY_EQUAL and event.shift_pressed):
		action = "zoom_in"
	elif event.shift_pressed:
		match key:
			KEY_Q: action = "quick_mask"
			KEY_J: action = "center"
	else:
		match key:
			KEY_X: action = "swap_values"
			KEY_D: action = "reset_values"
			KEY_DELETE: action = "erase_height"
			KEY_QUOTELEFT: action = "previous_zoom"
			KEY_F11: action = "fullscreen"
			KEY_SLASH: action = "search"
			KEY_MINUS, KEY_KP_SUBTRACT: action = "zoom_out"
			KEY_1: action = "zoom_one"
			KEY_F1: action = "help"
			KEY_F2: action = "view"
			KEY_TAB: action = "panels"
	if action.is_empty(): return false
	run(ed, action)
	return true


# 新しい選択が無い場合だけ従来の範囲を引き継ぎ、演算自体は共通の選択量に対して行う。
static func _select(ed, action: String) -> void:
	var next = ed.selection_mask.copy()
	var legacy: Rect2i = ed.selection_tool().rect
	match action:
		"select_none":
			next.clear()
			ed.apply_selection(next, "選択の解除")
		"select_all":
			next.all()
			ed.apply_selection(next, "すべて選択")
		"invert":
			if not next.active and legacy.has_area():
				var area := legacy.intersection(Rect2i(Vector2i.ZERO, next.dimensions))
				for y in range(area.position.y, area.end.y):
					for x in range(area.position.x, area.end.x):
						next.set_value(Vector2i(x, y), 1.0)
			next.invert()
			ed.apply_selection(next, "選択範囲の反転")


# 地形の消去・描画は、選択したマスの地形だけを更新する。
static func _fill_terrain(ed, action: String) -> void:
	var mask = ed.edit_selection()
	var area: Rect2i = mask.bounds() if mask.active else ed.selection_tool().rect
	area = area.intersection(Rect2i(0, 0, ed.map.width, ed.map.height))
	if not area.has_area(): return
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	var terrain: String = tool.current if action in ["fill_fg","stroke_selection"] else "unset"
	ed.begin_edit()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x,y)
			if mask.active and mask.value(cell) < 0.5: continue
			if action == "stroke_selection":
				var border := false
				for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					if not area.has_point(cell+dir) or (mask.active and mask.value(cell+dir)<0.5): border = true
				if not border: continue
			ed.paint_material(cell, terrain, action == "erase_height")
	ed.end_edit("選択範囲の地形を消す" if action == "erase_height" else "選択範囲の地形を塗る")


# 明示的に選んだ範囲だけを塗る。強さの重みはほかの道具と同じ set_cell が一度だけ掛ける。
static func _fill_selection(ed, height: int, label: String) -> void:
	var area: Rect2i = ed.selection_mask.bounds() if ed.selection_mask.active else ed.selection_tool().rect
	if not area.has_area(): return
	ed.begin_edit()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			ed.set_cell(Vector2i(x, y), "", height, -1)
	ed.end_edit(label)


# 描き方と中心の指定には、ほかのモードの対称設定と同じ部品を使う。
static func _symmetry_dialog(ed) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "対称に描く"
	var bar := HBoxContainer.new()
	dialog.add_child(bar)
	ed._build_symmetry_bar(bar)
	bar.get_child(-1).pressed.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	ed._ui.add_child(dialog)
	dialog.popup_centered()


# 同梱の使い方ガイドを読み、スクロールできる窓に表示する。
static func _guide(ed) -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../../docs/editor-guide.md").simplify_path()
	var doc := FileAccess.open(path, FileAccess.READ)
	if doc == null:
		ed._message("使い方ガイドが見つかりません：" + path)
		return
	var dialog := AcceptDialog.new()
	dialog.title = "使い方ガイド"
	var text := TextEdit.new()
	text.custom_minimum_size = Vector2(800, 550)
	text.editable = false
	text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	text.text = doc.get_as_text()
	dialog.add_child(text)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	ed._ui.add_child(dialog)
	dialog.popup_centered()
