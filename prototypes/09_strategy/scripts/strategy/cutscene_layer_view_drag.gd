# レイヤー編集の右ボタン操作。押下位置で対象を決め、離すまで維持する。
extends RefCounted

enum Mode { SCROLL, SCALE, HEIGHT }
const HEIGHTS := [24.0, 32.0, 48.0]
const SCALE_UNITS := 10000.0
var origin := Vector2.INF
var _mode := Mode.SCROLL
var _moved := false
var _scroll := 0.0
var _height := 0.0
var _first_pending := -1.0
var _pending_shot := {}
var _pending_line: Control
var _pending_scroll: ScrollContainer
var _original_scale := 0.0
var _start := 0.0
var _panel_origin := Vector2.ZERO
var _panned := false
var _pixels_per_frame := 1.0
var _extent := 0.0
var _original_level := -1


# 焦点が外れただけなら縦幅の復元を残し、シーン退出時は再入場より先に外す。
func cancel() -> void:
	origin = Vector2.INF
	_discard_stale_height()


func handle(line: Control, event: InputEvent) -> bool:
	if origin == Vector2.INF:
		if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_RIGHT or not event.pressed:
			return false
		if line.dragging or line.marker_drag >= 0 or not line._band_id.is_empty() or line._box_from != Vector2.INF or line._key_range_start >= 0.0:
			return true
		line.grab_focus()
		origin = event.position
		_panel_origin = origin + line.position
		_panned = false
		_scroll = line._scroll_y()
		_start = line._view_start
		_pixels_per_frame = line._timeline_width() / (line._visible_duration() * line.FPS)
		_moved = false
		_mode = Mode.SCROLL
		if event.ctrl_pressed and origin.y >= _scroll + line.HEADER and line.workbench._display == 0:
			_mode = Mode.HEIGHT if origin.x < line.LABELS else Mode.SCALE
			_height = line.row_height
			_original_scale = line._drag_scale
			_original_level = line._scale_level
			_extent = line._extent
		return true
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel()
		return true
	if event is InputEventMouseMotion:
		if not event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			cancel()
			return false
		var delta: Vector2 = event.position + line.position - _panel_origin
		_moved = _moved or delta.length() >= 4.0
		if _moved:
			_drag(line, delta)
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		var start := origin
		cancel()
		if not _moved and start.distance_to(event.position) < 4.0:
			if line.workbench._display != 0 or not line._open_row_menu(start, event.ctrl_pressed, _mode == Mode.SCALE):
				line.workbench._panel_layout.open_menu("timeline")
	return true


func _drag(line: Control, delta: Vector2) -> void:
	var scroll := line.get_parent() as ScrollContainer
	match _mode:
		Mode.SCROLL:
			# 左右はフレーム単位、上下は行単位。押下時点からの差で折り返しも扱う。
			var frames := int(snappedf(delta.x / _pixels_per_frame, 0.0000001))
			var target := clampf(_start - frames / line.FPS, 0.0, line.scroll_length() - line._visible_duration())
			if (_panned or frames != 0) and target != line._view_start:
				_panned = true
				line.scroll_to_time(target)
			if scroll:
				scroll.scroll_vertical = roundi(_scroll - int(delta.y / line.row_height) * line.row_height)
		Mode.HEIGHT:
			var distance: float = origin.y - _scroll - line.HEADER
			var height := roundf(_height * _ratio(distance, delta.y))
			_set_height(line, clampf(height, HEIGHTS.front(), HEIGHTS.back()), _scroll / _height)
		Mode.SCALE:
			_scale(line, delta.x)


# 目盛り左端・段の上端を基準に、端を越えても距離を1px以上にする。
func _ratio(distance: float, delta: float) -> float:
	return maxf(1.0, distance + delta) / maxf(1.0, distance)


func _scale(line: Control, delta: float) -> void:
	var ratio := _ratio(origin.x - line.LABELS, delta)
	var units := roundf(_pixels_per_frame * SCALE_UNITS * ratio)
	var scale := clampf(units, 20.0, 200000.0) / SCALE_UNITS
	line._view_start = _start
	line._extent = _extent
	# 全体表示が倍率の範囲外でも、押下位置への折り返しと拡縮方向を守る。
	if (scale - _pixels_per_frame) * delta <= 0.0:
		line._scale_level = _original_level
		line._drag_scale = _original_scale
	else:
		line._drag_scale = scale
		line._scale_level = line.ScaleBar.nearest(scale)
		line._extent = maxf(_extent, line._visible_duration())
	line.clamp_view()
	line.queue_redraw()


# メニューはドラッグで得た中間値からも次の段階に移る。
func _next_height(height: float, step: int) -> float:
	for value: float in HEIGHTS:
		if step > 0 and value > height:
			return value
	for index in range(HEIGHTS.size() - 1, -1, -1):
		if step < 0 and HEIGHTS[index] < height:
			return HEIGHTS[index]
	return height


func can_step_height(line: Control, step: int) -> bool:
	return origin == Vector2.INF and _next_height(line.row_height, step) != line.row_height


func step_height(line: Control, step: int) -> void:
	if can_step_height(line, step):
		_discard_stale_height()
		var first: float = _first_pending if _first_pending >= 0 else line._scroll_y() / line.row_height
		_set_height(line, _next_height(line.row_height, step), first)


func _set_height(line: Control, height: float, first: float) -> void:
	if line.row_height == height:
		return
	line.row_height = height
	line.refresh_height()
	var scroll := line.get_parent() as ScrollContainer
	if scroll != _pending_scroll:
		_clear_height()
	if scroll:
		# 同じフレームの入力をまとめ、新しい高さで再配置されたときに戻す。
		_first_pending = first
		_pending_shot = line.workbench.shot
		_pending_line = line
		_pending_scroll = scroll
		if not scroll.sort_children.is_connected(_apply_height):
			scroll.sort_children.connect(_apply_height)
		scroll.queue_sort()


# タイムラインを使い回しても、予約は変更元のシーンだけに適用する。
func _discard_stale_height() -> void:
	if _first_pending < 0:
		return
	if not is_instance_valid(_pending_line) or not is_instance_valid(_pending_scroll) or _pending_line.get_parent() != _pending_scroll:
		_clear_height()
	elif not is_instance_valid(_pending_line.workbench) or not is_same(_pending_shot, _pending_line.workbench.shot):
		_clear_height()


# 作品の辞書自体は変更せず、予約が持つ参照だけを手放す。
func _clear_height() -> void:
	if is_instance_valid(_pending_scroll) and _pending_scroll.sort_children.is_connected(_apply_height):
		_pending_scroll.sort_children.disconnect(_apply_height)
	_first_pending = -1.0
	_pending_shot = {}
	_pending_line = null
	_pending_scroll = null


# 予約先を確認してから、再配置された高さで先頭段を復元する。
func _apply_height() -> void:
	_discard_stale_height()
	if _first_pending < 0:
		return
	var scroll := _pending_scroll
	var target: float = _first_pending * _pending_line.row_height
	# 最小高さの更新より先に古い範囲で再配置が走ることがある。
	var bar := scroll.get_v_scroll_bar()
	if bar.max_value < _pending_line.custom_minimum_size.y and bar.max_value - bar.page < target:
		return
	_clear_height()
	scroll.scroll_vertical = roundi(target)
