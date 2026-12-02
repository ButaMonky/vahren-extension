# 再生位置とキーを表示する。目盛りをドラッグして、その場で絵を確認できる。
extends Control

const LABEL_SPACE := 122.0
const RULER := 25.0
const ROW := 23.0
const LANES := {"x": "位置 X", "y": "位置 Y", "rotation": "回転", "scale_x": "拡大 X", "scale_y": "拡大 Y", "extension": "槍の伸び"}

var maker
var _seeking := false

func _ready() -> void:
	custom_minimum_size.y = RULER + LANES.size() * ROW + 4
	mouse_default_cursor_shape = CURSOR_POINTING_HAND

func _width() -> float:
	return maxf(1.0, size.x - LABEL_SPACE - 18.0)

func _x(time: float) -> float:
	return LABEL_SPACE + time / maker.length_seconds() * _width()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#171f2a"))
	if maker == null or maker.draft.is_empty():
		return
	var font := get_theme_default_font()
	draw_string(font, Vector2(12, 17), "時間（秒）", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#b5c2d3"))
	var duration: float = maker.length_seconds()
	var divisions := clampi(int(size.x / 110.0), 2, 12)
	for tick in range(divisions + 1):
		var time := duration * float(tick) / divisions
		var x := _x(time)
		draw_line(Vector2(x, RULER), Vector2(x, size.y), Color("#364454"))
		draw_string(font, Vector2(minf(x + 3, size.x - 32), 17), "%.2f" % time, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#b5c2d3"))
	var row := 0
	for lane: String in LANES:
		var y := RULER + row * ROW
		if lane == maker.property:
			draw_rect(Rect2(0, y, size.x, ROW), Color("#243b50"))
		draw_string(font, Vector2(12, y + 16), LANES[lane], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d9e7f7"))
		var keys: Array = maker.lane_keys(lane)
		for index in keys.size():
			var center := Vector2(_x(float(keys[index][0])), y + ROW / 2)
			var color := Color("#f7c87b") if lane == maker.property and index == maker.key_index else Color("#78d9dc")
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -6), center + Vector2(6, 0),
				center + Vector2(0, 6), center + Vector2(-6, 0)]), color)
		draw_line(Vector2(0, y + ROW), Vector2(size.x, y + ROW), Color("#2e3948"))
		row += 1
	var cursor := _x(maker.playhead)
	draw_line(Vector2(cursor, 19), Vector2(cursor, size.y), Color("#ff9979"), 2.0)

func _seek_at(x: float) -> void:
	maker.seek((x - LABEL_SPACE) / _width() * maker.length_seconds())

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_seeking = false
		if not event.pressed:
			return
		maker.pause()
		var row := floori((event.position.y - RULER) / ROW)
		if row >= 0 and row < LANES.size():
			var lane: String = LANES.keys()[row]
			var keys: Array = maker.lane_keys(lane)
			if event.position.x < LABEL_SPACE:
				maker.select_property(lane)
				accept_event()
				return
			for index in keys.size():
				if absf(_x(float(keys[index][0])) - event.position.x) <= 7.0:
					maker.select_key(lane, index)
					accept_event()
					return
		_seeking = true
		_seek_at(event.position.x)
		accept_event()
	elif event is InputEventMouseMotion and _seeking:
		_seek_at(event.position.x)
		accept_event()
