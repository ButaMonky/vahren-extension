# 時間制御編集の独立パネル。内部のキーは時間、値の順のまま扱う。
# 物全体の時間制御（制御点をいくつでも持つ1本の曲線）を編集する形と、
# 以前からのキー区間の曲線（ゆっくり始まる等）を編集する形の2つを持つ。
#
# 見た目と操作は AviUtl2 2.1.21a の時間制御編集（Component::EffectTimeSettingControl）に合わせる。
# 静的解析で読んだ所（aviutl2-ghidra の FUN_14006b610 描画・FUN_14006c0f0 制御点・FUN_1400696b0 当たり判定・
# FUN_140068690 押下・FUN_1400688c0 ドラッグ・FUN_140069400 / FUN_140069500 吸着）：
#   - 横が時間（左が開始）、縦が値（下が開始値）。周りの余白は 10px。説明書の「横軸が値軸」とは逆で、本体の描き方に合わせた。
#   - 色は style.conf の名前の色（下の定数）。
#   - マウスが乗った部分（つかんでいる間も）を塗った丸で強調し、その点の取っ手の線を明るくする。
extends "res://scripts/editor/motion_ease_editor.gd"

signal context_requested
# 物全体の時間制御を編集した（ドラッグ中は何度も届く）。点は [時間, 値, 時間の速さ, 値の速さ] の並び。
signal points_edited(points: Array)
# 何も無い所を押した・押したまま動かした。at は時間の割合（0〜1）。再生位置をそこへ動かす。
signal seek_requested(at: float)

const TimeCurve := preload("cutscene_time_curve.gd")
const LEVELS := [50, 75, 100, 125, 150, 200, 250, 300, 400, 500, 600, 800]
# 吸着の距離（画面上 px）。レイヤー編集・プレビューと同じ 8px（ghidra-findings.md）。時間制御の値は推定。
const SNAP := 8.0
# 制御点の大きさ（style.conf の AnchorPointSize）。点の半径はこの半分。
const ANCHOR_SIZE := 8.0
# 点や取っ手をつかめる距離（AnchorPointSize＋4）。
const GRAB := ANCHOR_SIZE + 4.0
# グラフの周りの余白（px）。
const MARGIN := 10.0
# 右クリックのオプション「中間点の位置を表示」「中間点の時間を表示」の既定値。
# AviUtl2 の system 設定 DisplaySectionPosition=1・DisplaySectionTime=1（どちらも有効）に合わせる。
const SHOW_POSITION_DEFAULT := true
const SHOW_TIME_DEFAULT := true
# style.conf の色。
const BACKGROUND := Color("202020") # Background：グラフの外
const GROUPING := Color("383838") # Grouping：グラフの中
const BORDER := Color("909090") # Border：グラフの枠
const GUIDE := Color(0x90 / 255.0, 0x90 / 255.0, 0x90 / 255.0, 0.5) # Border を半分の濃さにした色：中央の点線・中間点の線
const FRAME_CURSOR := Color(0xc8 / 255.0, 0x30 / 255.0, 0x30 / 255.0, 0xe0 / 255.0) # FrameCursor：再生位置
const ANCHOR := Color("c0c0c0") # Anchor：曲線・制御点・取っ手の線
const ANCHOR_IN := Color("a0ffa0") # AnchorIn：点から後ろへ出る取っ手
const ANCHOR_OUT := Color("ffa0a0") # AnchorOut：点へ前から入る取っ手
const ANCHOR_SELECT := Color("c8c8c8") # AnchorSelect：マウスが乗った点と、その点の取っ手の線
# 中間点の位置と時間を両方表示したときの交点の丸の直径（AnchorPointSize×係数）。【推定】係数は本体の定数で読めなかった。
const SECTION_MARK := 6.0
# マウスが乗っている部分の種類（AviUtl2 の番号と同じ並び）。
enum Part {NONE, END, POINT, IN, OUT}

# 物全体の時間制御の内容を返す関数。空の辞書を返すと、以前の区間の形で動く。
#   {"points": 点の並び, "link": リンク中か, "ratios": 中間点の時間の割合, "values": 中間点の値の割合,
#    "playhead": 再生位置の割合（物の外なら負）, "locked": 編集不可, "length": 物の長さ（秒）, "fps": 1秒のコマ数}
var points_model := Callable()
# 中間点の位置（横の線）を描くか。
var show_section_position := SHOW_POSITION_DEFAULT
# 中間点の時間（縦の線）を描くか。
var show_section_time := SHOW_TIME_DEFAULT


func set_section_display(position_shown: bool, time_shown: bool) -> void:
	show_section_position = position_shown
	show_section_time = time_shown
	_graph.queue_redraw()


# 物全体の時間制御の編集を、外の Ease から受け付ける。
func edit_points(points: Array) -> void:
	if not _drag_changed:
		_drag_changed = true
		edit_started.emit()
	points_edited.emit(points.duplicate(true))


class TimeGraph extends CurveGraph:
	var level := 2
	var horizontal := true
	var offset := Vector2.ZERO
	var _right := false
	var _moving := false
	var _start := Vector2.ZERO
	var _initial := Vector2.ZERO
	var _work: Array = []
	# つかんでいる物。"" / "seek"（再生位置）/ "end"（始点・終点の値）/ "point" / "midpoint"（リンク中）/ "in" / "out"
	var _grab := ""
	var _grab_index := -1
	# つかんだときの点の並びと押した位置。ドラッグ中はここからの移動量で作り直す（AviUtl2 と同じ）。
	var _base: Array = []
	var _press := Vector2.ZERO
	# 点の中心より後ろ（画面の右）をつかんだか。リンク中の Shift＋移動でどちら側をまとめて動かすかに使う。
	var _later := false
	# マウスが乗っている部分。つかんでいる間はつかんだ部分のまま。
	var hover_part: int = Part.NONE
	var hover_index := -1

	func _init() -> void:
		super()
		clip_contents = true
		tooltip_text = "横は時間、縦は値。Ctrl＋ホイールで拡大・縮小、右ドラッグでスクロール"
		resized.connect(_limit)
		focus_exited.connect(_cancel_pan)
		mouse_exited.connect(_leave)

	func _extent() -> Vector2:
		var factor := float(LEVELS[level]) / 100.0
		return (size - Vector2.ONE * MARGIN * 2.0).max(Vector2.ONE) * Vector2(factor, 1.0 if horizontal else factor)

	func _limit() -> void:
		var bound := ((_extent() - size + Vector2.ONE * MARGIN * 2.0) / 2).max(Vector2.ZERO)
		offset = offset.clamp(-bound, bound)
		queue_redraw()

	func zoom(index: int, anchor: Vector2, x_only: bool) -> void:
		var local := (anchor - size / 2 - offset) / _extent()
		level = clampi(index, 0, LEVELS.size() - 1)
		horizontal = x_only
		offset = anchor - size / 2 - local * _extent()
		_limit()

	func _plot_rect() -> Rect2:
		var extent := _extent()
		return Rect2((size - extent) / 2 + offset, extent)

	# p は (時間, 値)。横が時間、縦が値（上ほど大きい）。
	func plot_position(p: Vector2) -> Vector2:
		var rect := _plot_rect()
		return rect.position + Vector2(p.x, 1.0 - p.y) * rect.size

	func to_curve(point: Vector2) -> Vector2:
		var rect := _plot_rect()
		var uv := (point - rect.position) / rect.size
		return Vector2(uv.x, 1.0 - uv.y)

	func _move_handle(point: Vector2) -> void:
		ease.drag_to(_drag_handle, to_curve(point).clamp(Vector2.ZERO, Vector2.ONE))

	func _cancel_pan() -> void:
		_finish_points()
		_right = false
		_moving = false
		mouse_default_cursor_shape = Control.CURSOR_CROSS

	func _leave() -> void:
		if _grab.is_empty():
			_set_hover(Part.NONE, -1)

	func data() -> Dictionary:
		if ease == null or not ease.points_model.is_valid():
			return {}
		var result: Variant = ease.points_model.call()
		return result if result is Dictionary else {}

	# 取っ手の位置。side は "out"（後ろへ出る側）か "in"（前から入る側）。
	func handle_position(points: Array, index: int, side: String) -> Vector2:
		var p: Array = points[index]
		var sign := 1.0 if side == "out" else -1.0
		return Vector2(float(p[0]) + sign * float(p[2]), float(p[1]) + sign * float(p[3]))

	# 画面の点に一番近い部分 [種類, 点の番号]。GRAB px より遠ければ [Part.NONE, -1]。
	# AviUtl2 と同じく、点ごとに出る取っ手・入る取っ手・点の順で見て、より近い物に替える。
	func hit(point: Vector2, points: Array) -> Array:
		var best := GRAB
		var found := [Part.NONE, -1]
		var last := points.size() - 1
		for i in points.size():
			if i < last:
				var out := plot_position(handle_position(points, i, "out")).distance_to(point)
				if out < best:
					best = out
					found = [Part.OUT, i]
			if i > 0:
				var inside := plot_position(handle_position(points, i, "in")).distance_to(point)
				if inside < best:
					best = inside
					found = [Part.IN, i]
			var center := plot_position(Vector2(points[i][0], points[i][1])).distance_to(point)
			if center < best:
				best = center
				found = [Part.END if i == 0 or i == last else Part.POINT, i]
		return found

	# 画面の点に近い制御点（間の点）の番号。無ければ -1。
	func point_at(point: Vector2, points: Array) -> int:
		var found := hit(point, points)
		return found[1] if found[0] == Part.POINT else -1

	func _set_hover(part: int, index: int) -> void:
		if part != hover_part or index != hover_index:
			hover_part = part
			hover_index = index
			queue_redraw()

	func _points_input(event: InputEvent, model_data: Dictionary) -> bool:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				_finish_points()
				return true
			_finish_points()
			var found := hit(event.position, model_data.points)
			_set_hover(found[0], found[1])
			_work = model_data.points.duplicate(true)
			_base = model_data.points.duplicate(true)
			_press = event.position
			grab_focus()
			var link: bool = model_data.get("link", false)
			match found[0]:
				Part.NONE:
					# 何も無い所は再生位置の移動（ロック中でも動かせる）。
					_grab = "seek"
					_seek(event.position)
				Part.END:
					# リンク中は始点・終点を動かせない。
					_grab = "" if link or model_data.get("locked", false) else "end"
				Part.POINT:
					if not model_data.get("locked", false):
						_grab = "midpoint" if link else "point"
						_later = event.position.x >= roundf(plot_position(Vector2(_base[found[1]][0], _base[found[1]][1])).x)
				Part.IN, Part.OUT:
					if not model_data.get("locked", false):
						_grab = "in" if found[0] == Part.IN else "out"
			_grab_index = found[1]
			return true
		if event is InputEventMouseMotion:
			if _grab.is_empty():
				var found := hit(event.position, model_data.points)
				_set_hover(found[0], found[1])
				return false
			if _grab == "seek":
				_seek(event.position)
			else:
				_drag_points(event.position, model_data, event.shift_pressed)
			return true
		return false

	func _seek(point: Vector2) -> void:
		ease.seek_requested.emit(clampf(to_curve(point).x, 0.0, 1.0))

	func _drag_points(point: Vector2, model_data: Dictionary, shift := false) -> void:
		var rect := _plot_rect()
		var delta := point - _press
		_work = _base.duplicate(true)
		var p: Array = _work[_grab_index]
		var base: Array = _base[_grab_index]
		var last := _work.size() - 1
		match _grab:
			"point":
				# Shift は縦か横の動きの大きい方だけにそろえる。
				if shift:
					if absf(delta.x) < absf(delta.y):
						delta.x = 0.0
					else:
						delta.y = 0.0
				var at := float(base[0]) + delta.x / rect.size.x
				var value := float(base[1]) - delta.y / rect.size.y
				at = _snap_time(at, model_data)
				value = _snap_value(value, model_data)
				var low := float(_base[_grab_index - 1][0]) + TimeCurve.MIN_GAP
				var high := float(_base[_grab_index + 1][0]) - TimeCurve.MIN_GAP
				if high < low:
					low = (low + high) * 0.5
					high = low
				p[0] = clampf(at, low, high)
				p[1] = clampf(value, 0.0, 1.0)
			"end":
				p[1] = clampf(_snap_value(float(base[1]) - delta.y / rect.size.y, model_data), 0.0, 1.0)
			"midpoint":
				# リンク中は中間点の時間だけを動かす。Shift でつかんだ側の点もまとめて動かす。
				var shift_by := delta.x / rect.size.x
				var group := _group(shift)
				var low := float(_base[group[0] - 1][0]) + TimeCurve.MIN_GAP - float(_base[group[0]][0])
				var high := float(_base[group[-1] + 1][0]) - TimeCurve.MIN_GAP - float(_base[group[-1]][0])
				shift_by = clampf(shift_by, minf(low, 0.0), maxf(high, 0.0))
				for i: int in group:
					_work[i][0] = float(_base[i][0]) + shift_by
			"in", "out":
				var sign := 1.0 if _grab == "out" else -1.0
				var speed := Vector2(float(base[2]) + sign * delta.x / rect.size.x, float(base[3]) - sign * delta.y / rect.size.y)
				# Shift は画面で短い方の成分を 0 にして、取っ手を水平か垂直にする。
				if shift:
					if absf(speed.x * rect.size.x) < absf(speed.y * rect.size.y):
						speed.x = 0.0
					else:
						speed.y = 0.0
				speed = _limit_speed(float(p[0]), float(p[1]), speed, _grab_index, last)
				p[2] = speed.x
				p[3] = speed.y
		ease.edit_points(_work)
		queue_redraw()

	# 取っ手が 0〜1 の外へ出ないように速さを収める（AviUtl2 と同じ。間の点は両側の取っ手のうち狭い方に合わせる）。
	static func _limit_speed(at: float, value: float, speed: Vector2, index: int, last: int) -> Vector2:
		var vx := maxf(speed.x, 0.0)
		if index == 0:
			return Vector2(minf(vx, 1.0), clampf(value + speed.y, 0.0, 1.0) - value)
		if index == last:
			return Vector2(minf(vx, 1.0), value - clampf(value - speed.y, 0.0, 1.0))
		var ahead := clampf(at + vx, 0.0, 1.0) - at
		var behind := at - clampf(at - vx, 0.0, 1.0)
		var up := clampf(value + speed.y, 0.0, 1.0) - value
		var down := value - clampf(value - speed.y, 0.0, 1.0)
		return Vector2(minf(ahead, behind), up if absf(up) < absf(down) else down)

	# リンク中に時間を一緒に動かす点の番号。ふだんはつかんだ点だけ。
	# Shift を押しているときは、つかんだ側の点を全部（AviUtl2 の説明書「選択点以前以降が移動」）。
	# どちら側かは、点の中心より右（後ろ）を押したか左（前）を押したかで決める（本体も押した位置と点の中心を比べている）。
	func _group(shift: bool) -> Array:
		if not shift:
			return [_grab_index]
		if _later:
			return range(_grab_index, _base.size() - 1)
		return range(1, _grab_index + 1)

	# 時間の吸着先：再生位置と、「中間点の時間を表示」が有効なら中間点の時間（画面上で SNAP px 以内）。
	func _snap_time(at: float, model_data: Dictionary) -> float:
		var targets: Array = []
		if float(model_data.get("playhead", -1.0)) >= 0.0:
			targets.append(float(model_data.playhead))
		if ease.show_section_time:
			targets.append_array(model_data.get("ratios", []))
		return _nearest(at, targets, func(t: float) -> float: return plot_position(Vector2(t, 0.0)).x)

	# 値の吸着先：0 か 1 の近い方、「中間点の位置を表示」が有効なら中間点の値、ほかの制御点の値。
	func _snap_value(value: float, model_data: Dictionary) -> float:
		var targets: Array = [0.0 if value < 0.5 else 1.0]
		if ease.show_section_position:
			targets.append_array(model_data.get("values", []))
		for i in _base.size():
			if i != _grab_index:
				targets.append(float(_base[i][1]))
		return _nearest(value, targets, func(v: float) -> float: return plot_position(Vector2(0.0, v)).y)

	func _nearest(value: float, targets: Array, screen: Callable) -> float:
		var best := SNAP
		var result := value
		var here: float = screen.call(value)
		for target: float in targets:
			var distance := absf(float(screen.call(target)) - here)
			if distance < best:
				best = distance
				result = target
		return result

	func _finish_points() -> void:
		# 空所を押しただけでも複製がある。次の対象を古い点で描かないよう、つかんだかにかかわらず破棄する。
		_work = []
		_base = []
		if _grab.is_empty():
			return
		var dragged := _grab != "seek"
		_grab = ""
		_grab_index = -1
		if dragged:
			ease.finish_drag()
		var found := hit(get_local_mouse_position(), data().get("points", []))
		_set_hover(found[0], found[1])

	func _gui_input(event: InputEvent) -> void:
		var model_data := data()
		if model_data.is_empty():
			_set_hover(Part.NONE, -1)
		elif not _right and not (event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT):
			if _points_input(event, model_data):
				accept_event()
				return
		if event is InputEventMouseButton:
			if event.ctrl_pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				if event.pressed and not _right and _drag_handle < 0 and _grab.is_empty():
					zoom(level + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1), event.position, horizontal)
				accept_event()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				if event.pressed and _drag_handle < 0 and _grab.is_empty():
					grab_focus()
					_right = true
					_start = event.position
					_initial = offset
				elif not event.pressed and _right:
					var click := not _moving
					_cancel_pan()
					if click:
						ease.context_requested.emit()
				accept_event()
				return
		if _right:
			if event is InputEventMouseMotion:
				if not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
					_cancel_pan()
					return
				if _moving or event.position.distance_to(_start) >= 4:
					_moving = true
					mouse_default_cursor_shape = Control.CURSOR_DRAG
					offset = _initial + event.position - _start
					_limit()
			accept_event()
			return
		if model_data.is_empty():
			super._gui_input(event)

	func _draw() -> void:
		var rect := _plot_rect()
		var mid := rect.get_center()
		draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
		draw_rect(rect, GROUPING)
		draw_rect(Rect2(rect.position + Vector2.ONE * 0.5, rect.size), BORDER, false, 1.0)
		draw_dashed_line(Vector2(mid.x, rect.position.y), Vector2(mid.x, rect.end.y), GUIDE, 1, 4)
		draw_dashed_line(Vector2(rect.position.x, mid.y), Vector2(rect.end.x, mid.y), GUIDE, 1, 4)
		var model_data := data()
		if not model_data.is_empty():
			_draw_points(model_data, rect)
			return
		var line := PackedVector2Array()
		var first := plot_position(Vector2.ZERO)
		var last := plot_position(Vector2.ONE)
		if ease._kind == "curve":
			var a := plot_position(ease.handle_at(0))
			var b := plot_position(ease.handle_at(1))
			for i in 129:
				line.append(first.bezier_interpolate(a, b, last, i / 128.0))
			for i in 2:
				var point := a if i == 0 else b
				draw_line(first if i == 0 else last, point, ANCHOR, 1.0, true)
				draw_arc(point, (ANCHOR_SIZE - 1.0) * 0.5, 0, TAU, 24, ANCHOR_IN if i == 0 else ANCHOR_OUT, 1.0, true)
		else:
			for i in 65:
				var t := i / 64.0
				if i == 64 and ease._kind == "step":
					line.append(plot_position(Vector2(1, 0)))
				line.append(plot_position(Vector2(t, Keys.ease_t(ease._kind, t, ease._handles))))
		draw_polyline(line, ANCHOR, 1, true)
		for p in [first, last]:
			draw_circle(p, ANCHOR_SIZE * 0.5, ANCHOR, true, -1, true)

	# 物全体の時間制御：中間点の線、再生位置、曲線、制御点と取っ手を描く（AviUtl2 と同じ順）。
	func _draw_points(model_data: Dictionary, rect: Rect2) -> void:
		var points: Array = _work if not _work.is_empty() else model_data.points
		_draw_sections(model_data, rect)
		var head := float(model_data.get("playhead", -1.0))
		if head >= 0.0:
			var x := roundf(rect.position.x + rect.size.x * head) + 0.5
			draw_line(Vector2(x, 0.0), Vector2(x, size.y), FRAME_CURSOR, 1)
		# 曲線は横 3px ごとの点を結ぶ（本体と同じ細かさ）。
		var line := PackedVector2Array()
		var steps := maxi(1, int(rect.size.x / 3.0))
		for i in steps + 1:
			var t := float(i) / steps
			line.append(plot_position(Vector2(t, TimeCurve.progress(points, t))))
		draw_polyline(line, ANCHOR, 1, true)
		var last := points.size() - 1
		for i in points.size():
			_draw_anchor(points, i, i < last, i > 0, Part.NONE)
		if hover_part != Part.NONE and hover_index >= 0 and hover_index <= last:
			# リンク中の始点・終点は動かせないので強調しない。
			if not (hover_part == Part.END and model_data.get("link", false)):
				_draw_anchor(points, hover_index, hover_index < last, hover_index > 0, hover_part)

	# 制御点1つ。点は塗った丸、取っ手は輪。取っ手の線は輪の手前で止める。
	# part が Part.NONE 以外なら、その点にマウスが乗っている：取っ手の線を明るくし、乗っている部分を塗った丸で強調する。
	func _draw_anchor(points: Array, index: int, outgoing: bool, incoming: bool, part: int) -> void:
		var p: Array = points[index]
		var center := plot_position(Vector2(p[0], p[1]))
		var out_handle := plot_position(handle_position(points, index, "out"))
		var in_handle := plot_position(handle_position(points, index, "in"))
		var reach := out_handle - center
		var stop := Vector2.ZERO
		if reach.length() >= ANCHOR_SIZE * 0.5:
			stop = reach * (1.0 - ANCHOR_SIZE * 0.5 / reach.length())
		var line_color := ANCHOR_SELECT if part != Part.NONE else ANCHOR
		draw_circle(center, ANCHOR_SIZE * 0.5, ANCHOR, true, -1, true)
		if incoming:
			draw_line(center - stop, center, line_color, 1.0, true)
			draw_arc(in_handle, (ANCHOR_SIZE - 1.0) * 0.5, 0, TAU, 24, ANCHOR_OUT, 1.0, true)
		if outgoing:
			draw_line(center + stop, center, line_color, 1.0, true)
			draw_arc(out_handle, (ANCHOR_SIZE - 1.0) * 0.5, 0, TAU, 24, ANCHOR_IN, 1.0, true)
		match part:
			Part.OUT:
				draw_circle(out_handle, (ANCHOR_SIZE + 1.0) * 0.5, ANCHOR_IN, true, -1, true)
			Part.IN:
				draw_circle(in_handle, (ANCHOR_SIZE + 1.0) * 0.5, ANCHOR_OUT, true, -1, true)
			Part.POINT, Part.END:
				draw_circle(center, (ANCHOR_SIZE + 2.0) * 0.5, ANCHOR_SELECT, true, -1, true)

	# 中間点の時間＝縦の線、中間点の位置＝横の線。両方を表示しているときは交点（中間点の時間と値）に丸を描く。
	# 文字は描かない（本体も線と丸だけ）。
	func _draw_sections(model_data: Dictionary, rect: Rect2) -> void:
		var ratios: Array = model_data.get("ratios", [])
		var values: Array = model_data.get("values", [])
		if ease.show_section_time:
			for ratio: float in ratios:
				var x := roundf(plot_position(Vector2(ratio, 0.0)).x) + 0.5
				draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), GUIDE, 1)
		if ease.show_section_position:
			for value: float in values:
				var y := roundf(plot_position(Vector2(0.0, value)).y) + 0.5
				draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), GUIDE, 1)
			if ease.show_section_time and ratios.size() == values.size():
				for i in ratios.size():
					draw_circle(plot_position(Vector2(ratios[i], values[i])), SECTION_MARK * 0.5, GUIDE, true, -1, true)


func _make_graph() -> CurveGraph:
	return TimeGraph.new()


# 右クリック「拡大表示」。AviUtl2 と同じく「横方向のみ」、区切り線、倍率の順。
func zoom_menu() -> PopupMenu:
	var view := _graph as TimeGraph
	var menu := PopupMenu.new()
	menu.add_check_item("横方向のみ", 0)
	menu.set_item_checked(0, view.horizontal)
	menu.add_separator()
	for i in LEVELS.size():
		menu.add_radio_check_item("%d%%" % LEVELS[i], i + 1)
		menu.set_item_checked(menu.get_item_index(i + 1), i == view.level)
	menu.id_pressed.connect(func(id: int):
		view.zoom(view.level if id == 0 else id - 1, view.size / 2, not view.horizontal if id == 0 else view.horizontal)
	)
	return menu
