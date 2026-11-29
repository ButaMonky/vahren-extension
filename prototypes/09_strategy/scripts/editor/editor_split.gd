# 一つの地図を二つの投影で表示する。操作中のペインだけは、
# 編集用の既存 Camera2D も同じ中心・倍率にそろえ、全道具に同じ入力経路を使う。
extends RefCounted

const Pane := preload("split_canvas.gd")
const GUTTER_WIDTH := 10.0
const LIMIT := 0.15

class Divider extends Control:
	var split
	var dragging := false
	var grab_offset := 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#27333b"))
		var x := size.x * 0.5
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color("#718891"), 1.0)
		for offset: int in [-6, 0, 6]:
			draw_circle(Vector2(x, roundf(size.y * 0.5) + offset), 1.7, Color("#c5d5d9"))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and event.double_click:
				dragging = false
				split.set_ratio(0.5)
			else:
				dragging = event.pressed
				if dragging: grab_offset = event.position.x
			accept_event()
		elif event is InputEventMouseMotion and dragging:
			var rect: Rect2 = split.space.get_global_rect()
			split.set_ratio((event.global_position.x - rect.position.x - grab_offset) / maxf(1, rect.size.x - size.x))
			accept_event()


var editor
var space: Control
var enabled := false
var linked := true
var ratio := 0.5
var active := "top"
var _container: Control
var _divider: Divider
var _drag_button := MOUSE_BUTTON_NONE
var _panes := {}
var _centers := {}
var _zooms := {}
var _alignments := {}
var _previous_zooms := {}
var _last_camera_position := Vector2.ZERO
var _last_camera_zoom := 1.0
var _revision := -1
var _fast_present := false
var _prior_vsync := DisplayServer.VSYNC_ENABLED
var _prior_fps := 0

# 大きい二画面では入力後に垂直同期をもう一回待つのを避ける。終了時は元の設定へ戻す。
func _set_fast_present(on: bool) -> void:
	if _fast_present == on or DisplayServer.get_name() == "headless": return
	_fast_present = on
	if on:
		_prior_vsync = DisplayServer.window_get_vsync_mode()
		_prior_fps = Engine.max_fps
		if _prior_fps == 0: Engine.max_fps = maxi(120,roundi(DisplayServer.screen_get_refresh_rate()))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	else:
		DisplayServer.window_set_vsync_mode(_prior_vsync)
		Engine.max_fps = _prior_fps



func setup(ed, map_space: Control) -> void:
	editor = ed
	editor.tree_exiting.connect(_set_fast_present.bind(false))
	space = map_space
	_container = Control.new()
	_container.name = "SplitWorkspace"
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.clip_contents = true
	space.add_child(_container)
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for kind: String in ["top", "iso"]:
		var canvas := Pane.new()
		canvas.name = "SplitTop" if kind == "top" else "SplitIso"
		canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.clip_contents = true
		_container.add_child(canvas)
		canvas.setup(ed, kind)
		_panes[kind] = canvas
	_divider = Divider.new()
	_divider.name = "SplitDivider"
	_divider.split = self
	_divider.mouse_default_cursor_shape = Control.CURSOR_HSPLIT
	_divider.tooltip_text = "ドラッグで広さを変更・ダブルクリックで半分ずつ"
	_container.add_child(_divider)
	_container.hide()
	_container.resized.connect(_layout)


func pane(kind: String) -> Control:
	return _panes[kind]


func area(kind: String) -> Rect2:
	return pane(kind).get_global_rect() if enabled else space.get_global_rect()


func center(kind: String) -> Vector2:
	return _centers.get(kind, Vector2.ZERO)


func zoom_for(kind: String) -> float:
	return _zooms.get(kind, 1.0)


func kind_at(pos: Vector2) -> String:
	if not enabled: return ""
	if editor.minimap.is_visible_in_tree() and editor.minimap.get_global_rect().has_point(pos): return ""
	for kind: String in ["top", "iso"]:
		if area(kind).has_point(pos): return kind
	return ""


func activate_at(pos: Vector2) -> bool:
	var kind := kind_at(pos)
	if kind.is_empty():
		if enabled and _divider.get_global_rect().has_point(pos): _finish_drag()
		return false
	activate_kind(kind)
	return true


# 地図で押したボタンを覚え、ドラッグが終わるまで同じ投影で座標を読む。
func begin_pointer(event: InputEventMouse) -> void:
	# 地図に重なる入力欄から始めたドラッグは、欄の外でもそのまま欄に渡す。
	var hovered := space.get_viewport().gui_get_hovered_control()
	if hovered != null and hovered != _divider: return
	if event is InputEventMouseMotion and event.button_mask != 0: return
	if not activate_at(event.position): return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
		_drag_button = event.button_index


# 仕切りをまたいだ部分は開始側の表示端にそろえる。欄の上での解放は通常どおり扱う。
func constrain_drag(event: InputEventMouse) -> bool:
	if _drag_button == MOUSE_BUTTON_NONE: return false
	var rect := area(active)
	if space.get_global_rect().has_point(event.position) and not rect.has_point(event.position):
		event.position = event.position.clamp(rect.position, rect.end - Vector2.ONE)
	if event is InputEventMouseButton and event.button_index == _drag_button and not event.pressed:
		clear_pointer()
	return true


# フォーカスや地図を離れるときにも、前のボタンを次の操作へ持ち越さない。
func clear_pointer() -> void:
	_drag_button = MOUSE_BUTTON_NONE


func _other() -> String:
	return "iso" if active == "top" else "top"


func toggle() -> void:
	set_enabled(not enabled)


func set_enabled(on: bool) -> void:
	if enabled == on or editor.map == null: return
	_finish_drag()
	if on:
		var single_center := _read_center(space.get_global_rect())
		active = editor.view_mode
		_centers[active] = single_center
		_zooms[active] = editor.camera.zoom.x
		_alignments[active] = editor.zoom_alignment
		_previous_zooms[active] = editor.docs[editor.doc_i].previous_zoom
		if not _centers.has(_other()) or linked: _centers[_other()] = single_center
		if not _zooms.has(_other()): _zooms[_other()] = editor.camera.zoom.x
		enabled = true
		_container.show()
		_layout()
	else:
		_capture_camera()
		enabled = false
		_set_fast_present(false)
		_container.hide()
		_divider.dragging = false
		var pos: Vector2 = _world_center() + _screen_shift(space.get_global_rect()) / editor.camera.zoom
		editor.camera.position = pos
		editor.camera.force_update_scroll()
		editor.view.visible = active == "iso"
		editor.top_view.visible = active == "top"
		editor._overlay.show()
		editor.overview.sync(editor)
		editor._refresh_zoom_limits()


func _finish_drag() -> void:
	clear_pointer()
	if editor.paint_input.drawing: editor.paint_input.reset(editor)
	if editor._painting: editor._end_stroke()
	if editor._selection_capture:
		editor._selection_capture = false
		editor.selection_ui.reset(editor)
	if editor._section.is_moving_endpoint(): editor._section.finish_drag()
	editor._panning = false
	editor.paint_input.panning = false


func activate_kind(kind: String) -> void:
	if not enabled or kind == active or not _panes.has(kind): return
	_finish_drag()
	_capture_camera()
	active = kind
	_apply_camera(false)
	_refresh_panes()


func set_linked(on: bool) -> void:
	if linked == on: return
	if not enabled:
		linked = on
		return
	_capture_camera()
	linked = on
	if linked:
		_centers[_other()] = center(active)
		_alignments[_other()] = ""
	_refresh_panes()


func set_ratio(value: float) -> void:
	if not enabled: return
	_capture_camera()
	ratio = clampf(value, LIMIT, 1.0 - LIMIT)
	_layout()


func _layout() -> void:
	if not enabled or space.size.x <= 0: return
	var width := minf(space.size.x, GUTTER_WIDTH)
	var left := roundf((space.size.x - width) * ratio)
	_panes.top.position = Vector2.ZERO
	_panes.top.size = Vector2(left, space.size.y)
	_divider.position = Vector2(left, 0)
	_divider.size = Vector2(width, space.size.y)
	_panes.iso.position = Vector2(left + width, 0)
	_panes.iso.size = Vector2(maxf(0, space.size.x - left - width), space.size.y)
	_apply_camera()
	_refresh_panes()


# 中心はマス座標で保持するので、もう一方の投影へそのまま渡せる。
func look_at(cell: Vector2) -> void:
	if not enabled: return
	_centers[active] = cell
	if linked: _centers[_other()] = cell
	_alignments[active] = ""
	_apply_camera()
	_refresh_panes()


func _world_center() -> Vector2:
	var cell := center(active)
	return editor._g(cell.x, cell.y)


func _screen_shift(rect: Rect2) -> Vector2:
	return editor.get_viewport_rect().get_center() - rect.get_center()


func _read_center(rect: Rect2) -> Vector2:
	return editor.to_map(editor.camera.position - _screen_shift(rect) / editor.camera.zoom)


func _apply_camera(refit := true) -> void:
	if editor.map == null: return
	var changed: bool = editor.view_mode != active
	editor.view_mode = active
	editor.view.hide()
	editor.top_view.hide()
	editor.overview.hide()
	editor._overlay.hide()
	editor._top_button.set_pressed_no_signal(active == "top")
	if changed:
		editor.display.clear()
		editor._section.queue_redraw()
		editor.minimap.queue_redraw()
	editor.camera.zoom = Vector2.ONE * zoom_for(active)
	editor.camera.position = _world_center() + _screen_shift(area(active)) / editor.camera.zoom
	editor.zoom_alignment = _alignments.get(active, "")
	editor.zoom_i = 0
	for i in editor.ZOOMS.size():
		if editor.ZOOMS[i] <= editor.camera.zoom.x: editor.zoom_i = i
	editor.docs[editor.doc_i].previous_zoom = _previous_zooms.get(active,Vector2.ZERO)
	editor.camera.force_update_scroll()
	_last_camera_position = editor.camera.position
	_last_camera_zoom = editor.camera.zoom.x
	if refit or editor.camera.zoom.x < editor.minimum_zoom(): editor._refresh_zoom_limits()
	_capture_camera()


# 中ボタン・キー・しおり・倍率変更は既存のカメラを通る。その変化だけを読んで反映する。
func _capture_camera() -> void:
	var zoom_changed := not is_equal_approx(editor.camera.zoom.x, _last_camera_zoom)
	var moved := not _last_camera_position.is_equal_approx(editor.camera.position)
	if moved:
		_centers[active] = _read_center(area(active))
		if not zoom_changed and editor.zoom_alignment == _alignments.get(active, ""): editor.zoom_alignment = ""
		if linked:
			_centers[_other()] = center(active)
			_alignments[_other()] = ""
	elif zoom_changed or _revision != editor.revision:
		editor.camera.position = _world_center() + _screen_shift(area(active)) / editor.camera.zoom
		editor.camera.force_update_scroll()
	_zooms[active] = editor.camera.zoom.x
	_alignments[active] = editor.zoom_alignment
	_previous_zooms[active] = editor.docs[editor.doc_i].previous_zoom
	_last_camera_position = editor.camera.position
	_last_camera_zoom = editor.camera.zoom.x
	_revision = editor.revision


func sync() -> void:
	if not enabled or editor.map == null: return
	_set_fast_present(editor.map.width * editor.map.height >= 131072 or editor._height_ui.selected_id=="airbrush")
	_capture_camera()
	_refresh_panes()


func _refresh_panes() -> void:
	for kind: String in ["top", "iso"]:
		var canvas = _panes[kind]
		canvas.set_camera(center(kind), zoom_for(kind))
		canvas.set_active(kind == active)
		canvas.sync()


# MapDocが持つ一枚分の状態。地図本体の保存データには書き込まない。
func snapshot() -> Dictionary:
	if enabled: _capture_camera()
	return {"enabled": enabled, "linked": linked, "active": active, "ratio": ratio,
			"centers": _centers.duplicate(), "zooms": _zooms.duplicate(),
			"alignments": _alignments.duplicate(), "previous": _previous_zooms.duplicate()}


func reset() -> void:
	clear_pointer()
	_set_fast_present(false)
	# 最後のタブは既に一覧から外れている場合があるので、ここでは状態を読み戻さない。
	if enabled:
		_container.hide()
		_divider.dragging = false
		editor.view.visible = editor.view_mode == "iso"
		editor.top_view.visible = editor.view_mode == "top"
		editor._overlay.show()
	enabled = false
	linked = true
	ratio = 0.5
	active = "top"
	_centers.clear()
	_zooms.clear()
	_alignments.clear()
	_previous_zooms.clear()
	_revision = -1


func restore(state: Dictionary) -> void:
	linked = state.get("linked", true)
	active = state.get("active", "top")
	ratio = state.get("ratio", 0.5)
	_centers = state.get("centers", {}).duplicate()
	_zooms = state.get("zooms", {}).duplicate()
	_alignments = state.get("alignments", {}).duplicate()
	_previous_zooms = state.get("previous", {}).duplicate()
	enabled = state.get("enabled", false)
	_container.visible = enabled
	if enabled: _layout()
