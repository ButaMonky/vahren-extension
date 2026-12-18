# フィルタ名を押している間だけ、帯より先に編集キーを受け取る。
extends Control

const Attached := preload("cutscene_attached_effects.gd")
const Shortcuts := preload("cutscene_shortcuts.gd")
const DELETE := "フィルタ効果を削除"
const CUT_ORIGIN := &"cutscene_effect_cut_origin"
const ACTIONS := [DELETE, "コピー", "切り取り", "貼り付け", "以降をコピー", "以降を切り取り"]

var board: Control
var item: Dictionary


static func attach(host: Control, button: Button, effect: Dictionary) -> void:
	var frame := new()
	frame.name = &"StoryEffectSelection"
	frame.board = host
	frame.item = effect
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.z_index = 1
	frame.hide()
	button.add_child(frame)
	frame.set_process_input(false)
	button.gui_input.connect(frame._press)
	var stack := button.get_parent().get_parent() as Control
	stack.draw.connect(frame._background.bind(stack))
	frame.visibility_changed.connect(frame._visibility.bind(stack))


func _visibility(stack: Control) -> void:
	set_process_input(is_visible_in_tree())
	stack.queue_redraw()


func _background(stack: Control) -> void:
	if is_visible_in_tree():
		stack.draw_rect(Rect2(global_position - stack.global_position, size), Color("484848"))


func _press(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	# 左の三角は従来どおり開閉する。
	if event.position.x < 28:
		return
	accept_event()
	if Attached.index_of(board, item) < 0:
		return
	var header := get_parent().get_parent() as Control
	var bottom := header.get_global_rect().end.y
	for row: Control in header.get_parent().get_children():
		if row.visible and is_same(row.get_meta(&"attached_effect", {}), item):
			bottom = maxf(bottom, row.get_global_rect().end.y)
	global_position = header.global_position
	size = Vector2(header.size.x, bottom - global_position.y)
	show()


func _draw() -> void:
	# はみ出した左辺が切られないよう1px内側へ。右端・高さと極小枠は従来どおり。
	var inset := Vector2(1.0, 0.0) if size.x > 2.0 and size.y > 1.0 else Vector2.ZERO
	draw_rect(Rect2(inset, size - inset), Color("8080e0"), false, 1.0)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_DRAG_END]:
		hide()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		hide()
	if not event is InputEventKey or not event.pressed or not is_visible_in_tree():
		return
	var key := Shortcuts.translate(event)
	if key == null or key.alt_pressed or key.shift_pressed:
		return
	var label: String = ""
	if key.is_command_or_control_pressed():
		label = {KEY_C: "コピー", KEY_X: "切り取り", KEY_V: "貼り付け"}.get(key.keycode, "")
	elif key.keycode == KEY_DELETE:
		label = DELETE
	if not label.is_empty():
		get_viewport().set_input_as_handled()
		if not event.echo:
			apply(board, item, label)


static func setup_menu(host: Control, menu: PopupMenu, effect: Dictionary) -> void:
	for i in menu.item_count:
		var label := menu.get_item_text(i)
		if label in ACTIONS:
			menu.set_item_disabled(i, label == "貼り付け" and not _compatible(host, effect))
	menu.index_pressed.connect(func(i: int):
		if not menu.is_item_disabled(i):
			apply(host, effect, menu.get_item_text(i)))


static func _compatible(host: Control, effect: Dictionary) -> bool:
	var copies: Array = host._effect_clipboard
	if host._effect_from_camera != (host._current().kind == "camera_control"):
		return false
	if copies.is_empty() or not copies.all(func(entry): return entry.kind == effect.kind):
		return false
	var target: Dictionary = host._current()
	if _restore_cut(host, target, copies):
		return true
	return copies.size() == 1 and Attached.can_add(host, target, copies[0].filter_name, copies[0])


# 元帯へ戻す切り取りは新規追加ではない。同じ帯・同じ内容・未復元の場合だけ通す。
static func _restore_cut(host: Control, track: Dictionary, copies: Array) -> bool:
	var cut: Dictionary = host.get_meta(CUT_ORIGIN, {})
	return not cut.is_empty() and is_same(track, cut.track) and copies == cut.items \
		and track.get(Attached.KEY, []) == cut.remaining


static func _remember_cut(host: Control, track: Dictionary) -> void:
	host.set_meta(CUT_ORIGIN, {"track": track, "items": host._effect_clipboard.duplicate(true),
		"remaining": track.get(Attached.KEY, []).duplicate(true)})


# 以降の切り取り・貼り付けも一回で元に戻す。既存の折り畳みは項目に追従。
static func apply(host: Control, effect: Dictionary, label: String) -> void:
	var at := Attached.index_of(host, effect)
	if at < 0 or label not in ACTIONS:
		return
	var track: Dictionary = host._current()
	var items: Array = track.attached_effects
	var count := items.size() - at if label.begins_with("以降") else 1
	if label.ends_with("コピー") or label.ends_with("切り取り"):
		host.remove_meta(CUT_ORIGIN)
		host._effect_clipboard = items.slice(at, at + count, 1, true)
		host._effect_from_camera = track.kind == "camera_control"
		host._last_copy_was_bands = false
		host._key_clipboard.clear()
		host._sync_key_controls()
		if label.ends_with("コピー"):
			return
	var paste := label == "貼り付け"
	if paste and not _compatible(host, effect):
		return
	if not paste and count == 1:
		Attached.place(host, effect, -1)
		if label.ends_with("切り取り"):
			_remember_cut(host, track)
		return
	var before: Dictionary = host._edit_view()
	var folded: Dictionary = host._inspector.folded
	for i in range(items.size() - 1, at - 1, -1):
		var id := Attached.group(i)
		if paste and folded.get(id, false):
			folded[Attached.group(i + host._effect_clipboard.size())] = true
		folded.erase(id)
	if paste:
		host.remove_meta(CUT_ORIGIN)
		var copies: Array = host._effect_clipboard.duplicate(true)
		for i in copies.size():
			items.insert(at + i, copies[i])
	else:
		items.resize(at)
		if items.is_empty():
			track.erase(Attached.KEY)
		if label.ends_with("切り取り"):
			_remember_cut(host, track)
	host._rebuild()
	host._changed("フィルタ効果を" + label, before)
