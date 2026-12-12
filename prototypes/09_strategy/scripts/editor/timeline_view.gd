# マップギミックの台本の「タイムライン」（時間の線）。トラックを1行ずつ並べて描き、マウスで操作する。
#   上の目盛り：クリック・ドラッグで再生位置を動かす
#   棒：ドラッグで時間をずらす。右の端をドラッグで長さを変える
#   ◆（キーフレーム・雷の時刻）：ドラッグで時刻を動かす
#   行の名前：クリックでそのトラックを選ぶ
#   ホイール：時間を横に送る　Ctrl+ホイール：拡大縮小
extends Control

const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const RulerScale := preload("res://scripts/editor/timeline_ruler.gd")
const ROW_H := 21
const RULER_H := 24
const LABEL_W := 170
const MAX_ZOOM := 1800.0
const EMPTY_TIMELINE_DURATION := 30.0
const FRAME_STEP := 1.0 / 30.0

var tool                      # tool_gimmick.gd
var font: Font
var display_mode := "bands"
var _fit_identity: Array = []
var _fit_on_resize := false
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
	resized.connect(func():
		if _fit_on_resize:
			fit_event(true))


func _process(_d: float) -> void:
	if vbar == null:
		return
	var visible_rows := maxi(1, int((size.y - RULER_H) / ROW_H))
	var n := _row_count()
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


# 全体の下見では、トラックの代わりにイベントごとに1行を使う。
func _is_ensemble() -> bool:
	return tool != null and tool.ensemble_preview


func _row_count() -> int:
	return tool.editor.gimmick_docs.size() if _is_ensemble() else _rows().size()


func set_display_mode(mode: String) -> void:
	if mode == display_mode:
		return
	display_mode = mode
	scroll_row = 0
	if vbar != null:
		vbar.set_value_no_signal(0)
	queue_redraw()


func fit_if_event_changed() -> void:
	if tool == null or tool.editor.map == null:
		return
	var identity := [tool.editor.map.get_instance_id(), "" if _is_ensemble() else tool._selected_path, _is_ensemble()]
	if identity == _fit_identity:
		return
	_fit_identity = identity
	fit_event()


func fit_event(keep_scroll_row := false) -> void:
	if size.x <= LABEL_W + 32:
		_fit_on_resize = true
		return
	var end := 0.0
	if _is_ensemble():
		for entry: Dictionary in tool.ensemble_rows():
			if not entry.pending:
				end = maxf(end, float(entry.end))
	else:
		for tr: Dictionary in _tracks():
			end = maxf(end, Schema.span(tr).y)
			for mark in Schema.marks(tr):
				end = maxf(end, float(mark[2]))
			for key in Schema.key_lists(tr):
				for point in tr[key]:
					end = maxf(end, float(point[0]))
	# 雷鳴だけの台本も、時刻がまだない間は秒の目盛りで開く。
	_fit_on_resize = end <= 0.0
	var content_duration := EMPTY_TIMELINE_DURATION if _fit_on_resize else maxf(0.5, end)
	var extent := content_duration * 1.05 + 0.1
	px_per_sec = clampf((size.x - LABEL_W - 18.0) / extent, 0.1, MAX_ZOOM)
	scroll = 0.0
	if not keep_scroll_row:
		scroll_row = 0
		if vbar != null:
			vbar.set_value_no_signal(0)
	queue_redraw()


# 項目のモードはトラックの下に、暗さや色合いを別の行として表示する。
func _rows() -> Array[Array]:
	var result: Array[Array] = []
	var tracks := _tracks()
	for i in tracks.size():
		result.append([i, ""])
		if display_mode == "keys":
			for property in Schema.key_lists(tracks[i]):
				result.append([i, property])
	return result


func _property_label(tr: Dictionary, property: String) -> String:
	for field in Schema.fields(String(tr.type)):
		if field.get("key") == property:
			return String(field.label)
	return property


func _marks_for(tr: Dictionary, property: String) -> Array:
	if not property.is_empty():
		var result: Array = []
		for i in tr[property].size():
			result.append([property, i, float(tr[property][i][0])])
		return result
	if display_mode == "keys" and not Schema.key_lists(tr).is_empty():
		return []
	return Schema.marks(tr)



func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.10, 0.12))
	if _is_ensemble():
		_draw_ensemble_rows(w, h)
	else:
		_draw_track_rows(w, h)
	_draw_ruler(w, h)


# 全体の時計を動かして読む帯。条件が必要なイベントは発動時刻が未定。
func _draw_ensemble_rows(w: float, h: float) -> void:
	var rows: Array[Dictionary] = tool.ensemble_rows()
	for i in range(scroll_row, rows.size()):
		var y := RULER_H + (i - scroll_row) * ROW_H
		if y > h:
			break
		var entry := rows[i]
		var sel: bool = i == tool.doc_i
		var col := Color("#9099ad") if entry.pending else Color("#77bcdf")
		_draw_row_background(y, w, i, sel)
		draw_rect(Rect2(0, y, 5, ROW_H), col)
		draw_string(font, Vector2(10, y + 15), entry.name, HORIZONTAL_ALIGNMENT_LEFT,
			LABEL_W - 14, 14, Color(1, 1, 1, 0.95 if sel else 0.75))
		if entry.pending:
			draw_string(font, Vector2(LABEL_W + 10, y + 15), "Lua条件待ち",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
			continue
		var x0 := maxf(LABEL_W, t_to_x(entry.start))
		var x1 := t_to_x(entry.end)
		if x1 >= LABEL_W:
			var bar := Rect2(x0, y + 4, maxf(3.0, x1 - x0), ROW_H - 8)
			draw_rect(bar, Color(col, 0.50 if sel else 0.31))
			draw_rect(bar, col, false, 1.0)


func _draw_row_background(y: float, w: float, row: int, selected: bool) -> void:
	var background := Color(0.12, 0.13, 0.16) if row % 2 == 0 else Color(0.10, 0.11, 0.14)
	draw_rect(Rect2(0, y, w, ROW_H), Color(0.16, 0.18, 0.24) if selected else background)


# 個別編集中のトラック・項目・キーを描く。
func _draw_track_rows(w: float, h: float) -> void:
	var trs := _tracks()
	var rows := _rows()
	for r in range(scroll_row, rows.size()):
		var y := RULER_H + (r - scroll_row) * ROW_H
		if y > h:
			break
		var track_index: int = rows[r][0]
		var property: String = rows[r][1]
		var tr: Dictionary = trs[track_index]
		var sel: bool = track_index == tool.selected
		_draw_row_background(y, w, r, sel)
		var col := Schema.color(String(tr["type"]))
		draw_rect(Rect2(0, y, 5, ROW_H), col if property.is_empty() else Color(col, 0.4))
		var name := Schema.type_name(String(tr["type"]))
		if tr.has("sound"):
			name += "：" + String(tr["sound"])
		elif tr.has("preset"):
			name += "：" + {"dust": "土煙", "debris": "かけら"}.get(tr["preset"], tr["preset"])
		var label_x := 10 if property.is_empty() else 24
		if not property.is_empty():
			name = _property_label(tr, property)
		draw_string(font, Vector2(label_x, y + 15), name, HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - label_x - 4, 14, Color(1, 1, 1, 0.95 if sel else 0.75))
		# 棒はトラック本体だけ。項目の行ではその項目に属するキーだけを描く。
		var sp := Schema.span(tr) if property.is_empty() else Vector2(-1, -1)
		if sp.x >= 0.0:
			var x0 := maxf(LABEL_W, t_to_x(sp.x))
			var x1 := t_to_x(sp.y)
			if x1 > LABEL_W:
				draw_rect(Rect2(x0, y + 4, maxf(3.0, x1 - x0), ROW_H - 8), Color(col, 0.55 if sel else 0.38))
				draw_rect(Rect2(x0, y + 4, maxf(3.0, x1 - x0), ROW_H - 8), Color(col, 0.9), false, 1.0)
				if tr["type"] in ["flood", "particles", "hazard", "terrain"]:
					draw_rect(Rect2(x1 - 3, y + 4, 3, ROW_H - 8), Color(1, 1, 1, 0.8))
		# ◆
		for m in _marks_for(tr, property):
			var x := t_to_x(float(m[2]))
			if x < LABEL_W - 4 or x > w + 4:
				continue
			var cy := y + ROW_H / 2.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 5), Vector2(x + 5, cy), Vector2(x, cy + 5), Vector2(x - 5, cy)]),
				Color(1, 1, 1) if sel else col.lightened(0.3))


# どちらの時間表示でも同じ目盛りと再生位置を使う。
func _draw_ruler(w: float, h: float) -> void:
	# 名前の列の区切り
	draw_rect(Rect2(0, 0, LABEL_W, RULER_H), Color(0.13, 0.14, 0.17))
	draw_line(Vector2(LABEL_W, 0), Vector2(LABEL_W, h), Color(1, 1, 1, 0.2))
	# 目盛り
	draw_rect(Rect2(LABEL_W, 0, w - LABEL_W, RULER_H), Color(0.15, 0.16, 0.20))
	var frame_rate := 1.0 / FRAME_STEP
	if tool != null and tool.editor != null:
		frame_rate = float(tool.editor.data.get("rules", {}).get("tick_rate", frame_rate))
	for mark in RulerScale.marks(scroll, x_to_t(w), px_per_sec, frame_rate):
		var x := t_to_x(mark.at)
		var caption: String = mark.text
		var labeled := not caption.is_empty()
		draw_line(Vector2(x, RULER_H - (10 if labeled else 5)), Vector2(x, RULER_H), Color(1, 1, 1, 0.6))
		if labeled:
			if x + 5 + font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= w:
				draw_string(font, Vector2(x + 3, 14), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))
			draw_line(Vector2(x, RULER_H), Vector2(x, h), Color(1, 1, 1, 0.05))
	var ruler_label := "トラック" if display_mode == "bands" else "トラック・項目"
	if _is_ensemble():
		ruler_label = "イベント"
	draw_string(font, Vector2(8, 16), ruler_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	# 再生位置
	var px := t_to_x(tool.time if tool != null else 0.0)
	if px >= LABEL_W:
		draw_line(Vector2(px, 0), Vector2(px, h), Color(1, 0.35, 0.3), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px - 6, 0), Vector2(px + 6, 0), Vector2(px, 9)]), Color(1, 0.35, 0.3))


func _row_at(y: float) -> int:
	if y < RULER_H:
		return -1
	var r := int((y - RULER_H) / ROW_H) + scroll_row
	return r if r < _rows().size() else -2


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if not mb.pressed:
				return
			var d := 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if mb.ctrl_pressed:
				_fit_on_resize = false
				var at := x_to_t(mb.position.x)
				px_per_sec = clampf(px_per_sec * (1.25 if d > 0 else 0.8), 0.1, MAX_ZOOM)
				scroll = maxf(0.0, at - (mb.position.x - LABEL_W) / px_per_sec)
			elif mb.shift_pressed:
				scroll_row = clampi(scroll_row - int(d), 0, maxi(0, _row_count() - 1))
				vbar.value = scroll_row
			else:
				_fit_on_resize = false
				scroll = maxf(0.0, scroll - d * 60.0 / px_per_sec)
			queue_redraw()
			# 拡大・スクロールで下にある物が変わるので、マウスを止めたままでもカーソルを合わせ直す。
			if _drag == "":
				update_cursor(mb.position)
			accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_press(mb.position)
		else:
			_release(mb.position)
		accept_event()
	elif event is InputEventMouseMotion and _drag != "":
		_motion((event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventMouseMotion:
		update_cursor((event as InputEventMouseMotion).position)


# 乗せた所でできる操作に合わせてカーソルの形を変える（docs/editor-cursor-rules.md）。
# ◆と帯の終わり＝左右の矢印、帯の中＝移動、それ以外＝ふつうの矢印。
const CURSORS := {"mark": Control.CURSOR_HSIZE, "end": Control.CURSOR_HSIZE, "move": Control.CURSOR_MOVE,
	"seek": Control.CURSOR_ARROW, "": Control.CURSOR_ARROW}
const HINTS := {"mark": "ドラッグで◆の時間を動かします", "end": "ドラッグで帯の終わりを動かします",
	"move": "ドラッグで帯ごと動かします（0.1秒刻み）", "seek": "クリック・ドラッグで再生位置を動かします。Ctrl+ホイールで拡大縮小", "": ""}


func update_cursor(p: Vector2) -> String:
	var hit := _hit(p)
	var kind := String(hit.kind)
	mouse_default_cursor_shape = CURSORS[kind]
	tooltip_text = HINTS[kind]
	if kind in ["move", "end"] and _tracks()[int(hit.track)].type == "hazard":
		tooltip_text = "ドラッグで当たり判定の時間を調整します（戦闘の1刻み単位）"
	return kind


# 押したときと乗せたときで同じ判定を使う。行は1回だけ求める。
# 返す値：{kind: "mark"/"end"/"move"/"seek"/"", track, mark, row}
func _hit(p: Vector2) -> Dictionary:
	if _is_ensemble():
		return {"kind": "seek" if p.x >= LABEL_W else ""}
	if p.y < RULER_H:
		return {"kind": "seek" if p.x >= LABEL_W else ""}
	var rows := _rows()
	var r := int((p.y - RULER_H) / ROW_H) + scroll_row
	if r >= rows.size():
		return {"kind": ""}
	var row: Array = rows[r]
	var track_index: int = row[0]
	var property: String = row[1]
	if p.x < LABEL_W:
		return {"kind": "", "track": track_index}
	var tr: Dictionary = _tracks()[track_index]
	for m in _marks_for(tr, property):
		if absf(t_to_x(float(m[2])) - p.x) <= 7.0:
			return {"kind": "mark", "track": track_index, "mark": m}
	var sp := Schema.span(tr) if property.is_empty() else Vector2(-1, -1)
	if sp.x >= 0.0:
		var x0 := t_to_x(sp.x)
		var x1 := t_to_x(sp.y)
		var end_margin := minf(5.0, (x1 - x0) * 0.5) if tr.type == "hazard" else 5.0
		if absf(p.x - x1) <= end_margin and tr["type"] in ["flood", "particles", "hazard", "terrain"]:
			return {"kind": "end", "track": track_index}
		if p.x >= x0 and p.x <= x1:
			return {"kind": "move", "track": track_index}
	return {"kind": "seek", "track": track_index}


func hit_kind(p: Vector2) -> String:
	return String(_hit(p).kind)


func _release(p := Vector2(-1, -1)) -> void:
	if _drag_changed:
		tool.edit_end()
	_drag = ""
	_drag_changed = false
	# 離した場所で判定し直す（行の名前や空白の上で離したら、移動のカーソルを残さない）。
	# 欄の外（左右上下どこでも）で離したら、ふつうの矢印にして説明も消す。
	if Rect2(Vector2.ZERO, size).has_point(p):
		update_cursor(p)
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		tooltip_text = ""


func _press(p: Vector2) -> void:
	var hit := _hit(p)
	if hit.has("track") and not _is_ensemble():
		tool.select(int(hit.track))
	elif _is_ensemble() and p.x < LABEL_W and p.y >= RULER_H:
		var row := int((p.y - RULER_H) / ROW_H) + scroll_row
		if row < _row_count():
			tool.select_event(row)
		return
	match String(hit.kind):
		"mark":
			_drag = "mark"
			_drag_track = int(hit.track)
			_drag_mark = hit.mark
		"end":
			_drag = "end"
			_drag_track = int(hit.track)
		"move":
			_drag = "move"
			_drag_track = int(hit.track)
			_drag_t0 = x_to_t(p.x)
			mouse_default_cursor_shape = Control.CURSOR_DRAG
		"seek":
			_drag = "seek"
			tool.seek(x_to_t(p.x))


func _motion(p: Vector2) -> void:
	var t := x_to_t(p.x)
	match _drag:
		"seek":
			tool.seek(t)
		"move":
			var track: Dictionary = _tracks()[_drag_track]
			var rate: int = tool.battle_tick_rate()
			var step := 1.0 / rate if track.type == "hazard" else 0.1
			var dt := snappedf(t - _drag_t0, step)
			if not is_zero_approx(dt):
				_begin_change()
				Schema.shift(track, dt, rate)
				_drag_t0 += dt
				tool.changed()
		"end":
			_begin_change()
			Schema.set_end(_tracks()[_drag_track], t, tool.battle_tick_rate())
			tool.changed()
		"mark":
			_move_mark(t)
	queue_redraw()


func _move_mark(t: float) -> void:
	var tr: Dictionary = _tracks()[_drag_track]
	var property: String = _drag_mark[0]
	var index: int = _drag_mark[1]
	if property in ["at", "object_change_at", "person_march_at", "deadline_change_at"]:
		_begin_change()
		Schema.set_mark_time(tr, property, index, t)
		tool.changed()
		return
	var points: Array = tr[property]
	var key: Array = points[index]
	var target := snappedf(t, FRAME_STEP if display_mode == "keys" else 0.1)
	if points.any(func(other): return is_equal_approx(float(other[0]), target)):
		return
	_begin_change()
	key[0] = target
	points.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	for i in points.size():
		if is_same(points[i], key):
			_drag_mark[1] = i
			break
	tool.changed()


func _begin_change() -> void:
	if not _drag_changed:
		_drag_changed = true
		tool.edit_begin()
