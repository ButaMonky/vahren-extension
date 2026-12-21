# 帯の中間点は分割・トリム後も元の素材の時間を基準にする。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Keys := preload("cutscene_key_tools.gd")
const Motion := preload("cutscene_motion.gd")
# 中間点とキーを同じ点とみなす時刻の幅（秒）。キーを探す既存の幅と同じ。
const KEY_GAP := 0.00051
# 区間を中間点で分けても動きが変わらない移動方法。これ以外（補間移動・加減速・ランダムなど）は、
# 作者が中間点を操作したときだけ足し、読み込みや移動方法の切替では足さない（前の動きを黙って変えない）。
const SPLIT_KEEPS := ["linear", "step", "ignore_mid", "rate", "rotate", "linear_rot"]
const COMMANDS := {
	"前のセクションに移動": -1, "次のセクションに移動": 1,
	"オブジェクトの中間点を追加": 0, "オブジェクトの中間点を削除": 2,
}
const HIT := 6.0
const EPS := 0.000001
var _track: Dictionary = {}
var _index := -1
var _last_x := 0.0
var _press := Vector2.ZERO
var _moved := false
var _at := 0.0
var _preview := 0.0
var _strip_drag := false
var _left := false
var _requested := 0.0
var _draft: Dictionary = {}
var _top := 0.0


# 編集メニューはマウスの当たり幅を使わず、表示フレームで判定する。
static func _frame(at: float, fps: float) -> int:
	return floori(at * fps + EPS)


static func _sections(track: Dictionary, fps: float) -> Array[int]:
	var first := _frame(track.start, fps)
	var last := maxi(first, ceili(float(track.end) * fps - EPS) - 1)
	var frames: Array[int] = [first]
	for offset: float in track.get("midpoints", []):
		var frame := _frame(Cuts.key_origin(track) + offset, fps)
		if frame > frames.back() and frame < last:
			frames.append(frame)
	frames.append(last)
	return frames


# 両端は最寄りの中間点に重ねない。終了位置は最終表示フレームの次を指す。
static func limit(track: Dictionary, left: bool, fps: float) -> float:
	var sections := _sections(track, fps)
	if sections.size() < 3:
		return INF if left else -INF
	if left:
		return maxf(track.start, (sections[1] - 1) / fps)
	return minf(track.end, (sections[-2] + 2) / fps)


static func _point_index(track: Dictionary, frame: int, fps: float) -> int:
	var offsets: Array = track.get("midpoints", [])
	for i in offsets.size():
		var at := Cuts.key_origin(track) + float(offsets[i])
		if inside(track, at) and _frame(at, fps) == frame:
			return i
	return -1


static func _targets(board: Control, frame: int, fps: float, remove: bool) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	var ids: Dictionary = board._command_band_ids(false)
	if ids.is_empty():
		return targets
	for track: Dictionary in board.shot.tracks:
		if not ids.has(track.id) or frame <= _frame(track.start, fps) or frame >= ceili(float(track.end) * fps - EPS) - 1:
			continue
		var index := _point_index(track, frame, fps)
		if (index >= 0) == remove and (remove or can_add(track, frame / fps)):
			targets.append({"track": track, "index": index})
	return targets


static func available(board: Control, command: String) -> bool:
	if absi(COMMANDS[command]) == 1:
		return not board._current().is_empty()
	var fps: float = board._timeline.FPS
	return not _targets(board, _frame(board.time, fps), fps, COMMANDS[command] == 2).is_empty()


static func activate(board: Control, command: String) -> void:
	var track: Dictionary = board._current()
	var fps: float = board._timeline.FPS
	var frame := _frame(board.time, fps)
	var direction: int = COMMANDS[command]
	if absi(direction) == 1:
		var frames := _sections(track, fps)
		if direction < 0:
			frames.reverse()
		for target in frames:
			if (target - frame) * direction > 0:
				board.pause()
				board.seek(target / fps)
				return
		return
	var remove := direction == 2
	var targets := _targets(board, frame, fps, remove)
	if targets.is_empty():
		return
	var before: Dictionary = board._edit_view()
	for target in targets:
		_apply_point(target.track, frame / fps, target.index)
	board._changed("中間点を削除" if remove else "中間点を追加", before)


static func inside(track: Dictionary, at: float) -> bool:
	return at > float(track.start) + EPS and at < float(track.end) - EPS


static func nearest(line: Control, track: Dictionary, seconds: float) -> int:
	var offsets: Array = track.get("midpoints", [])
	var best := HIT
	var found := -1
	for i in offsets.size():
		var at := Cuts.key_origin(track) + float(offsets[i])
		var distance := absf(line.pixel(at) - line.pixel(seconds))
		if inside(track, at) and distance <= best:
			best = distance
			found = i
	return found


# 帯の右クリックだけは指定区間から先に空きを探す。最終表示コマも境界。
static func menu_add_time(track: Dictionary, seconds: float, fps: float) -> float:
	var frame := _frame(seconds, fps)
	var sections := _sections(track, fps)
	for i in range(1, sections.size()):
		var left := sections[i - 1]
		var right := sections[i]
		if (right <= frame and i < sections.size() - 1) or right - left < 2:
			continue
		var candidate := clampi(frame, left + 1, right - 1)
		while candidate < right:
			var at := candidate / fps
			if can_add(track, at):
				return at
			candidate += 1
	return -1.0


# Vector2 の単精度に丸めた境界を逆変換すると、直前のコマになることがある。
static func menu_cursor_time(line: Control, seconds: float) -> float:
	var boundary := roundf(seconds * line.FPS) / float(line.FPS)
	if Vector2(line.pixel(seconds), 0).x == Vector2(line.pixel(boundary), 0).x:
		return boundary
	return seconds


# 右クリックの削除候補は左右8px。候補が複数なら従来のフレーム距離、同距離なら手前。
static func menu_remove_time(line: Control, track: Dictionary, seconds: float) -> float:
	var x := Vector2(line.pixel(seconds), 0).x
	var fps: float = line.FPS
	var frame := _frame(menu_cursor_time(line, seconds), fps)
	var distance := -1
	var target := -1.0
	for offset: float in track.get("midpoints", []):
		var at := Cuts.key_origin(track) + offset
		var point_x: float = line.pixel(at)
		# 入力と左右の境界を同じ単精度座標で比較し、ちょうど8pxは含める。
		if x < Vector2(point_x - 8.0, 0).x:
			break
		if x > Vector2(point_x + 8.0, 0).x or not inside(track, at):
			continue
		var steps := absi(_frame(at, fps) - frame)
		if distance < 0 or steps < distance:
			target = at
			distance = steps
	return target


static func can_add(track: Dictionary, at: float) -> bool:
	if not inside(track, at):
		return false
	for offset: float in track.get("midpoints", []):
		if absf(Cuts.key_origin(track) + offset - at) < EPS:
			return false
	return true


static func edit(board: Control, track: Dictionary, at: float, remove: bool) -> void:
	var index := nearest(board._timeline, track, at) if remove else -1
	if (remove and index < 0) or (not remove and not can_add(track, at)):
		return
	var before: Dictionary = board._edit_view()
	_apply_point(track, at, index)
	board._changed("中間点を削除" if remove else "中間点を追加", before)


static func _apply_point(track: Dictionary, at: float, remove_index: int) -> void:
	var offsets: Array = track.get("midpoints", [])
	var before := offsets.duplicate()
	_change_point(track, offsets, at, remove_index)
	sync_keys(track, before)


static func _change_point(track: Dictionary, offsets: Array, at: float, remove_index: int) -> void:
	if remove_index >= 0:
		offsets.remove_at(remove_index)
		if offsets.is_empty():
			track.erase("midpoints")
	else:
		var offset := at - Cuts.key_origin(track)
		offsets.insert(offsets.bsearch(offset), offset)
		track.midpoints = offsets


func draw(line: Control, track: Dictionary, top: float) -> void:
	var offsets: Array = track.get("midpoints", [])
	for i in offsets.size():
		var active := i == _index and is_same(track, shown(_track))
		if active:
			_top = top
			line.draw_rect(Rect2(roundf(line.pixel(_preview)), top + 5, 2, line.row_height - 6), Color.WHITE)
		var at := _preview if active else Cuts.key_origin(track) + float(offsets[i])
		if not inside(track, at):
			continue
		var x: float = roundf(line.pixel(at))
		if x < line.LABELS or x > line.size.x:
			continue
		line.draw_colored_polygon(PackedVector2Array([Vector2(x - 5, top), Vector2(x + 5, top),
			Vector2(x, top + 5)]), Color.WHITE if active else Color("bfbfbf"))


func dragging() -> bool:
	return _index >= 0


func cancel() -> void:
	_index = -1
	_strip_drag = false
	_track = {}
	_draft = {}


func hit_track(line: Control, point: Vector2) -> int:
	var row: Dictionary = line._row_data(point)
	if row.is_empty() or point.x < line.LABELS \
			or fposmod(point.y - line.HEADER, line.row_height) >= line.row_height - 1:
		return -1
	for member: int in row.members:
		var track: Dictionary = line.workbench.shot.tracks[member]
		if not track.get("locked", false) and track.has("midpoints") and nearest(line, track, line.time_at(point.x)) >= 0:
			return member
	return -1


func handle(line: Control, event: InputEvent) -> bool:
	var board: Control = line.workbench
	if _index < 0:
		if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			return false
		var member := hit_track(line, event.position)
		if member < 0:
			return false
		var track: Dictionary = board.shot.tracks[member]
		var hit := nearest(line, track, line.time_at(event.position.x))
		line.grab_focus()
		if board.selected != member:
			board._select_band(member, false, not line.select_group_on_click)
		_begin(line, track, hit, event.position)
		return true
	if _strip_drag:
		return false
	return _drag(line, event, 0.0)


func _begin(line: Control, track: Dictionary, index: int, point: Vector2) -> void:
	_track = track
	_index = index
	_press = point
	_moved = false
	_last_x = point.x
	_at = Cuts.key_origin(track) + float(track.midpoints[index])
	_preview = _at
	_requested = _at
	var center: float = line.pixel(_at)
	if _strip_drag:
		var panel: Control = line.workbench._inspector
		center = 6.0 + panel._time_width() * (_at - panel.start) / panel.duration
	_left = point.x < roundf(center)
	line.queue_redraw()
	line.workbench._inspector.strip.queue_redraw()


func handle_strip(panel: Control, event: InputEvent) -> bool:
	var line: Control = panel.board._timeline
	var track: Dictionary = panel.board._current()
	if _index < 0:
		if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			return false
		var hit: int = panel.point_at(event.position)
		if hit < 0 or track.get("locked", false):
			return false
		panel.strip.grab_focus()
		panel.board.pause()
		_strip_drag = true
		_begin(line, track, hit, event.position)
		return true
	if not _strip_drag:
		return false
	if not is_same(track, _track):
		cancel()
		line.queue_redraw()
		return false
	return _drag(line, event, panel.duration / panel._time_width())


func _drag(line: Control, event: InputEvent, seconds_per_pixel: float) -> bool:
	var board: Control = line.workbench
	if not is_same(board._current(), _track) or _track.get("locked", false):
		cancel()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel()
	elif event is InputEventKey and event.keycode == KEY_SHIFT:
		_plan(line, event.pressed)
	elif event is InputEventKey and event.pressed and not event.alt_pressed and not event.is_command_or_control_pressed():
		if event.keycode in [KEY_LEFT, KEY_RIGHT]:
			_requested = _preview + (1.0 if event.keycode == KEY_RIGHT else -1.0) / line.FPS
			_plan(line, event.shift_pressed)
		elif event.keycode == KEY_P and event.shift_pressed and not event.echo:
			# 押している点を優先し、移動途中の予告は確定しない。
			var track := _track
			var at := _at
			cancel()
			edit(board, track, at, true)
		elif event.keycode == KEY_S and not event.echo:
			var at := _preview
			var draft := _draft
			cancel()
			board._split_current_track(at, draft)
	elif event is InputEventMouseMotion or (event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		var distance: Vector2 = event.position - _press
		# 帯と同じく縦横どちらか4pxで開始し、その後は押下点近くでも追従する。
		_moved = _moved or maxf(absf(distance.x), absf(distance.y)) >= 4.0
		if event.position.x != _last_x and (_strip_drag or _moved):
			_last_x = event.position.x
			if _strip_drag:
				var target := _at + distance.x * seconds_per_pixel
				_requested = _at if absf(distance.x) < 2 else roundf(target * line.FPS) / line.FPS
			elif distance.x == 0:
				_requested = _at
			elif line._scale_level >= 0:
				var frames: int = line._drag_frame(_last_x) - line._drag_frame(_press.x)
				_requested = Keys.frame_boundary(_at + frames / line.FPS, line.FPS)
			else:
				_requested = roundf(line.time_at(line.pixel(_at) + distance.x) * line.FPS) / line.FPS
		_plan(line, event.shift_pressed)
		if event is InputEventMouseButton:
			var resized: bool = _draft.start != _track.start or _draft.end != _track.end
			var edge := "start" if _left else "end"
			# Shiftで端も動かした時だけ、通常の端操作と同じクリッピング検査を通す。
			if absf(_preview - _at) > EPS and (not resized or board._check_clip_edge(_track, edge, _draft[edge])):
				var before: Dictionary = board._edit_view()
				var points_before: Array = _track.midpoints.duplicate()
				if resized:
					board.shot.tracks[board.selected] = _draft
					sync_keys(_draft, points_before)
				else:
					_track.midpoints = _draft.midpoints
					sync_keys(_track, points_before)
				cancel()
				if resized:
					board._rebuild()
				board._changed("中間点を移動", before)
			else:
				cancel()
	line.queue_redraw()
	board._inspector.strip.queue_redraw()
	return true


func shown(track: Dictionary) -> Dictionary:
	return _draft if is_same(track, _track) and not _draft.is_empty() else track


# つかんだ側の端と中間点は同じ量だけ動かし、反対側は絶対時刻を保つ。
func _plan(line: Control, linked: bool) -> void:
	var board: Control = line.workbench
	var fps: float = line.FPS
	var origin := Cuts.key_origin(_track)
	var offsets: Array = _track.midpoints
	var low := float(_track.start)
	var high := float(_track.end)
	if _index > 0:
		low = maxf(low, origin + float(offsets[_index - 1]))
	if _index + 1 < offsets.size():
		high = minf(high, origin + float(offsets[_index + 1]))
	var first := minf(_at, (floorf(low * fps + EPS) + 1) / fps)
	# 終了時刻は最終表示の次なので、最終表示自体も中間点には使えない。
	var upper := ceilf(high * fps - EPS) - 1
	upper = minf(upper, ceilf(float(_track.end) * fps - EPS) - 2)
	var last := maxf(_at, upper / fps)
	_draft = _track.duplicate()
	_draft.midpoints = offsets.duplicate()
	if not linked:
		_preview = clampf(_requested, first, last)
		_draft.midpoints[_index] = _preview - origin
		return
	var edge := "start" if _left else "end"
	var anchor := float(_track[edge])
	var amount := minf(_requested, last) - _at if _left else maxf(_requested, first) - _at
	var plan: Dictionary = board._aligned_edge_plan(_track, _left, Keys.frame_boundary(anchor + amount, fps), {board.selected: _left})
	var position := float(plan.guide[0 if _left else 1])
	var shift := position - anchor
	_preview = _at + shift
	if absf(shift) <= EPS:
		return
	board._apply_track_edge(_draft, edge, position)
	# 開始を変えた場合は素材の時間原点も移るため、後方の点を逆向きに補正する。
	for i in range(_index + 1 if _left else _index, offsets.size()):
		_draft.midpoints[i] += -shift if _left else shift


func draw_time(line: Control, font: Font) -> void:
	if not dragging() or _strip_drag or absf(_preview - _at) <= EPS:
		return
	var note := "%s (%s)" % [line._stamp(_preview), line._stamp(_preview - float(_draft.start)).trim_prefix("00:")]
	var width := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12
	var x := clampf(line.pixel(_preview), line.LABELS, maxf(line.LABELS, line.size.x - width))
	var y: float = _top + line.row_height - line._scroll_y()
	if y + 22 > line.get_parent_control().size.y:
		y = maxf(line.HEADER, y - line.row_height - 22)
	line.draw_rect(Rect2(x, y, width, 22), Color("fafafa"))
	line.draw_string(font, Vector2(x + 6, y + 16), note, HORIZONTAL_ALIGNMENT_LEFT, width - 10, 13, Color("202020"))


func visible_times(source: Dictionary) -> Array[float]:
	var track := shown(source)
	var result: Array[float] = []
	var offsets: Array = track.get("midpoints", [])
	for i in offsets.size():
		var at := Cuts.key_origin(track) + float(offsets[i])
		if inside(track, at):
			result.append(at)
	return result


# 長さダイアログ専用。両端の表示コマの距離で比例配分し、同じコマに
# 落ちた点は前の点の次へ送る。最後の点の次に終端を置ける長さを返す。
static func resize_points(draft: Dictionary, end: float, fps: float) -> float:
	if not draft.has("midpoints") or absf(end - draft.end) <= EPS:
		return end
	var origin := Cuts.key_origin(draft)
	var first := _frame(draft.start, fps)
	var old_span := ceili(float(draft.end) * fps - EPS) - 1 - first
	var span := maxi(0, ceili(end * fps - EPS) - 1 - first)
	if span == old_span:
		return end
	var offsets: Array = draft.midpoints.duplicate()
	var previous := 0
	for i in offsets.size():
		var time := origin + float(offsets[i])
		if old_span <= 0 or not inside(draft, time):
			continue
		var relative := _frame(time, fps) - first
		@warning_ignore("integer_division")
		var scaled := relative * span / old_span
		previous = maxi(previous + 1, scaled)
		offsets[i] = (first + previous) / fps - origin
	if span > old_span:
		# 再び帯に入る点も含め、末尾から1コマずつ確保する。
		offsets.sort()
		var limit := first + span
		for i in range(offsets.size() - 1, -1, -1):
			var at := origin + float(offsets[i])
			if at >= end - EPS or at <= float(draft.start) + EPS:
				continue
			limit = mini(limit - 1, _frame(at, fps))
			if limit <= first:
				return float(draft.end)
			if limit < _frame(at, fps):
				offsets[i] = limit / fps - origin
	elif previous == 0:
		return end
	elif previous >= span:
		# 既存の帯より長く押し出すと同じ段の次の帯に重なる可能性がある。
		if previous >= old_span:
			return float(draft.end)
		end = minf(float(draft.end), (first + previous + 2) / fps)
	var points_before: Array = draft.midpoints
	draft.midpoints = offsets
	sync_keys(draft, points_before)
	return end


# 先頭と末尾も区切りに含める。分割前から残る範囲外の印は変更しない。
static func evenly(board: Control, track: Dictionary) -> void:
	var offsets: Array = track.get("midpoints", [])
	var origin := Cuts.key_origin(track)
	var slots: Array[int] = []
	for i in offsets.size():
		if inside(track, origin + float(offsets[i])):
			slots.append(i)
	var count := slots.size() + 1
	var frames := roundi((float(track.end) - float(track.start)) * board.MARKER_FPS)
	if count <= 1 or frames < count:
		return
	var before: Dictionary = board._edit_view()
	var points_before := offsets.duplicate()
	var changed := false
	for i in slots.size():
		var frame := roundi(float(frames) * (i + 1) / count)
		var at: float = float(track.start) - origin + frame / board.MARKER_FPS
		if absf(at - float(offsets[slots[i]])) > EPS:
			offsets[slots[i]] = at
			changed = true
	if changed:
		sync_keys(track, points_before)
		board._changed("中間点を均等配置", before)


# AviUtl2 では中間点ごとに、動く項目すべての値を持つ。ここでは値を項目のキー（keys[項目]）に置くので、
# 中間点が変わったら、動く項目のキーを中間点の時刻にそろえる。before は変える前の中間点。
#   数が同じ … 移動とみなし、各中間点にあったキーを新しい時刻へ移す。
#     動かしたキーが最後のキーに届くとき（物や区間を伸ばした・左端を伸ばした）は、最後のキーを物の終わりへ、
#     最初のキーに届くときは最初のキーを物の始まりへ送る。それでも追い越すキーは外し、下の補いに任せる。
#   数が違う … 消えた中間点のキーを外す。
# どちらの後も、キーの無い中間点にはその時刻の今の値でキーを足す（作者が中間点を操作したので移動方法を問わない）。
# 中間点ではない所のキーには触れない。分割した帯は、隣の片と境目の値がずれないよう両端の値を先に留める。
# キーの並びは作り直して入れ替える。浅い写し（ドラッグの予告など）を変えても元の帯のキーは変わらない。
static func sync_keys(track: Dictionary, before: Array) -> void:
	var after: Array = track.get("midpoints", [])
	var lanes: Variant = track.get("keys", {})
	if not lanes is Dictionary:
		return
	var origin := Cuts.key_origin(track)
	var first_at := float(track.get("start", 0.0)) - origin
	var last_at := float(track.get("end", 0.0)) - origin
	var split := track.has("split_group")
	var changed := {}
	for prop: String in lanes:
		var keys: Variant = lanes[prop]
		if not moving_lane(prop, keys):
			continue
		var copy: Array = keys.duplicate(true)
		var touched := false
		if before.size() == after.size():
			var found: Array[int] = []
			for offset: Variant in before:
				found.append(_inner_key(copy, float(offset)))
			var moves := {}
			for i in found.size():
				if found[i] >= 0 and absf(float(copy[found[i]][0]) - float(after[i])) > EPS:
					moves[found[i]] = float(after[i])
			if not moves.is_empty():
				if split:
					# 端に足したキーで番号がずれるので、置いた後に探し直す。
					_pin_edges(track, prop, copy, lanes, [first_at, last_at])
					moves.clear()
					for i in before.size():
						var index := _inner_key(copy, float(before[i]))
						if index >= 0 and absf(float(copy[index][0]) - float(after[i])) > EPS:
							moves[index] = float(after[i])
				_move_keys(copy, moves, first_at, last_at, not split)
				touched = true
		else:
			for offset: Variant in before:
				if _has_offset(after, float(offset)):
					continue
				var index := _inner_key(copy, float(offset))
				if index >= 0:
					if split and not touched:
						_pin_edges(track, prop, copy, lanes, [first_at, last_at])
						index = _inner_key(copy, float(offset))
					copy.remove_at(index)
					touched = true
		if touched:
			changed[prop] = copy
	if not changed.is_empty():
		var replaced: Dictionary = lanes.duplicate()
		replaced.merge(changed, true)
		track.keys = replaced
	fill_keys(track, "", true)


# 動かすキー（番号 → 新しい時刻）を移す。最初と最後のキーを追い越すなら、物の端（first_at・last_at）へ送る。
# 送れない（分割した帯など）か、送っても追い越すキーは外す。
static func _move_keys(keys: Array, moves: Dictionary, first_at: float, last_at: float, follow_edges: bool) -> void:
	var low := INF
	var high := -INF
	for index: int in moves:
		low = minf(low, moves[index])
		high = maxf(high, moves[index])
	var last: Array = keys.back()
	if follow_edges and high >= float(last[0]) - KEY_GAP and last_at > high + KEY_GAP and not moves.has(keys.size() - 1):
		last[0] = last_at
	var first: Array = keys[0]
	if follow_edges and low <= float(first[0]) + KEY_GAP and first_at < low - KEY_GAP and not moves.has(0):
		first[0] = first_at
	var dropped: Array[int] = []
	for index: int in moves:
		var at: float = moves[index]
		if at <= float(keys[0][0]) + KEY_GAP or at >= float(keys.back()[0]) - KEY_GAP:
			dropped.append(index)
		else:
			keys[index][0] = at
	dropped.sort()
	dropped.reverse()
	for index in dropped:
		keys.remove_at(index)
	keys.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))


# 分割した帯の両端に、今の値でキーを置く（隣の片と共有している境目の値を保つ）。
static func _pin_edges(track: Dictionary, prop: String, keys: Array, lanes: Dictionary, times: Array) -> void:
	var additions: Array = []
	for at: float in times:
		if at > float(keys[0][0]) + KEY_GAP and at < float(keys.back()[0]) - KEY_GAP and _key_near(keys, at) < 0:
			additions.append([at, _value_at(track, prop, lanes[prop], lanes, at)])
	for item: Array in additions:
		_insert_key(keys, item[0], item[1])


# キーの無い中間点に、その時刻の今の値でキーを足す。only を渡すとその項目（回転の組なら組ごと）だけ。
# every_method が偽なら、区切っても動きが変わらない区間（SPLIT_KEEPS）にだけ足す。
# 回転の組などは他の項目も読むので、先に全部の値を読んでから足す。
static func fill_keys(track: Dictionary, only := "", every_method := false) -> void:
	var offsets: Variant = track.get("midpoints", [])
	var lanes: Variant = track.get("keys", {})
	if not offsets is Array or offsets.is_empty() or not lanes is Dictionary:
		return
	var wanted: Array = [] if only.is_empty() else [only]
	for group: Array in Motion.ROTATION_GROUPS:
		if only in group:
			wanted = group
	var additions := {}
	for prop: String in lanes:
		var keys: Variant = lanes[prop]
		if (not wanted.is_empty() and prop not in wanted) or not moving_lane(prop, keys):
			continue
		for offset: Variant in offsets:
			var at := float(offset)
			# 最初のキーより前、最後のキーより後（分割した帯の外など）には足さない。
			if at <= float(keys[0][0]) + KEY_GAP or at >= float(keys.back()[0]) - KEY_GAP or _key_near(keys, at) >= 0:
				continue
			if not every_method and not _split_keeps(track, prop, keys, at):
				continue
			additions.get_or_add(prop, []).append([at, _value_at(track, prop, keys, lanes, at)])
	if additions.is_empty():
		return
	var replaced: Dictionary = lanes.duplicate()
	for prop: String in additions:
		var copy: Array = lanes[prop].duplicate(true)
		for item: Array in additions[prop]:
			_insert_key(copy, item[0], item[1])
		replaced[prop] = copy
	track.keys = replaced


static func _split_keeps(track: Dictionary, prop: String, keys: Array, at: float) -> bool:
	var place := 0
	while place + 1 < keys.size() and float(keys[place + 1][0]) <= at:
		place += 1
	var method := Motion._method(keys[place])
	if method == "linear_curve":
		# 時間制御はリンク中だけ中間点の時刻を使う。リンクしていないときは点の数で間隔が変わる。
		return Motion.TimeCurve.linked(track, Motion.curve_channel(prop, method))
	return method in SPLIT_KEEPS


static func _value_at(track: Dictionary, prop: String, keys: Array, lanes: Dictionary, at: float) -> Variant:
	var value: Variant = Motion.sample(keys, at, track.get("split_group", track.get("id", "")), lanes, prop, track)
	return "#" + value.to_html() if value is Color else value


# 入った区間の移動方法と設定を引き継いでキーを差し込む。
static func _insert_key(keys: Array, at: float, value: Variant) -> void:
	var place := 1
	while place < keys.size() and float(keys[place][0]) < at:
		place += 1
	var section: Array = keys[place - 1]
	var key: Array = [at, value]
	if section.size() > 2:
		key.append(section[2])
	if section.size() > 3:
		key.append(section[3].duplicate(true) if section[3] is Dictionary or section[3] is Array else section[3])
	keys.insert(place, key)


# 中間点で区切って動く項目か（2つ以上のキーを持ち、切り替わるだけの値ではない）。
static func moving_lane(prop: String, keys: Variant) -> bool:
	return keys is Array and keys.size() >= 2 and keys[0] is Array and keys[0].size() >= 2 \
		and not Cuts.is_discrete_channel(prop, keys[0][1])


# 最初と最後を除いた、at にあるキーの番号。無ければ -1。
static func _inner_key(keys: Array, at: float) -> int:
	var index := _key_near(keys, at)
	return index if index > 0 and index < keys.size() - 1 else -1


static func _key_near(keys: Array, at: float) -> int:
	var nearest := -1
	var gap := KEY_GAP
	for i in keys.size():
		var distance := absf(float(keys[i][0]) - at)
		if distance < gap:
			nearest = i
			gap = distance
	return nearest


static func _has_offset(offsets: Array, at: float) -> bool:
	for offset: Variant in offsets:
		if absf(float(offset) - at) < KEY_GAP:
			return true
	return false
