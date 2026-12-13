# レイヤー編集のホイール。1入力で100px分の整数コマ、または1段を送る。
extends RefCounted

const ScaleBar := preload("cutscene_timeline_scale.gd")


static func apply(line: Control, event: InputEventMouseButton) -> void:
	var direction := -1 if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT] else 1
	var vertical := event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	var zoom := event.is_command_or_control_pressed()
	if vertical and (event.position.x < line.LABELS or (not zoom and event.alt_pressed != line.wheel_vertical)):
		var scroll := line.get_parent() as ScrollContainer
		if scroll:
			scroll.scroll_vertical = roundi(scroll.scroll_vertical - direction * line.row_height)
		return
	var pixels: float = line._timeline_width() / (line._visible_duration() * line.FPS)
	if zoom:
		_zoom(line, pixels, direction, event.position.x)
	else:
		var frames := floori(100.0 / pixels + 0.000001)
		line.scroll_to_time(line._view_start - direction * frames / line.FPS)


# 中間倍率なら、操作方向にある最初の目盛りを選ぶ。
static func _zoom(line: Control, pixels: float, direction: int, x: float) -> void:
	var level := ScaleBar.nearest(pixels)
	if (ScaleBar.SCALE[level] - pixels) * direction <= 0.0000001:
		level += direction
	if level < 0 or level >= ScaleBar.SCALE.size():
		return
	# 再生線から先頭までの距離を新しい倍率で整数コマに換算する。
	var anchor: float = line.workbench.time if line.wheel_playhead else line.time_at(x)
	var cursor := roundi(anchor * line.FPS)
	# 画面外も実機と同じく、0.5を加えてからゼロ方向に整数化する。
	var distance := int(snappedf((cursor - line._view_start * line.FPS) * pixels + 0.5, 0.0000001))
	var offset: float = distance / float(ScaleBar.SCALE[level])
	line.set_scale_level(level)
	line._view_start = (cursor - int(snappedf(offset, 0.0000001))) / line.FPS
	line.clamp_view()
	line.queue_redraw()
