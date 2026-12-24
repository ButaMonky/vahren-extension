# レイヤー編集の範囲切り取り。表示は両端を含み、帯の終了は次のフレームの境界。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Layers := preload("cutscene_layers.gd")
const Keys := preload("cutscene_key_tools.gd")
const Composition := preload("cutscene_composition.gd")
const Clock := preload("cutscene_clock.gd")
const EXTRACT := "オブジェクトを切り出し"
const COMMANDS := {"選択範囲を切り取り": false, "選択範囲を切り取りして詰める": true}
const EPS := 0.0000001
const LOCKED_LAYER := "ロックした段の帯は動かしていません。"
const LOCKED_LAYER_LENGTH := "場面の長さは、残した帯の終わりより短くしていません。"


static func available(board: Control) -> bool:
	var selection: RefCounted = board._timeline.frame_range
	return board._display == 0 and not board.shot.is_empty() and not selection.extending and selection.anchor >= 0


# 切り出しは選択した帯の開始位置を保つ。範囲切り取りと違いクリップボードは使わない。
static func extract(board: Control) -> void:
	if not available(board):
		return
	var ids: Dictionary = board._command_band_ids()
	if ids.is_empty():
		return
	var line: Control = board._timeline
	var selection: RefCounted = line.frame_range
	var first: float = selection.endpoint(line, true) / line.FPS
	var end: float = (selection.endpoint(line, false) + 1) / line.FPS
	var draft: Dictionary = board.shot.duplicate()
	draft.tracks = board.shot.tracks.duplicate()
	var changed := false
	for i in draft.tracks.size():
		var source: Dictionary = draft.tracks[i]
		if not ids.has(source.id):
			continue
		var a := maxf(first, source.start)
		var b := minf(end, source.end)
		if b - a <= EPS or (a - source.start <= EPS and source.end - b <= EPS):
			continue
		var part: Dictionary
		if a - source.start > EPS:
			part = Cuts.split_parts(source, a, source.id)[1]
			if not source.has("split_group"):
				part.erase("split_group")
			Keys.shift_source_origins(part, source.start - a)
			part.start = source.start
		else:
			part = source.duplicate()
			part.key_duration = Cuts._key_horizon(source)
		# 端がコマ境界なら差の丸めを取り除く。次のコマで表示が残らないようにする。
		var finish: float = source.start + (b - a)
		var boundary: float = roundf(finish * line.FPS) / line.FPS
		part.end = boundary if absf(finish - boundary) < 1e-12 else finish
		draft.tracks[i] = part
		changed = true
	if not changed:
		return
	var problem := Cuts.validate(draft)
	if problem.is_empty():
		problem = Composition.replacement_problem(draft, board._project, board._origin)
	if not problem.is_empty():
		board._show_track_status(problem)
		return
	var before: Dictionary = board._edit_view()
	board.pause()
	board.shot.tracks = draft.tracks
	board._show_track_status("")
	board._rebuild()
	board._changed(EXTRACT, before, true)


static func apply(board: Control, command: String) -> void:
	if not available(board):
		return
	var line: Control = board._timeline
	var selection: RefCounted = line.frame_range
	var first: float = selection.endpoint(line, true) / line.FPS
	var end: float = (selection.endpoint(line, false) + 1) / line.FPS
	var ripple: bool = COMMANDS[command]
	var draft: Dictionary = board.shot.duplicate()
	if not Layers.layered(draft):
		draft.tracks = draft.tracks.duplicate(true)
		Layers.normalize(draft)
	var locked := {}
	var remaining := []
	var clipboard: Array[Dictionary] = []
	var names := {}
	var linked := {}
	for item: Dictionary in draft.tracks:
		if item.get("locked", false):
			locked[item.layer] = true
		names[item.id] = true
		names[item.get("split_group", item.id)] = true
		if item.has("followup"):
			linked[item.followup.parent] = true
		if item.has("bone_emitter"):
			linked[item.bone_emitter.portrait] = true
		if item.get("kind") == Cuts.GPU_PARTICLE:
			var link := Cuts.gpu_link_ids(item)
			linked[link.object] = true
			linked[link.attach] = true
	var serial := 0
	var skipped_locked := false
	for source: Dictionary in draft.tracks:
		if locked.has(source.layer) or Layers.reserved(draft, source.layer) or source.end <= first + EPS:
			skipped_locked = skipped_locked or source.end > first + EPS
			remaining.append(source)
			continue
		var part := source
		if source.start < end - EPS:
			if source.start < first - EPS or source.end > end + EPS:
				if linked.has(source.id) or source.has("followup"):
					board._show_track_status("粒子の連鎖や発生元、GPU粒子の参照先に使う帯は分割できません。")
					return
			for edge: float in [first, end]:
				if edge <= part.start + EPS or edge >= part.end - EPS:
					continue
				serial += 1
				while names.has("range_%d" % serial):
					serial += 1
				var pair := Cuts.split_parts(part, edge, "range_%d" % serial)
				if edge == first:
					remaining.append(pair[0])
				else:
					clipboard.append(pair[0])
				part = pair[1]
			if part.start < end - EPS:
				clipboard.append(part.duplicate(true))
				continue
		if ripple:
			part = part.duplicate()
			var offset: float = part.start - Cuts.key_origin(part)
			var horizon: float = part.end - Cuts.key_origin(part)
			var at := first + maxf(0.0, part.start - end)
			Keys.shift_source_origins(part, at - part.start)
			part.start = at
			part.end = first + (part.end - end)
			if part.has("key_start"):
				part.key_start = at - offset
			if part.has("keys") and part.end - Cuts.key_origin(part) < horizon:
				part.key_duration = maxf(horizon, part.get("key_duration", 0.0))
		remaining.append(part)
	var tracks_changed: bool = remaining != draft.tracks
	draft.tracks = remaining
	var notice := ""
	var markers_changed := false
	var length_changed := false
	if ripple:
		var moved := _ripple_markers(draft.get("markers", []), first, end)
		if not moved.problem.is_empty():
			board._show_track_status(moved.problem)
			return
		markers_changed = moved.changed
		if markers_changed:
			draft.markers = moved.markers
		# 場面も切った長さだけ縮める。動かさなかった帯がはみ出す所までは縮めない。
		var shortened: float = Keys.frame_boundary(draft.duration - (minf(end, draft.duration) - first), line.FPS)
		var length := maxf(shortened, 1.0 / line.FPS)
		for item: Dictionary in remaining:
			length = maxf(length, item.end)
		length = minf(length, draft.duration)
		length_changed = draft.duration - length > EPS
		if length_changed:
			draft.duration = length
		# 終端の目印が小数の誤差で長さをはみ出すと、全体が拒否されるので長さにそろえる。
		if markers_changed:
			for marker: Dictionary in draft.markers:
				if marker.get("kind") != "memo" and absf(marker.time - draft.duration) < EPS:
					marker.time = draft.duration
		if skipped_locked:
			notice = LOCKED_LAYER
			if length - shortened > EPS:
				notice += LOCKED_LAYER_LENGTH
	if not tracks_changed and not markers_changed and not length_changed:
		if not notice.is_empty():
			board._show_track_status(notice)
		return
	var problem := Cuts.validate(draft)
	if problem.is_empty():
		problem = Composition.replacement_problem(draft, board._project, board._origin)
	if not problem.is_empty():
		board._show_track_status(problem)
		return
	var before: Dictionary = board._edit_view()
	board.pause()
	if not clipboard.is_empty():
		board._store_bands(clipboard)
	var layer: int = board._paste_layer()
	board.shot.tracks = remaining
	if length_changed:
		board.shot.duration = draft.duration
	if markers_changed:
		board.shot.markers = draft.markers
		board._marker_index = -1
		board._refresh_markers()
	board._band_selection = {}
	board._update_kind_choice()
	board.select_track(-1)
	if layer > 0:
		line._focus_layer(layer)
	if ripple:
		selection.clear()
		board.seek(first)
	board._changed(command, before, true)
	if not notice.is_empty():
		board._show_track_status(notice)


# 切った範囲より後ろの目印とクリック待ちを、帯と同じだけ前へ移す。
# 範囲の中の目印は消さず、ロックした目印も動かさないので、その場合は理由を返して全体をやめる。
static func _ripple_markers(source: Array, first: float, end: float) -> Dictionary:
	var result := {"markers": [], "changed": false, "problem": ""}
	for marker: Dictionary in source:
		if marker.time < first - EPS:
			result.markers.append(marker)
			continue
		var label := "クリック待ち" if marker.get("kind") == Clock.KIND_STOP else "目印"
		if marker.time < end - EPS:
			result.problem = "切り取る範囲に%s「%s」があるため詰められません。先に移すか消してください。" % [label, marker.name]
			return result
		if marker.get("locked", false):
			result.problem = "%s「%s」がロックされているため詰められません。" % [label, marker.name]
			return result
		var moved := marker.duplicate()
		moved.time = first + maxf(0.0, marker.time - end)
		result.markers.append(moved)
		result.changed = true
	return result
