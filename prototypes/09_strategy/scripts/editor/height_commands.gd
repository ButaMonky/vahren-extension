# 高さモードのメニューとキーに割り当てた編集操作。
# 地図と履歴は、ほかのモードでも使っているエディターの処理で更新する。
extends RefCounted

const ResizeMap := preload("resize_map.gd")
const Catalog := preload("height_workbench_catalog.gd")
const Search := preload("height_command_search.gd")


# メニューとキーから、同じ地図・表示・窓の操作を呼ぶ。
static func run(ed, action: String, value = null) -> void:
	var was_zoom: Vector2 = ed.camera.zoom
	match action:
		"new": ed._ask_new()
		"open": ed._ask_open()
		"recent":
			if int(value) >= 0 and int(value) < ed.files.paths.size():
				ed.files._selected(int(value))
		"backup": ed._open_dialog(true)
		"save":
			if ed.current_path.is_empty(): ed._ask_save_as()
			else: ed._save(ed.current_path)
		"save_as": ed._ask_save_as()
		"close", "close_all": ed.close_from_menu(action == "close_all")
		"undo": ed.undo()
		"redo": ed.redo()
		"cut", "copy", "paste":
			if not ed._section.is_dragging(): ed.selection_tool().clipboard_action(action)
		"grid": ed.view.set_grid(not ed.view.show_grid)
		"view": ed._toggle_view_mode()
		"overlay":
			ed.display.flags ^= 1 << int(value)
			ed.display.clear()
		"contour_step": ed.display.set_contour_step(int(value))
		"zoom_in", "zoom_out": _zoom_step(ed, action == "zoom_in")
		"zoom_one":
			ed.zoom_i = ed.ZOOMS.find(1)
			ed._apply_zoom()
		"fit", "center": _frame_map(ed, action == "fit")
		"resize": ResizeMap.ask(ed)
		"map_settings": ed.open_data_window(0)
		"terrain_types": ed.open_data_window(1)
		"effects": ed.open_data_window(2)
		"check_map":
			ed.open_data_window(0)
			ed._map_panel.run_check()
		"symmetry": _symmetry_dialog(ed)
		"battle": ed._test_battle()
		"section":
			ed._section.finish_drag()
			ed.set_bottom_panel(null if ed._section.is_visible_in_tree() else ed._section)
		"minimap": ed.minimap.visible = not ed.minimap.visible
		"panels":
			var show_panels: bool = not ed._inspector.visible
			ed._inspector.visible = show_panels
			ed._tool_strip.get_parent().visible = show_panels
		"help": ed._help()
		"guide": _guide(ed)
		"export": ed._height_ui._unavailable("ゲーム用の地図を書き出す")

		"paste_in_place":
			if not ed.clipboard.tiles.is_empty():
				ed.selection_tool().set_pasting(false)
				ed.paste_at(ed.clipboard.source_origin, {})
		"erase_height": _fill_selection(ed, 0, "選択範囲を消去")
		"fill_fg": _fill_selection(ed, ed._height_ui.foreground_height, "描画の高さで塗る")
		"fill_bg": _fill_selection(ed, ed._height_ui.background_height, "背景の高さで塗る")
		"select_all", "select_none", "invert": _select(ed, action)
		"selection_visible":
			var selection = ed.selection_tool()
			selection.selection_visible = not selection.selection_visible
			ed._overlay.queue_redraw()
		"quick_mask": ed._height_ui._unavailable("クイックマスク")
		"swap_values": ed._height_ui.swap_paint_values()
		"reset_values": ed._height_ui.reset_paint_values()
		"previous_zoom":
			var previous: Vector2 = ed.docs[ed.doc_i].previous_zoom
			if previous.x > 0:
				ed.camera.zoom = previous
				ed.zoom_i = 0
				for i in ed.ZOOMS.size():
					if ed.ZOOMS[i] <= previous.x: ed.zoom_i = i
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
	if event.alt_pressed: return _relocated(ed, event)
	var key := event.keycode
	var chord := event.get_keycode_with_modifiers()
	if Catalog.TOOL_KEYS.has(chord):
		ed._height_ui.select_tool(Catalog.TOOL_KEYS[chord])
		return true
	if not event.ctrl_pressed and _direction(key) != Vector2.ZERO:
		pan(ed, _direction(key), event.shift_pressed)
		return true
	var action := ""
	if event.ctrl_pressed:
		if not event.shift_pressed and key >= KEY_1 and key <= KEY_9:
			run(ed, "recent", key - KEY_1)
			return true
		if event.shift_pressed:
			match key:
				KEY_A: action = "select_none"
				KEY_J: action = "fit"
				KEY_S: action = "save_as"
				KEY_W: action = "close_all"
				KEY_Z: action = "redo"
		else:
			match key:
				KEY_A: action = "select_all"
				KEY_I: action = "invert"
				KEY_T: action = "selection_visible"
				KEY_COMMA: action = "fill_fg"
				KEY_PERIOD: action = "fill_bg"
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


# 既存の矩形を基に、選択・解除・反転を行う。
static func _select(ed, action: String) -> void:
	var selection = ed.selection_tool()
	var full := Rect2i(0, 0, ed.map.width, ed.map.height)
	if action == "select_none" or (action == "invert" and selection.rect == full):
		selection.rect = Rect2i()
		selection.inverted = false
	elif action == "select_all" or not selection.rect.has_area():
		selection.rect = full
		selection.inverted = false
	else:
		selection.inverted = not selection.inverted
	ed._overlay.queue_redraw()


# 反転した矩形の周囲は、重ならない最大四つの領域に分けて扱う。
static func _areas(ed) -> Array[Rect2i]:
	var selection = ed.selection_tool()
	var result: Array[Rect2i] = []
	var full := Rect2i(0, 0, ed.map.width, ed.map.height)
	var rect: Rect2i = selection.rect.intersection(full)
	if not selection.inverted:
		if rect.has_area(): result.append(rect)
		return result
	for area: Rect2i in [
		Rect2i(0, 0, full.size.x, rect.position.y),
		Rect2i(0, rect.end.y, full.size.x, full.end.y - rect.end.y),
		Rect2i(0, rect.position.y, rect.position.x, rect.size.y),
		Rect2i(rect.end.x, rect.position.y, full.end.x - rect.end.x, rect.size.y)
	]:
		if area.has_area(): result.append(area)
	return result


# 明示的に選んだ範囲だけを指定した高さにし、一件の編集履歴にまとめる。
static func _fill_selection(ed, height: int, label: String) -> void:
	var areas := _areas(ed)
	if areas.is_empty(): return
	ed.begin_edit()
	for area in areas:
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				ed.set_cell(Vector2i(x, y), "", height, -1)
	ed.end_edit(label)


# 道具を切り替えても選択範囲の表示と編集範囲をそろえる。
static func draw_selection(node: Node2D, ed) -> void:
	if not ed.selection_tool().selection_visible: return
	for area in _areas(ed):
		ed.draw_ground_rect(node, area, Color(0.4, 0.8, 1.0), Color(0.4, 0.8, 1.0, 0.12))


# 全体表示の倍率からも現在の倍率に近い側の段階へ移る。
static func _zoom_step(ed, expand: bool) -> void:
	var levels: Array = ed.ZOOMS
	if not expand:
		levels = levels.duplicate()
		levels.reverse()
	for level in levels:
		if (expand and level > ed.camera.zoom.x) or (not expand and level < ed.camera.zoom.x):
			ed.zoom_i = ed.ZOOMS.find(level)
			ed._apply_zoom()
			return


# 高さも含む地図の四隅を、左右・上下の操作欄の間に収める。
static func _frame_map(ed, fit: bool) -> void:
	var bounds := Rect2(ed.to_screen(0, 0, 0), Vector2.ZERO)
	var peak := 0
	if ed.view_mode == "iso":
		for height in ed.map.heights: peak = maxi(peak, height)
	for x in [0, ed.map.width]:
		for y in [0, ed.map.height]:
			for height in [0, peak]:
				bounds = bounds.expand(ed.to_screen(x, y, height))
	var canvas: Rect2 = ed._map_space.get_global_rect()
	if fit:
		var scale_to_fit := minf(canvas.size.x / maxf(bounds.size.x, 1.0), canvas.size.y / maxf(bounds.size.y, 1.0))
		ed.camera.zoom = Vector2.ONE * clampf(scale_to_fit, 0.001, ed.ZOOMS.back())
		ed.zoom_i = 0
		for i in ed.ZOOMS.size():
			if ed.ZOOMS[i] <= ed.camera.zoom.x: ed.zoom_i = i
	ed.camera.position = bounds.get_center() + (ed.get_viewport_rect().get_center() - canvas.get_center()) / ed.camera.zoom
	ed.camera.force_update_scroll()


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
