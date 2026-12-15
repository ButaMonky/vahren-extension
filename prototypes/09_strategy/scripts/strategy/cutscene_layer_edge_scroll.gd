# 帯本体を表示領域の端へ運ぶ操作。行を仮に足しても作品には書き込まない。
extends RefCounted

const Layers := preload("cutscene_layers.gd")
var _start_time := 0.0
var _last_x := INF
var _guide_time := 0.0
var _previous_end := 0.0
var _start_y := 0.0
var _last_y := INF
var _extra := false
var _frame := -1
var _pending := -1
var _revision := 0


func has_extra() -> bool:
	return _extra


func begin(line: Control, point: Vector2) -> void:
	_start_time = line._view_start
	_previous_end = 0.0
	_last_x = INF
	_start_y = point.y - line._scroll_y()
	_last_y = INF
	_frame = -1


# 帯の位置を計算した後に表示を送る。静止中は繰り返さない。
func pan_after_motion(line: Control, x: float) -> void:
	_last_x = x
	_guide_time = line._view_start
	var limit := _previous_end
	var track: Dictionary = line.workbench.shot.tracks[line._band_row]
	_previous_end = float(track.end) + float(line._group_plan.get("shift", line._band_shift))
	var over := x - clampf(x, line.LABELS, line.LABELS + line._timeline_width())
	if is_zero_approx(over):
		return
	var scale: float = line._timeline_width() / (line._visible_duration() * line.FPS)
	var frames := int(over / (2.0 * scale))
	# 最後の帯を右へ運ぶときは、ひとつ前のガイドまで表示範囲を広げる。
	if frames > 0 and limit > line.scroll_length():
		var requested: float = _guide_time + line._visible_duration() + frames / float(line.FPS)
		line._extent = maxf(line._extent, minf(limit, requested))
	if frames != 0:
		line.scroll_to_time(_guide_time + frames / float(line.FPS))


# 同じ位置で修飾キーを切り替えたときや離したときは、最後の送りを帯の移動量に加えない。
func time_shift(line: Control, x: float, reuse_guide: bool) -> float:
	if reuse_guide and is_equal_approx(x, _last_x):
		return _guide_time - _start_time
	return line._view_start - _start_time


func motion(line: Control, point: Vector2) -> Vector2:
	var scroll := line.get_parent() as ScrollContainer
	_last_y = INF
	if scroll == null or line.rows.is_empty():
		return point
	var y: float = point.y - scroll.scroll_vertical
	var margin: float = line.row_height * 0.5
	var direction := 0
	if y >= scroll.size.y - margin and y > _start_y + 2:
		direction = 1
	elif y < line.HEADER + margin and y < _start_y - 2:
		direction = -1
	if direction == 0:
		return point
	# ガイドは送る前の行。ボタンを離すだけではもう一段動かさない。
	_last_y = y
	point.y = scroll.scroll_vertical + clampf(y, line.HEADER + 1, scroll.size.y - 1)
	if _frame == Engine.get_process_frames():
		return point
	_frame = Engine.get_process_frames()
	var top := scroll.scroll_vertical
	var next := maxi(0, top + roundi(direction * line.row_height))
	if direction > 0:
		var last: int = line.rows.back().layer
		var needed: int = line._row_at(point) + 1 + Layers.SPARE_ROWS
		# 展開した項目行を段数に含めない。
		var add := mini(needed - line.rows.size(), Layers.LAYER_HARD_MAX - last)
		if add > 0:
			line.append_blank_layers(add)
			_extra = true
			line.refresh_height()
			_pending = next
			_revision += 1
			_after_resize(scroll, top, _revision)
			return point
	scroll.scroll_vertical = next
	return point


func _after_resize(scroll: ScrollContainer, top: int, revision: int) -> void:
	# ScrollContainer の再配置が済んでから増えた分まで送る。
	var bar := scroll.get_v_scroll_bar()
	if bar.max_value - bar.page < _pending:
		await bar.changed
	if revision != _revision:
		return
	if _pending >= 0 and is_instance_valid(scroll) and scroll.scroll_vertical == top:
		scroll.scroll_vertical = _pending
	_pending = -1


func release(line: Control, point: Vector2) -> Vector2:
	if absf(point.y - line._scroll_y() - _last_y) < 2.0:
		point.y = line._band_point.y
	return point


func finish(line: Control) -> void:
	_revision += 1
	_pending = -1
	_last_y = INF
	if _extra:
		_extra = false
		line.sync_rows()
		line.refresh_height()
