# マップギミックの台本の「タイムライン」（時間の線）。トラックを1行ずつ並べて描き、マウスで操作する。
#   上の目盛り：クリック・ドラッグで再生位置を動かす
#   棒：ドラッグで時間をずらす。右の端をドラッグで長さを変える
#   ◆（キーフレーム・雷の時刻）：ドラッグで時刻を動かす
#   行の名前：クリックでそのトラックを選ぶ
#   ホイール：時間を横に送る　Ctrl+ホイール：拡大縮小
extends Control

const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const ROW_H := 21
const RULER_H := 24
const LABEL_W := 170

var tool                      # tool_gimmick.gd
var font: Font
var px_per_sec := 24.0
var scroll := 0.0             # 左端の時刻（秒）
var scroll_row := 0
var _drag := ""               # "", "seek", "move", "end", "mark"
var _drag_track := -1
var _drag_mark: Array = []
var _drag_t0 := 0.0
var _drag_changed := false
var vbar: VScrollBar           # 行の数が多いときの縦のつまみ


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	vbar = VScrollBar.new()
	vbar.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	vbar.offset_left = -14
	vbar.offset_top = RULER_H
	vbar.step = 1
	vbar.value_changed.connect(func(v: float) -> void:
		scroll_row = int(v)
		queue_redraw())
	add_child(vbar)


func _process(_d: float) -> void:
	if vbar == null:
		return
	var visible_rows := maxi(1, int((size.y - RULER_H) / ROW_H))
	var n := _tracks().size()
	vbar.max_value = n
	vbar.page = visible_rows
	vbar.visible = n > visible_rows
	if scroll_row > maxi(0, n - visible_rows):
		scroll_row = maxi(0, n - visible_rows)
		vbar.value = scroll_row


func t_to_x(t: float) -> float:
	return LABEL_W + (t - scroll) * px_per_sec


func x_to_t(x: float) -> float:
	return maxf(0.0, (x - LABEL_W) / px_per_sec + scroll)


func _tracks() -> Array:
	return tool.tracks() if tool != null else []


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.10, 0.12))
	var trs := _tracks()
	# 行
	for r in range(scroll_row, trs.size()):
		var y := RULER_H + (r - scroll_row) * ROW_H
		if y > h:
			break
		var tr: Dictionary = trs[r]
		var sel: bool = r == tool.selected
		draw_rect(Rect2(0, y, w, ROW_H), Color(0.16, 0.18, 0.24) if sel else (Color(0.12, 0.13, 0.16) if r % 2 == 0 else Color(0.10, 0.11, 0.14)))
		var col := Schema.color(String(tr["type"]))
		draw_rect(Rect2(0, y, 5, ROW_H), col)
		var name := Schema.type_name(String(tr["type"]))
		if tr.has("sound"):
			name += "：" + String(tr["sound"])
		elif tr.has("preset"):
			name += "：" + {"dust": "土煙", "debris": "かけら"}.get(tr["preset"], tr["preset"])
		draw_string(font, Vector2(10, y + 15), name, HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 14, 14, Color(1, 1, 1, 0.95 if sel else 0.75))
		# 棒
		var sp := Schema.span(tr)
		if sp.x >= 0.0:
			var x0 := maxf(LABEL_W, t_to_x(sp.x))
			var x1 := t_to_x(sp.y)
			if x1 > LABEL_W:
				draw_rect(Rect2(x0, y + 4, maxf(3.0, x1 - x0), ROW_H - 8), Color(col, 0.55 if sel else 0.38))
				draw_rect(Rect2(x0, y + 4, maxf(3.0, x1 - x0), ROW_H - 8), Color(col, 0.9), false, 1.0)
				if tr["type"] in ["flood", "particles", "hazard", "terrain"]:
					draw_rect(Rect2(x1 - 3, y + 4, 3, ROW_H - 8), Color(1, 1, 1, 0.8))
		# ◆
		for m in Schema.marks(tr):
			var x := t_to_x(float(m[2]))
			if x < LABEL_W - 4 or x > w + 4:
				continue
			var cy := y + ROW_H / 2.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 5), Vector2(x + 5, cy), Vector2(x, cy + 5), Vector2(x - 5, cy)]),
				Color(1, 1, 1) if sel else col.lightened(0.3))
	# 名前の列の区切り
	draw_rect(Rect2(0, 0, LABEL_W, RULER_H), Color(0.13, 0.14, 0.17))
	draw_line(Vector2(LABEL_W, 0), Vector2(LABEL_W, h), Color(1, 1, 1, 0.2))
	# 目盛り
	draw_rect(Rect2(LABEL_W, 0, w - LABEL_W, RULER_H), Color(0.15, 0.16, 0.20))
	var step := 1.0 if px_per_sec >= 14 else 5.0
	var label_every := 5.0 if px_per_sec >= 14 else 10.0
	var t := floorf(scroll / step) * step
	while t_to_x(t) < w:
		var x := t_to_x(t)
		if x >= LABEL_W:
			var big := is_equal_approx(fmod(t, label_every), 0.0)
			draw_line(Vector2(x, RULER_H - (10 if big else 5)), Vector2(x, RULER_H), Color(1, 1, 1, 0.6))
			if big:
				draw_string(font, Vector2(x + 3, 14), "%d秒" % int(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))
				draw_line(Vector2(x, RULER_H), Vector2(x, h), Color(1, 1, 1, 0.05))
		t += step
	draw_string(font, Vector2(8, 16), "トラック", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	# 再生位置
	var px := t_to_x(tool.time if tool != null else 0.0)
	if px >= LABEL_W:
		draw_line(Vector2(px, 0), Vector2(px, h), Color(1, 0.35, 0.3), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px - 6, 0), Vector2(px + 6, 0), Vector2(px, 9)]), Color(1, 0.35, 0.3))


func _row_at(y: float) -> int:
	if y < RULER_H:
		return -1
	var r := int((y - RULER_H) / ROW_H) + scroll_row
	return r if r < _tracks().size() else -2


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if not mb.pressed:
				return
			var d := 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if mb.ctrl_pressed:
				var at := x_to_t(mb.position.x)
				px_per_sec = clampf(px_per_sec * (1.25 if d > 0 else 0.8), 4.0, 200.0)
				scroll = maxf(0.0, at - (mb.position.x - LABEL_W) / px_per_sec)
			elif mb.shift_pressed:
				scroll_row = clampi(scroll_row - int(d), 0, maxi(0, _tracks().size() - 1))
				vbar.value = scroll_row
			else:
				scroll = maxf(0.0, scroll - d * 60.0 / px_per_sec)
			queue_redraw()
			accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_press(mb.position)
		else:
			if _drag_changed:
				tool.edit_end()
			_drag = ""
			_drag_changed = false
		accept_event()
	elif event is InputEventMouseMotion and _drag != "":
		_motion((event as InputEventMouseMotion).position)
		accept_event()


func _press(p: Vector2) -> void:
	var r := _row_at(p.y)
	if r == -1:
		if p.x >= LABEL_W:
			_drag = "seek"
			tool.seek(x_to_t(p.x))
		return
	if r < 0:
		return
	tool.select(r)
	if p.x < LABEL_W:
		return
	var tr: Dictionary = _tracks()[r]
	# ◆ をつかむ
	for m in Schema.marks(tr):
		if absf(t_to_x(float(m[2])) - p.x) <= 7.0:
			_drag = "mark"
			_drag_track = r
			_drag_mark = m
			return
	var sp := Schema.span(tr)
	if sp.x >= 0.0:
		var x0 := t_to_x(sp.x)
		var x1 := t_to_x(sp.y)
		if absf(p.x - x1) <= 5.0 and tr["type"] in ["flood", "particles", "hazard", "terrain"]:
			_drag = "end"
			_drag_track = r
			return
		if p.x >= x0 and p.x <= x1:
			_drag = "move"
			_drag_track = r
			_drag_t0 = x_to_t(p.x)
			return
	# 何もない所：再生位置を動かす
	_drag = "seek"
	tool.seek(x_to_t(p.x))


func _motion(p: Vector2) -> void:
	var t := x_to_t(p.x)
	match _drag:
		"seek":
			tool.seek(t)
		"move":
			var dt := snappedf(t - _drag_t0, 0.1)
			if absf(dt) >= 0.1:
				_begin_change()
				Schema.shift(_tracks()[_drag_track], dt)
				_drag_t0 += dt
				tool.changed()
		"end":
			_begin_change()
			Schema.set_end(_tracks()[_drag_track], t)
			tool.changed()
		"mark":
			_begin_change()
			var tr: Dictionary = _tracks()[_drag_track]
			var list: String = _drag_mark[0]
			# 並べ替えで番号が変わるので、動かすキーそのものを覚えておく
			if list == "at":
				Schema.set_mark_time(tr, list, int(_drag_mark[1]), t)
			else:
				var key: Array = tr[list][int(_drag_mark[1])]
				Schema.set_mark_time(tr, list, int(_drag_mark[1]), t)
				_drag_mark[1] = tr[list].find(key)
			tool.changed()
	queue_redraw()


func _begin_change() -> void:
	if not _drag_changed:
		_drag_changed = true
		tool.edit_begin()
