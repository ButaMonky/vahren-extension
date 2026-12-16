# 独自見出しの左端で開くウィンドウメニュー。
extends PopupMenu

enum { INTEGRATE, RESTORE, MOVE, RESIZE, MINIMIZE, MAXIMIZE, CLOSE }
const LABELS := ["ウィンドウを統合", "元のサイズに戻す(R)", "移動(M)", "サイズ変更(S)", "最小化(N)", "最大化(X)", "閉じる(C)"]
const KEYS := {KEY_R: RESTORE, KEY_M: MOVE, KEY_S: RESIZE, KEY_N: MINIMIZE, KEY_X: MAXIMIZE, KEY_C: CLOSE}


func open_at(win: Window, edge: int) -> void:
	name = &"StoryWindowIconMenu"
	for i in LABELS.size():
		if i in [RESTORE, CLOSE]:
			add_separator("", LABELS.size() + i)
		add_item(LABELS[i], i)
		if i == CLOSE:
			set_item_accelerator(item_count - 1, KEY_MASK_ALT | KEY_F4)
		if i == RESTORE:
			set_item_disabled(item_count - 1, not win.maximized)
		if i in [MOVE, RESIZE, MAXIMIZE]:
			set_item_disabled(item_count - 1, win.maximized)
	preload("cutscene_popup_style.gd").apply(self)
	win.add_child(self, true)
	add_child(MenuKeys.new())
	popup_hide.connect(queue_free)
	var local := Vector2i(edge, edge + 22)
	position = local if win.gui_embed_subwindows else Vector2i(win.get_screen_transform() * Vector2(local))
	# 共通テーマを変更せず、実測幅327pxに合わせる。
	var panel := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	panel.content_margin_right += 6
	add_theme_stylebox_override("panel", panel)
	popup()


class MenuKeys extends Node:
	func _input(event: InputEvent) -> void:
		var menu := get_parent() as PopupMenu
		if event is InputEventKey and event.pressed and not event.echo and KEYS.has(event.keycode):
			if event.ctrl_pressed or event.meta_pressed:
				return
			var command: int = KEYS[event.keycode]
			get_viewport().set_input_as_handled()
			if not menu.is_item_disabled(menu.get_item_index(command)):
				menu.id_pressed.emit(command)
				menu.hide()
