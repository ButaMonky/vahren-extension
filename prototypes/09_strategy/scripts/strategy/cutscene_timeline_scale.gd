# AviUtl2 のレイヤー編集下端。時間軸の倍率と横位置だけを変更する。
extends Control

# 実機の同じ帯を28段階で測った幅から求めた、1コマあたりの画素数。
const SCALE := [0.003, 0.004, 0.005, 0.0075, 0.01, 0.015, 0.02, 0.03, 0.04, 0.05, 0.075,
	0.1, 0.15, 0.2, 0.3, 0.4, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 7.5, 10.0, 15.0, 20.0]
const SCALE_WIDTH := 96.0
const TRACK := 116.0
const RIGHT := 20.0
const INK := Color("606060")
enum Drag { NONE, SCALE_BARS, THUMB }

var line: Variant
var _drag := Drag.NONE
var _offset := 0.0
var _context := false
var _arrow := 0
var _repeat := Timer.new()


func setup(timeline: Control) -> void:
	name = &"StoryTimelineScale"
	line = timeline
	custom_minimum_size = Vector2(180, 20)
	line.draw.connect(queue_redraw)
	_repeat.one_shot = true
	add_child(_repeat)
	_repeat.timeout.connect(_advance)
	visibility_changed.connect(_release)


# 独立ウィンドウに付け替えた場合も新しい窓でボタンを解放する。
func _enter_tree() -> void:
	get_window().focus_exited.connect(_release)


func _exit_tree() -> void:
	_release()
	get_window().focus_exited.disconnect(_release)


# 「全体」など連続倍率のときも最寄りの青い目盛りを示す。
static func nearest(width: float) -> int:
	for i in range(SCALE.size() - 1):
		if width < sqrt(SCALE[i] * SCALE[i + 1]):
			return i
	return SCALE.size() - 1


func _thumb() -> Rect2:
	var width := maxf(1.0, size.x - TRACK - RIGHT)
	var span: float = line._visible_duration()
	var length: float = line.scroll_length()
	var grip := clampf(width * span / length, 6.0, width)
	var ratio: float = line._view_start / (length - span) if length > span else 0.0
	return Rect2(TRACK + (width - grip) * ratio, 4, grip, 12)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	var level: int = line.scale_level()
	for i in SCALE.size():
		draw_rect(Rect2(6 + i * 3, 2, 2, 16), Color("60a0ff") if i <= level else Color("204080"))
	for side in [-1, 1]:
		var x := 101.0 if side < 0 else size.x - 5.0
		draw_colored_polygon(PackedVector2Array([Vector2(x, 10), Vector2(x - side * 9, 3), Vector2(x - side * 9, 17)]), INK)
	draw_rect(_thumb(), INK)


# 青い倍率を操作できる部分にだけ実機と同じ案内を出す。
func _get_tooltip(point: Vector2) -> String:
	if line == null or _drag != Drag.NONE or _arrow != 0 or _context:
		return ""
	var scale_area := Rect2(0, 0, minf(size.x, SCALE_WIDTH), size.y)
	return "レイヤー表示の拡大率を変更" if scale_area.has_point(point) else ""


func _slide(x: float) -> void:
	if _drag == Drag.SCALE_BARS:
		line.set_scale_level(clampi(floori((x - 6) / 3), 0, SCALE.size() - 1))
	elif _drag == Drag.THUMB:
		var travel := size.x - TRACK - RIGHT - _thumb().size.x
		if travel > 0.0:
			line.scroll_to_time((x - TRACK - _offset) / travel * (line.scroll_length() - line._visible_duration()))


# 横矢印の押下中は100コマずつ送る。
func _advance(first := false) -> void:
	if _arrow == 0:
		return
	var before: float = line._view_start
	# 端に当たって表示が動かないときは、再生追従を止めない。
	var last := maxf(0.0, line.scroll_length() - line._visible_duration())
	var target := clampf(before + _arrow * 100.0 / line.FPS, 0.0, last)
	if target == before:
		return
	line.scroll_to_time(target)
	if not is_equal_approx(before, line._view_start):
		_repeat.start(0.52 if first else 0.033)


func _release() -> void:
	_context = false
	_repeat.stop()
	_arrow = 0
	_drag = Drag.NONE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_context = _drag == Drag.NONE and _arrow == 0 and event.position.x < SCALE_WIDTH
		elif _context:
			_context = false
			if Rect2(Vector2.ZERO, size).has_point(event.position) and event.position.x < SCALE_WIDTH:
				preload("cutscene_ruler_menu.gd").open(line)
		else:
			return
	elif event is InputEventMouseMotion and _drag != Drag.NONE:
		_slide(event.position.x)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var x: float = event.position.x
		var thumb := _thumb()
		if not event.pressed:
			_slide(x)
			_release()
		elif x < SCALE_WIDTH:
			_drag = Drag.SCALE_BARS
			_slide(x)
		elif x < TRACK or x >= size.x - RIGHT:
			_arrow = -1 if x < TRACK else 1
			_advance(true)
		elif x >= thumb.position.x and x < thumb.end.x:
			_drag = Drag.THUMB
			_offset = x - thumb.position.x
		else:
			line.scroll_to_time(line._view_start + (-1 if x < thumb.position.x else 1) * line._visible_duration())
	else:
		return
	accept_event()
