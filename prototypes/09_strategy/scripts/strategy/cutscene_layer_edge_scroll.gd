# 帯本体を表示領域の端へ運ぶ操作。行を仮に足しても作品には書き込まない。
extends RefCounted

const Layers := preload("cutscene_layers.gd")
var _start_y := 0.0
var _last_y := INF
var _extra := false
var _frame := -1
var _pending := -1
var _revision := 0


func begin(line: Control, point: Vector2) -> void:
	_start_y = point.y - line._scroll_y()
	_last_y = INF
	_frame = -1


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
			for offset in range(1, add + 1):
				line.rows.append({"track": -1, "prop": "", "layer": last + offset, "members": [] as Array[int]})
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
	await scroll.get_tree().process_frame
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
