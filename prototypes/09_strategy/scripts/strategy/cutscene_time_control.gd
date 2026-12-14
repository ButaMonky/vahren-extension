# 時間制御編集の独立パネル。内部のキーは時間、値の順のまま扱う。
# 物全体の時間制御（制御点をいくつでも持つ1本の曲線）を編集する形と、
# 以前からのキー区間の曲線（ゆっくり始まる等）を編集する形の2つを持つ。
extends "res://scripts/editor/motion_ease_editor.gd"

signal context_requested
# 物全体の時間制御を編集した（ドラッグ中は何度も届く）。点は [時間, 値, 時間の速さ, 値の速さ] の並び。
signal points_edited(points: Array)
# 空いた所をダブルクリックした。at は時間の割合。
signal add_requested(at: float)

const TimeCurve := preload("cutscene_time_curve.gd")
const LEVELS := [50, 75, 100, 125, 150, 200, 250, 300, 400, 500, 600, 800]
# 吸着の距離（画面上 px）。レイヤー編集・プレビューと同じ 8px（ghidra-findings.md）。時間制御の値は推定。
const SNAP := 8.0
# 点や取っ手をつかめる距離（px）。
const GRAB := 7.0
# 右クリックのオプション「中間点の位置を表示」「中間点の時間を表示」の既定値。
# AviUtl2 の system 設定 DisplaySectionPosition=1・DisplaySectionTime=1（どちらも有効）に合わせる。
const SHOW_POSITION_DEFAULT := true
const SHOW_TIME_DEFAULT := true
# 中間点の表示の見た目。【未確認】AviUtl2 の実際の見た目（色・形・文字の大きさ）は実機で見ていない。
const SECTION_COLOR := Color("7a8a9a")
const SECTION_MARK_COLOR := Color("8fc7ef")
const SECTION_FONT_SIZE := 11

# 物全体の時間制御の内容を返す関数。空の辞書を返すと、以前の区間の形で動く。
#   {"points": 点の並び, "link": リンク中か, "ratios": 中間点の時間の割合, "playhead": 再生位置の割合（無ければ負）, "locked": 編集不可,
#    "length": 物の長さ（秒）, "fps": 1秒のコマ数}
var points_model := Callable()
# 中間点の位置（曲線の上の印）を描くか。
var show_section_position := SHOW_POSITION_DEFAULT
# 中間点の時間（横の点線とコマ数）を描くか。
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
	var _grab := ""
	var _grab_index := -1
	# つかんだときの点の並び。ドラッグ中はここから作り直す（Shift のまとめ移動を戻せるように）。
	var _base: Array = []
	# 点の中心より後ろ（画面の上）をつかんだか。Shift＋移動でどちら側をまとめて動かすかに使う。
	var _later := false

	func _init() -> void:
		super()
		clip_contents = true
		tooltip_text = "横は値、縦は時間。Ctrl＋ホイールで拡大・縮小、右ドラッグでスクロール"
		resized.connect(_limit)
		focus_exited.connect(_cancel_pan)

	func _extent() -> Vector2:
		var factor := float(LEVELS[level]) / 100.0
		return (size - Vector2(20, 20)).max(Vector2.ONE) * Vector2(factor, 1.0 if horizontal else factor)

	func _limit() -> void:
		var bound := ((_extent() - size + Vector2(20, 20)) / 2).max(Vector2.ZERO)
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

	func plot_position(p: Vector2) -> Vector2:
		var rect := _plot_rect()
		return rect.position + Vector2(p.y, 1.0 - p.x) * rect.size

	func _move_handle(point: Vector2) -> void:
		var rect := _plot_rect()
		var uv := ((point - rect.position) / rect.size).clamp(Vector2.ZERO, Vector2.ONE)
		ease.drag_to(_drag_handle, Vector2(1.0 - uv.y, uv.x))

	func _cancel_pan() -> void:
		_finish_points()
		_right = false
		_moving = false
		mouse_default_cursor_shape = Control.CURSOR_CROSS

	func data() -> Dictionary:
		if ease == null or not ease.points_model.is_valid():
			return {}
		var result: Variant = ease.points_model.call()
		return result if result is Dictionary else {}

	func to_curve(point: Vector2) -> Vector2:
		var rect := _plot_rect()
		var uv := (point - rect.position) / rect.size
		return Vector2(1.0 - uv.y, uv.x)

	# 画面の点に近い制御点（間の点）の番号。無ければ -1。
	func point_at(point: Vector2, points: Array) -> int:
		var best := GRAB
		var found := -1
		for i in range(1, points.size() - 1):
			var distance := plot_position(Vector2(points[i][0], points[i][1])).distance_to(point)
			if distance <= best:
				best = distance
				found = i
		return found

	# 取っ手の位置。side は "out"（後ろへ出る側）か "in"（前から入る側）。
	func handle_position(points: Array, index: int, side: String) -> Vector2:
		var p: Array = points[index]
		var sign := 1.0 if side == "out" else -1.0
		return Vector2(float(p[0]) + sign * float(p[2]), float(p[1]) + sign * float(p[3]))

	func _handle_at(point: Vector2, points: Array) -> Array:
		var best := GRAB
		var found := []
		for i in points.size():
			for side: String in ["out", "in"]:
				if (i == 0 and side == "in") or (i == points.size() - 1 and side == "out"):
					continue
				var distance := plot_position(handle_position(points, i, side)).distance_to(point)
				if distance <= best:
					best = distance
					found = [i, side]
		return found

	func _points_input(event: InputEvent, model_data: Dictionary) -> bool:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if model_data.get("locked", false):
				return true
			if event.pressed and event.double_click:
				_finish_points()
				var spot := to_curve(event.position)
				if point_at(event.position, model_data.points) < 0 and spot.x > 0.0 and spot.x < 1.0:
					ease.add_requested.emit(spot.x)
				return true
			if event.pressed:
				_work = model_data.points.duplicate(true)
				_base = model_data.points.duplicate(true)
				var index := point_at(event.position, _work)
				if index >= 0:
					_grab = "point"
					_grab_index = index
					# レイヤー編集の中間点と同じく、つかんだ位置が点のどちら側かで動かす側を決める（時間は上ほど後ろ）。
					_later = event.position.y < roundf(plot_position(Vector2(_work[index][0], _work[index][1])).y)
				else:
					var handle := _handle_at(event.position, _work)
					if handle.is_empty():
						return true
					_grab = handle[1]
					_grab_index = handle[0]
				grab_focus()
				return true
			_finish_points()
			return true
		if event is InputEventMouseMotion and not _grab.is_empty():
			_drag_points(event.position, model_data, event.shift_pressed)
			return true
		return false

	func _drag_points(point: Vector2, model_data: Dictionary, shift := false) -> void:
		var spot := to_curve(point)
		if _grab == "point":
			_work = _base.duplicate(true)
			var p: Array = _work[_grab_index]
			var group := _group(model_data, shift)
			var first: int = group[0]
			var last: int = group[-1]
			var at := _snap_time(spot.x, model_data, group)
			var value := _snap_value(spot.y)
			# まとめて動かす点が前後の動かない点（始点・終点を含む）を越えないようにする。
			var delta := at - float(_base[_grab_index][0])
			var low := float(_base[first - 1][0]) + TimeCurve.MIN_GAP - float(_base[first][0])
			var high := float(_base[last + 1][0]) - TimeCurve.MIN_GAP - float(_base[last][0])
			delta = clampf(delta, minf(low, 0.0), maxf(high, 0.0))
			for i: int in group:
				_work[i][0] = float(_base[i][0]) + delta
			p[1] = clampf(value, 0.0, 1.0)
		else:
			var p: Array = _work[_grab_index]
			var sign := 1.0 if _grab == "out" else -1.0
			p[2] = clampf(sign * (spot.x - float(p[0])), 0.0, 1.0)
			p[3] = clampf(sign * (spot.y - float(p[1])), -1.0, 1.0)
		ease.edit_points(_work)
		queue_redraw()

	# 時間を一緒に動かす点の番号。ふだんはつかんだ点だけ。
	# リンク中に Shift を押しているときは、つかんだ側の点を全部（AviUtl2 の説明書「選択点以前以降が移動」）。
	# 【未確認】どちら側を動かすかの決め方。ここではレイヤー編集の中間点と同じく、点のどちら側をつかんだかで決めた。
	func _group(model_data: Dictionary, shift: bool) -> Array:
		if not shift or not model_data.get("link", false):
			return [_grab_index]
		if _later:
			return range(_grab_index, _base.size() - 1)
		return range(1, _grab_index + 1)

	# 再生位置・中間点・ほかの制御点の時間に吸着する（画面上で SNAP px 以内）。
	func _snap_time(at: float, model_data: Dictionary, group: Array = []) -> float:
		var targets: Array = []
		if float(model_data.get("playhead", -1.0)) >= 0.0:
			targets.append(float(model_data.playhead))
		if not model_data.get("link", false):
			targets.append_array(model_data.get("ratios", []))
		for i in _base.size():
			if i != _grab_index and not group.has(i):
				targets.append(float(_base[i][0]))
		return _nearest(at, targets, func(t: float) -> float: return plot_position(Vector2(t, 0.0)).y)

	func _snap_value(value: float) -> float:
		var targets: Array = []
		for i in _work.size():
			if i != _grab_index:
				targets.append(float(_work[i][1]))
		return _nearest(value, targets, func(v: float) -> float: return plot_position(Vector2(0.0, v)).x)

	func _nearest(value: float, targets: Array, screen: Callable) -> float:
		var best := SNAP
		var result := value
		var here: float = screen.call(value)
		for target: float in targets:
			var distance := absf(float(screen.call(target)) - here)
			if distance <= best:
				best = distance
				result = target
		return result

	func _finish_points() -> void:
		# 空所を押しただけでも複製がある。次の対象を古い点で描かないよう、つかんだかにかかわらず破棄する。
		_work = []
		_base = []
		if _grab.is_empty():
			return
		_grab = ""
		_grab_index = -1
		ease.finish_drag()

	func _gui_input(event: InputEvent) -> void:
		var model_data := data()
		if not model_data.is_empty() and not _right and not (event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT):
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
		super._gui_input(event)

	func _draw() -> void:
		var rect := _plot_rect()
		var mid := rect.get_center()
		draw_rect(Rect2(Vector2.ZERO, size), Color("393939"))
		draw_rect(rect, Color("919191"), false, 1.5)
		draw_dashed_line(Vector2(mid.x, rect.position.y), Vector2(mid.x, rect.end.y), Color("646464"), 1, 4)
		draw_dashed_line(Vector2(rect.position.x, mid.y), Vector2(rect.end.x, mid.y), Color("646464"), 1, 4)
		var line := PackedVector2Array()
		var first := plot_position(Vector2.ZERO)
		var last := plot_position(Vector2.ONE)
		var model_data := data()
		if not model_data.is_empty():
			_draw_points(model_data, rect)
			return
		if ease._kind == "curve":
			var a := plot_position(ease.handle_at(0))
			var b := plot_position(ease.handle_at(1))
			for i in 129:
				line.append(first.bezier_interpolate(a, b, last, i / 128.0))
			for i in 2:
				var point := a if i == 0 else b
				draw_line(first if i == 0 else last, point, Color("bbbbbb"), 1.8, true)
				draw_circle(point, 3, Color("292929"), true, -1, true)
				draw_circle(point, 3, Color("89ee9b") if i == 0 else Color("fa8989"), false, 1.5, true)
		else:
			for i in 65:
				var t := i / 64.0
				if i == 64 and ease._kind == "step":
					line.append(plot_position(Vector2(1, 0)))
				line.append(plot_position(Vector2(t, Keys.ease_t(ease._kind, t, ease._handles))))
		draw_polyline(line, Color("bdbdbd"), 1, true)
		for p in [first, last]:
			draw_circle(p, 3.5, Color("bebebe"), true, -1, true)


	# 物全体の時間制御：中間点の時間（点線）、再生位置、曲線、制御点と取っ手を描く。
	# リンクした制御点はひし形、自由な制御点は丸で描く。
	func _draw_points(model_data: Dictionary, rect: Rect2) -> void:
		var points: Array = _work if not _work.is_empty() else model_data.points
		if ease.show_section_time:
			_draw_section_times(model_data, rect)
		var line := PackedVector2Array()
		for i in 257:
			var t := i / 256.0
			line.append(plot_position(Vector2(t, TimeCurve.progress(points, t))))
		draw_polyline(line, Color("bdbdbd"), 1, true)
		if ease.show_section_position:
			_draw_section_positions(model_data, points, rect)
		var head := float(model_data.get("playhead", -1.0))
		if head >= 0.0:
			var y := plot_position(Vector2(head, 0.0)).y
			draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color("b53245"), 1)
			draw_circle(plot_position(Vector2(head, TimeCurve.progress(points, head))), 3, Color("e06070"), true, -1, true)
		for i in points.size():
			var p: Array = points[i]
			var center := plot_position(Vector2(p[0], p[1]))
			for side: String in ["out", "in"]:
				if (i == 0 and side == "in") or (i == points.size() - 1 and side == "out"):
					continue
				var handle := plot_position(handle_position(points, i, side))
				draw_line(center, handle, Color("bbbbbb"), 1.2, true)
				draw_circle(handle, 3, Color("292929"), true, -1, true)
				draw_circle(handle, 3, Color("89ee9b") if side == "out" else Color("fa8989"), false, 1.5, true)
			if i == 0 or i == points.size() - 1:
				draw_circle(center, 3.5, Color("bebebe"), true, -1, true)
			elif model_data.get("link", false):
				var diamond := PackedVector2Array([center + Vector2(0, -5), center + Vector2(5, 0), center + Vector2(0, 5), center + Vector2(-5, 0)])
				draw_colored_polygon(diamond, Color("f0ce79"))
			else:
				draw_circle(center, 4.5, Color("f0ce79"), true, -1, true)

	# 中間点の時間：横の点線と、物の開始からのコマ数（左端に小さく）。
	func _draw_section_times(model_data: Dictionary, rect: Rect2) -> void:
		var font := get_theme_default_font()
		var frames_per_object := float(model_data.get("length", 0.0)) * float(model_data.get("fps", 0.0))
		for ratio: float in model_data.get("ratios", []):
			var y := plot_position(Vector2(ratio, 0.0)).y
			draw_dashed_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), SECTION_COLOR, 1, 3)
			if frames_per_object > 0.0 and font:
				var text := str(roundi(ratio * frames_per_object))
				draw_string(font, Vector2(rect.position.x + 3, y - 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SECTION_FONT_SIZE, SECTION_COLOR)

	# 中間点の位置：値の軸（下の辺）の目盛りと、曲線の上の小さな三角の印。
	func _draw_section_positions(model_data: Dictionary, points: Array, rect: Rect2) -> void:
		var ratios: Array = model_data.get("ratios", [])
		for spot: Vector2 in TimeCurve.midpoint_positions(points, ratios, model_data.get("link", false)):
			var x := plot_position(Vector2(0.0, spot.y)).x
			draw_line(Vector2(x, rect.end.y - 6), Vector2(x, rect.end.y), SECTION_MARK_COLOR, 1.5)
			if spot.x < 0.0:
				continue
			var center := plot_position(spot)
			draw_colored_polygon(PackedVector2Array([center + Vector2(-4, 7), center + Vector2(4, 7), center + Vector2(0, 2)]), SECTION_MARK_COLOR)


func _make_graph() -> CurveGraph:
	return TimeGraph.new()


func zoom_menu() -> PopupMenu:
	var view := _graph as TimeGraph
	var menu := PopupMenu.new()
	menu.add_check_item("横方向のみ", 0)
	menu.set_item_checked(0, view.horizontal)
	for i in LEVELS.size():
		menu.add_radio_check_item("%d%%" % LEVELS[i], i + 1)
		menu.set_item_checked(i + 1, i == view.level)
	menu.id_pressed.connect(func(id: int):
		view.zoom(view.level if id == 0 else id - 1, view.size / 2, not view.horizontal if id == 0 else view.horizontal)
	)
	return menu
