# 表示フレームの選択。作品のキーフレームや帯の選択とは独立して扱う。
extends RefCounted

const SELECTED := Color("6060e0")
const OUTSIDE := Color("383850")
var anchor := -1
var current := -1
var extending := false


func clear() -> void:
	anchor = -1
	current = -1
	extending = false


func _frame(line: Control, at: float) -> int:
	var last := maxi(0, ceili(float(line.workbench.shot.duration) * line.FPS - 0.00001) - 1)
	return clampi(floori(at * line.FPS + 0.00001), 0, last)


# 開始・終了はドラッグ方向にかかわらず時間順。尺変更後も画面と同じ端を使う。
func endpoint(line: Control, start: bool) -> int:
	var index := mini(anchor, current) if start else maxi(anchor, current)
	return _frame(line, index / line.FPS)


func set_endpoint(line: Control, start: bool) -> void:
	var at := _frame(line, line.workbench.time)
	# 実機では反対端を越えたときだけ場面端まで選び直す。同一コマは両端を維持。
	var opposite := endpoint(line, not start) if anchor >= 0 else -1
	if opposite < 0 or (start and at > opposite) or (not start and at < opposite):
		opposite = _frame(line, line.workbench.shot.duration) if start else 0
	anchor = opposite
	current = at
	line.queue_redraw()


func jump(line: Control, start: bool) -> void:
	var frame := endpoint(line, start) if anchor >= 0 else (0 if start else _frame(line, line.workbench.shot.duration))
	_seek_frame(line, frame)


# 導入版のAは固定コマ数、B～Dは秒数。選択範囲を変えず場面端で止まる。
func jump_custom(line: Control, slot: String, direction: int) -> void:
	var step := preload("cutscene_common_ops.gd").frame_step(slot, line.FPS)
	var frame := _frame(line, line.workbench.time) + direction * step
	_seek_frame(line, clampi(frame, 0, _frame(line, line.workbench.shot.duration)))


func _seek_frame(line: Control, frame: int) -> void:
	var at: float = frame / float(line.FPS)
	line.workbench.pause()
	line.reveal_time(at)
	line.workbench.seek_display(at)


func begin(line: Control) -> void:
	var at := _frame(line, line.workbench.time)
	if current != at:
		anchor = at
	current = at


func move(line: Control, at: float) -> void:
	var previous := current
	current = _frame(line, at)
	# 通常Endは最終コマの直後を指す。Shift＋左で同じコマに丸まる場合だけ1コマ戻す。
	if not extending and current > 0 and current == previous and at < line.workbench.time \
			and line.workbench.time == float(line.workbench.shot.duration):
		current -= 1
	line.workbench.seek_display(current / line.FPS)


func handle(line: Control, event: InputEvent) -> bool:
	if extending:
		if event is InputEventMouseMotion and not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			cancel_drag(line)
			return false
		if event is InputEventMouseMotion:
			move(line, line.time_at(event.position.x))
			return true
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			move(line, line.time_at(event.position.x))
			cancel_drag(line)
			return true
		return false
	if line.dragging or line._key_range_start >= 0:
		return false
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return false
	var y: float = event.position.y - line._scroll_y()
	if y < 0 or y >= line.HEADER or event.position.x < line.LABELS:
		return false
	if event.double_click and anchor >= 0 and y < line.MARKER_TOP:
		clear()
		line.queue_redraw()
		return true
	if not event.shift_pressed or event.is_command_or_control_pressed() or event.alt_pressed:
		return false
	if y >= line.MARKER_TOP and line._marker_at(event.position.x) >= 0:
		return false
	line.grab_focus()
	line.workbench.pause()
	begin(line)
	extending = true
	line.dragging = true
	move(line, line.time_at(event.position.x))
	return true


func cancel_drag(line: Control) -> void:
	if extending:
		line.dragging = false
		extending = false


func draw(line: Control) -> void:
	if anchor < 0:
		return
	var lo := endpoint(line, true)
	var hi := endpoint(line, false)
	var left: float = line.pixel(lo / line.FPS)
	var right: float = line.pixel((hi + 1) / line.FPS)
	line.draw_rect(Rect2(line.LABELS, 0, line.size.x - line.LABELS, line.MARKER_TOP), OUTSIDE)
	if right > line.LABELS and left < line.size.x:
		left = maxf(left, line.LABELS)
		right = minf(line.size.x, maxf(left + 1.0, right))
		line.draw_rect(Rect2(left, 0, right - left, line.MARKER_TOP), SELECTED)
