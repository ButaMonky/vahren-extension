# 高さモードのメニューとキーに割り当てた編集操作。
# 地図と履歴は、ほかのモードでも使っているエディターの処理で更新する。
extends RefCounted

const ResizeMap := preload("resize_map.gd")


# メニューとキーから、同じ地図・表示・窓の操作を呼ぶ。
static func run(ed, action: String, value = null) -> void:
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


# 編集欄やメニューから使える、高さモードに固有のキーを判定する。
static func shortcut(ed, event: InputEventKey) -> bool:
	if event.meta_pressed: return false
	var key := event.keycode
	if event.alt_pressed:
		if event.ctrl_pressed or event.shift_pressed: return false
		match key:
			KEY_1: ed.set_mode("terrain")
			KEY_O: ed._select_tool(ed._tool_numbers.tool_object)
			_: return false
		return true
	var action := ""
	if event.ctrl_pressed:
		if not event.shift_pressed and key >= KEY_1 and key <= KEY_9:
			run(ed, "recent", key - KEY_1)
			return true
		if event.shift_pressed:
			match key:
				KEY_J: action = "fit"
				KEY_S: action = "save_as"
				KEY_W: action = "close_all"
				KEY_Z: action = "redo"
		else:
			match key:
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
			KEY_J: action = "center"
			KEY_M:
				ed._height_ui.select_tool("ruler")
				return true
	else:
		match key:
			KEY_MINUS, KEY_KP_SUBTRACT: action = "zoom_out"
			KEY_1: action = "zoom_one"
			KEY_F1: action = "help"
			KEY_F2: action = "view"
			KEY_TAB: action = "panels"
			KEY_O:
				ed._height_ui.select_tool("pick")
				return true
	if action.is_empty(): return false
	run(ed, action)
	return true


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
