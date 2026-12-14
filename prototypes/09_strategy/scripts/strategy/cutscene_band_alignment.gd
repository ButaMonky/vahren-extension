# 編集と帯の右クリックに共通の「整列」。時刻は終了フレームの次の境界で扱う。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Layers := preload("cutscene_layers.gd")
const Keys := preload("cutscene_key_tools.gd")
const Groups := preload("cutscene_band_groups.gd")
const EPS := 0.000001
enum Mode { START, END, BOTH, PACK_START, PACK_END, EVEN }
const COMMANDS := {
	"オブジェクトの開始点を揃える": Mode.START,
	"オブジェクトの終了点を揃える": Mode.END,
	"オブジェクトの開始終了点を揃える": Mode.BOTH,
	"オブジェクトを詰めて開始位置を揃える": Mode.PACK_START,
	"オブジェクトを詰めて終了位置を揃える": Mode.PACK_END,
	"オブジェクトを均等配置": Mode.EVEN,
}


static func apply(board: Control, command: String, clicked_id := "", menu_ids := {}) -> void:
	var ids: Dictionary = board._command_band_ids() if clicked_id.is_empty() else menu_ids
	if ids.size() < 2 or Groups.protected_group(board.shot, ids):
		return
	var model: Dictionary = board.shot.duplicate()
	var tracks: Array = board.shot.tracks.duplicate()
	model.tracks = tracks
	var numbers := Layers.layers_in_track_order(model)
	var rows := {}
	# 右クリック位置を優先し、編集メニューでは選択を追加した順を使う。
	var anchor: String = clicked_id if ids.has(clicked_id) else ids.keys().back()
	var reference := 0
	for i in tracks.size():
		if ids.has(tracks[i].id):
			if tracks[i].get("locked", false):
				return
			if tracks[i].id == anchor:
				reference = numbers[i]
			rows[numbers[i]] = []
	if reference == 0:
		return
	for i in tracks.size():
		if rows.has(numbers[i]):
			tracks[i] = tracks[i].duplicate()
			rows[numbers[i]].append(tracks[i])
	var selected := {}
	for layer in rows:
		var row: Array = rows[layer]
		row.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.start < b.start)
		var slots := []
		for i in row.size():
			if ids.has(row[i].id):
				slots.append(i)
		selected[layer] = slots
	var base: Array = rows[reference]
	var first: float = base[selected[reference].front()].start
	var last: float = base[selected[reference].back()].end
	var mode: Mode = COMMANDS[command]
	var affected := {}
	for layer in rows:
		var row: Array = rows[layer]
		var slots: Array = selected[layer]
		if mode in [Mode.START, Mode.END, Mode.BOTH]:
			if layer != reference:
				_edges(board, row, slots.back() if mode == Mode.END else slots.front(), first, last, mode)
		else:
			# 詰める・均等配置は両端に挟まれた未選択の帯も動かす。選択は増やさない。
			var begin: int = slots.front()
			var end: int = slots.back()
			for i in range(begin, end + 1):
				if row[i].get("locked", false):
					board._show_track_status("間に鍵のかかった帯があります。")
					return
				affected[row[i].id] = true
			if mode == Mode.EVEN:
				_even(board, row, begin, end)
			else:
				_pack(row, begin, end, first, last, mode)
	if not affected.is_empty() and Groups.protected_group(board.shot, affected):
		board._show_track_status("間にある組に鍵のかかった帯があります。")
		return
	for track: Dictionary in tracks:
		model.duration = maxf(model.duration, track.end)
	if tracks == board.shot.tracks:
		return
	_commit(board, model, command)


# 選んだ帯の直前の空白、または切り取った長さを段ごとに累積する。
static func ripple(board: Control, cut: bool) -> void:
	var ids: Dictionary = board._command_band_ids()
	if ids.is_empty() or Groups.protected_group(board.shot, ids):
		return
	var model: Dictionary = board.shot.duplicate()
	var tracks: Array = board.shot.tracks.duplicate()
	var numbers := Layers.layers_in_track_order(model)
	var rows := {}
	for i in tracks.size():
		if ids.has(tracks[i].id):
			rows[numbers[i]] = []
	for i in tracks.size():
		if rows.has(numbers[i]):
			rows[numbers[i]].append(i)
	var moved := {}
	for row: Array in rows.values():
		row.sort_custom(func(a: int, b: int) -> bool: return tracks[a].start < tracks[b].start)
		var previous := 0.0
		var removed := 0.0
		var boundary := 0.0
		for i: int in row:
			var item: Dictionary = tracks[i]
			var selected := ids.has(item.id)
			if selected:
				removed += item.end - item.start if cut else maxf(0.0, item.start - previous)
			previous = item.end
			if selected and cut:
				continue
			if removed > EPS:
				if item.get("locked", false):
					board._show_track_status("後ろに鍵のかかった帯があるため詰められません。")
					return
				var at := maxf(boundary, item.start - removed)
				tracks[i] = item.duplicate()
				_move(tracks[i], at, INF)
				_ripple_edges(item, tracks[i], boundary, board.MARKER_FPS)
				moved[item.id] = true
			boundary = tracks[i].end
	if Groups.protected_group(board.shot, moved):
		board._show_track_status("後ろの組に鍵のかかった帯があります。")
		return
	if cut:
		board._remove_bands(true, tracks)
	elif not moved.is_empty():
		model.tracks = tracks
		_commit(board, model, "オブジェクトを左側に詰める")


# 詰めた帯の表示境界だけを補正し、分割などで開始から離れた時計は従来の移動値を保つ。
static func _ripple_edges(original: Dictionary, moved: Dictionary, low: float, fps: float) -> void:
	var a := maxf(low, Keys.frame_boundary(moved.start, fps))
	var b := Keys.frame_boundary(moved.end, fps)
	if b <= a:
		return
	# ごく近くても別の起点があるときは、帯の開始をそこまで戻さない。
	if original.has("key_start") and original.key_start != original.start and moved.key_start >= a:
		return
	if original.has("source_clock") and original.source_clock[0] != original.start and moved.source_clock[0] >= a:
		return
	if original.has("key_start") and original.key_start == original.start:
		moved.key_start = a
	if original.has("source_clock") and original.source_clock[0] == original.start:
		moved.source_clock = [a, original.source_clock[1]]
	moved.start = a
	moved.end = b
	_keep_curve(moved, original.end - Cuts.key_origin(original))


static func _commit(board: Control, model: Dictionary, command: String) -> void:
	var problem := Cuts.validate(model)
	if not problem.is_empty():
		board._show_track_status(problem)
		return
	var before: Dictionary = board._edit_view()
	board.pause()
	board.shot.tracks = model.tracks
	board.shot.duration = model.duration
	board._rebuild()
	board._changed(command, before)


# 両端指定は各段の最初の帯だけを変更し、次の帯の直前で止める。
static func _edges(board: Control, row: Array, i: int, first: float, last: float, mode: Mode) -> void:
	var item: Dictionary = row[i]
	var low: float = row[i-1].end if i > 0 else 0.0
	var high: float = row[i+1].start if i+1 < row.size() else INF
	var minimum := minf(1.0 / board.MARKER_FPS, item.end - item.start)
	var a: float = item.start
	var b: float = item.end
	if mode != Mode.END:
		a = clampf(first, low, (b if mode == Mode.START else high) - minimum)
	if mode != Mode.START:
		b = clampf(last, a + minimum, high)
	_resize(board, item, a, b)


# 終端のキーを切り捨てない。平行移動でも秒の差の丸めで長さが縮む場合がある。
static func _keep_curve(item: Dictionary, horizon: float) -> void:
	if item.has("keys") and item.end - Cuts.key_origin(item) < horizon:
		item.key_duration = maxf(item.get("key_duration", 0.0), horizon)


static func _resize(board: Control, item: Dictionary, a: float, b: float) -> void:
	var horizon: float = item.end - Cuts.key_origin(item)
	if absf(a - item.start) > EPS:
		board._apply_track_edge(item, "start", a)
	if absf(b - item.end) > EPS:
		board._apply_track_edge(item, "end", b)
	_keep_curve(item, horizon)


static func _pack(row: Array, begin: int, end: int, first: float, last: float, mode: Mode) -> void:
	var length := 0.0
	for i in range(begin, end+1):
		length += row[i].end - row[i].start
	var low: float = row[begin-1].end if begin > 0 else 0.0
	var high: float = row[end+1].start if end+1 < row.size() else INF
	var at := clampf(first if mode == Mode.PACK_START else last - length, low, maxf(low, high - length))
	for i in range(begin, end+1):
		var item: Dictionary = row[i]
		_move(item, at, high)
		at = item.end


static func _move(item: Dictionary, at: float, high: float) -> void:
	var offset: float = item.start - Cuts.key_origin(item)
	var horizon: float = item.end - Cuts.key_origin(item)
	var shift: float = at - item.start
	var finish: float = at + (item.end - item.start)
	if absf(shift) > EPS:
		Keys.shift_source_origins(item, shift)
	if item.has("key_start"):
		item.key_start = at - offset
	item.start = at
	item.end = minf(high, finish)
	_keep_curve(item, horizon)


# 余りのフレームは左から1枚ずつ配る。
static func _even(board: Control, row: Array, begin: int, end: int) -> void:
	if begin == end:
		return
	var count := end - begin + 1
	var first: float = row[begin].start
	var last: float = row[end].end
	var frames := roundi((last - first) * board.MARKER_FPS)
	if frames < count:
		return
	var width := floori(float(frames) / count)
	var at := first
	for n in range(1, count+1):
		var finish := last if n == count else first + (width * n + mini(n, frames % count)) / float(board.MARKER_FPS)
		_resize(board, row[begin+n-1], at, finish)
		at = finish
