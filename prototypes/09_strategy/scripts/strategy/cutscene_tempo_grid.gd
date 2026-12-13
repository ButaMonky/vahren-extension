# グリッドの時間は秒。再生カーソルや帯の時刻を変更しない。
extends RefCounted

const Dialog := preload("cutscene_tempo_dialog.gd")
const DEFAULT := {"start":0.0, "bpm":120.0, "beat":4, "offset":0.0, "locked":false}
const PREFIX := "グリッド(BPM)区間を"
const START := Color("#c8c840")
const GRID := Color("#808080c0")
var dragging := -1
var _origin := 0.0
var _preview := 0.0
var _press := 0.0


func rows(board: Control) -> Array:
	return board.shot.get("tempo_grid", [DEFAULT])


func settings(board: Control, index := -1) -> void:
	Dialog.open(board, rows(board).duplicate(true), index)


func commit(board: Control, items: Array) -> void:
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.start < b.start)
	if rows(board) == items:
		return
	var before: Dictionary = board._edit_view()
	board.shot.tempo_grid = items.duplicate(true)
	board._timeline.clamp_view()
	board._timeline.queue_redraw()
	board._changed("グリッド(BPM)の設定", before)


func _add(board: Control, at: float) -> void:
	var items := rows(board).duplicate(true)
	var source: Dictionary = items[0]
	for item: Dictionary in items:
		if absf(item.start - at) < 0.000001:
			settings(board, items.find(item))
			return
		if item.start < at:
			source = item
	var part := source.duplicate()
	part.start = at
	part.locked = false
	items.append(part)
	board._timeline.show_tempo = true
	commit(board, items)


func _edit(board: Control, index: int, remove: bool) -> void:
	var items := rows(board).duplicate(true)
	if remove:
		if items.size() <= 1 or items[index].locked:
			return
		items.remove_at(index)
	else:
		items[index].locked = not items[index].locked
	commit(board, items)


func append_menu(menu: PopupMenu, line: Control, at: float, index: int) -> void:
	var board: Control = line.workbench
	var pos := menu.item_count
	if index < 0:
		menu.add_item(PREFIX + "追加")
		menu.set_item_metadata(pos, _add.bind(board, at))
		return
	var items := rows(board)
	menu.add_item(PREFIX + "設定")
	menu.set_item_metadata(pos, settings.bind(board, index))
	menu.add_item(PREFIX + "削除")
	menu.set_item_metadata(pos + 1, _edit.bind(board, index, true))
	menu.set_item_disabled(pos + 1, items.size() == 1 or items[index].locked)
	menu.add_check_item(PREFIX + "ロック")
	menu.set_item_checked(pos + 2, items[index].locked)
	menu.set_item_metadata(pos + 2, _edit.bind(board, index, false))


func hit(line: Control, x: float) -> int:
	if not line.show_tempo or x < line.LABELS:
		return -1
	var items := rows(line.workbench)
	var nearest := -1
	var distance := 6.0
	for i in items.size():
		var gap := absf(line.pixel(items[i].start) - x)
		if gap < distance:
			nearest = i
			distance = gap
	return nearest


func handle(line: Control, event: InputEvent) -> bool:
	var board: Control = line.workbench
	if dragging >= 0:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			dragging = -1
			line.queue_redraw()
			return true
		if event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed):
			var items := rows(board)
			var at: float = line.ruler_time(line.pixel(_origin) + event.position.x - _press)
			var step: float = 1.0 / line.FPS
			var low := 0.0 if dragging == 0 else minf(_origin, items[dragging - 1].start + step)
			var high := INF if dragging + 1 == items.size() else maxf(_origin, items[dragging + 1].start - step)
			_preview = clampf(roundf(at * line.FPS) / line.FPS, low, high) if absf(event.position.x - _press) > 0.5 else _origin
			if event is InputEventMouseButton:
				var copy := items.duplicate(true)
				copy[dragging].start = _preview
				dragging = -1
				commit(board, copy)
			line.queue_redraw()
			return true
		return event is InputEventMouseButton
	if line.marker_drag >= 0 or not line._band_id.is_empty() or line.frame_range.extending:
		return false
	if not line.show_tempo or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return false
	var y: float = event.position.y - line._scroll_y()
	if y < line.MARKER_TOP or y >= line.HEADER or event.shift_pressed or line._marker_at(event.position.x) >= 0:
		return false
	var index := hit(line, event.position.x)
	if index < 0:
		return false
	line.grab_focus()
	var item: Dictionary = rows(board)[index]
	if event.double_click:
		settings(board, index)
	elif not item.locked:
		dragging = index
		_origin = item.start
		_preview = _origin
		_press = event.position.x
	return true


func draw(line: Control, last: float) -> void:
	if not line.show_tempo:
		return
	var items := rows(line.workbench)
	var scale: float = line._timeline_width() / line._visible_duration()
	for i in items.size():
		var item: Dictionary = items[i]
		var at: float = _preview if i == dragging else item.start
		var end := last
		if i + 1 < items.size():
			end = minf(last, _preview if i + 1 == dragging else items[i + 1].start)
		if end < line._view_start or at > last:
			continue
		var x: float = roundf(line.pixel(at))
		if x >= line.LABELS:
			line.draw_line(Vector2(x, line.HEADER), Vector2(x, line.size.y), Color(START, 0.6))
			line.draw_colored_polygon(PackedVector2Array([Vector2(x - 5, 18), Vector2(x + 5, 18), Vector2(x, 27)]), START)
		var step := 60.0 / float(item.bpm)
		var stride: int = 1 if step * scale >= 4.0 else item.beat
		if step * stride * scale < 4.0:
			continue
		var base: float = at + fposmod(item.offset, step * item.beat)
		var first := ceili((maxf(line._view_start, at) - base) / (step * stride) - 0.000001)
		var stop := ceili((end - base) / (step * stride))
		for j in range(first, stop):
			var pos: float = roundf((base + j * stride * step) * line.FPS) / line.FPS
			var px: float = roundf(line.pixel(pos))
			if px >= line.LABELS and px != x and pos < end:
				var color := GRID if (j * stride) % int(item.beat) == 0 else Color(GRID, 0.35)
				line.draw_line(Vector2(px, line.HEADER), Vector2(px, line.size.y), color)
