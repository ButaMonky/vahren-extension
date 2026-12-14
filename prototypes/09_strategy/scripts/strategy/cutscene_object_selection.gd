# レイヤー編集の「オブジェクト複数選択」と現在フレーム・同一段の順逆送り。
extends RefCounted

const Groups := preload("cutscene_band_groups.gd")
enum Mode { ALL, STARTING, ENDING, HERE, NEXT, PREVIOUS, LATER, EARLIER }
const COMMANDS := {
	"次のオブジェクトを選択": Mode.LATER,
	"前のオブジェクトを選択": Mode.EARLIER,
	"全てのオブジェクトを選択": Mode.ALL,
	"現在のフレーム以降に開始するオブジェクトを選択": Mode.STARTING,
	"現在のフレーム以前に終了するオブジェクトを選択": Mode.ENDING,
	"現在のフレーム上にあるオブジェクトを選択": Mode.HERE,
	"現在のフレームのオブジェクトを選択": Mode.NEXT,
	"現在のフレームのオブジェクトを選択(逆順)": Mode.PREVIOUS,
}


# 時間は秒、帯の終了位置は次の帯と共有できる境界。表示上の最終コマはその直前。
static func frame_span(track: Dictionary, fps: float) -> Vector2i:
	return Vector2i(floori(float(track.start) * fps + 0.00001), ceili(float(track.end) * fps - 0.00001) - 1)


static func _matches(track: Dictionary, frame: int, fps: float, mode: Mode) -> bool:
	var span := frame_span(track, fps)
	var first := span.x
	var last := span.y
	match mode:
		Mode.ALL: return true
		Mode.STARTING: return first >= frame
		Mode.ENDING: return last <= frame
	return first <= frame and frame <= last


# 段カーソルは独立。右の設定欄が示す帯と同じ段だけを調べる。
static func follow(board: Control, at: float, clear_selection := false) -> void:
	var line: Control = board._timeline
	var source: int = board.selected
	if board._display != 0 or source < 0 or source >= line._band_slots.size():
		return
	var tracks: Array = board.shot.tracks
	var target := source
	var frame: int = line.frame_range._frame(line, at)
	if line.follow_selection and not _matches(tracks[source], frame, line.FPS, Mode.HERE):
		var row: Dictionary = line.rows.at(line._band_slots[source])
		for index: int in row.members:
			if not tracks[index].get("locked", false) and _matches(tracks[index], frame, line.FPS, Mode.HERE):
				target = index
				break
	if target == source and (not clear_selection or board._band_selection.is_empty()):
		return
	var cursor: int = board._layer_cursor
	var keep: bool = not clear_selection and (board._ctrl_bands or board._band_selection.size() > 1)
	if keep:
		board._key_selection.clear()
		board.select_track(target, board._individual_bands, true)
	else:
		board._select_band(target, false, not line.select_group_on_click)
	if cursor > 0:
		line._focus_layer(cursor)


# タイムラインの並びは作品内の配列順と一致するとは限らない。
static func _neighbor(board: Control, mode: Mode) -> int:
	var line: Control = board._timeline
	var source: int = board.selected
	if source < 0 or source >= line._band_slots.size():
		return -1
	var row: Dictionary = line.rows.at(line._band_slots[source])
	var tracks: Array = board.shot.tracks
	var origin: float = tracks[source].start
	var direction := 1 if mode == Mode.LATER else -1
	var nearest := INF
	var target := -1
	for index: int in row.members:
		var distance: float = (float(tracks[index].start) - origin) * direction
		if distance > 0 and distance < nearest and not tracks[index].get("locked", false):
			nearest = distance
			target = index
	return target


static func available(board: Control, mode: Mode) -> bool:
	if board._display != 0 or board.shot.is_empty():
		return false
	if mode in [Mode.LATER, Mode.EARLIER]:
		return _neighbor(board, mode) >= 0
	var line: Control = board._timeline
	var frame: int = line.frame_range._frame(line, board.time)
	for track: Dictionary in board.shot.tracks:
		if not track.get("locked", false) and _matches(track, frame, line.FPS, mode):
			return true
	return false


static func apply(board: Control, mode: Mode) -> bool:
	if board._display != 0 or board.shot.is_empty():
		return false
	var line: Control = board._timeline
	if mode in [Mode.LATER, Mode.EARLIER]:
		var target := _neighbor(board, mode)
		if target < 0:
			return false
		var track: Dictionary = board.shot.tracks[target]
		board.pause()
		_select(board, {track.id: true}, target)
		board.reveal_selected_band()
		board.seek(track.start)
		line.reveal_time(board.time)
		line.queue_redraw()
		return true
	var frame: int = line.frame_range._frame(line, board.time)
	var cycle := mode in [Mode.NEXT, Mode.PREVIOUS]
	var matches: Array[int] = []
	# 展開したキー行を飛ばし、作品内の配列順にかかわらず画面の段順で辿る。
	for row: Dictionary in line.rows.occupied():
		for index: int in row.members:
			var track: Dictionary = board.shot.tracks[index]
			if not track.get("locked", false) and _matches(track, frame, line.FPS, mode):
				matches.append(index)
	if matches.is_empty():
		return false
	var primary: int = board.selected
	var ids := {}
	if cycle:
		var pos := matches.find(primary)
		var step := -1 if mode == Mode.PREVIOUS else 1
		if pos < 0:
			primary = matches.back() if step < 0 else matches.front()
		else:
			primary = matches[posmod(pos + step, matches.size())]
		ids[board.shot.tracks[primary].id] = true
	else:
		# 全選択は焦点を新設しない。分割後に残すのは操作前からの焦点だけ。
		if primary not in matches and not (mode == Mode.ALL and primary < 0):
			primary = matches.front()
		for index in matches:
			ids[board.shot.tracks[index].id] = true
	# 実機の順逆送りと一括選択では帯の焦点だけが変わり、段操作の対象は変わらない。
	var cursor: int = board._paste_layer()
	_select(board, ids, primary)
	if cursor > 0:
		line._focus_layer(cursor)
	return true



static func _select(board: Control, ids: Dictionary, primary: int) -> void:
	var selected := Groups.selectable(board.shot, ids)
	var primary_id: String = "" if primary < 0 else board.shot.tracks[primary].id
	board._select_preview_objects(PackedStringArray(selected.keys()), primary_id)
