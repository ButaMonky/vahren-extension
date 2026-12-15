# Ctrl選択中は押した場所で左右を決め、選択順の先頭を時刻の基準にする。
extends RefCounted

const Keys := preload("cutscene_key_tools.gd")
const Layers := preload("cutscene_layers.gd")
const Points := preload("cutscene_band_points.gd")
const Groups := preload("cutscene_band_groups.gd")
const Split := preload("cutscene_split_drag.gd")
const Media := preload("cutscene_media_correction.gd")

var rows: Array[int] = []
var _ids := {}
var _previous := {}
var _next := {}
var _bases := {}
var _layers: Array[int] = []


# 隣の帯と選択順を押下時に記録し、移動中に全段を並べ直さない。
func begin(board: Control, held: Dictionary) -> void:
	rows.clear()
	_ids.clear()
	_previous.clear()
	_next.clear()
	if not board._ctrl_bands or board._band_selection.is_empty():
		return
	var tracks: Array = board.shot.tracks
	_layers = Layers.layers_in_track_order(board.shot)
	_bases = Split.clip_bases(tracks)
	var lanes := {}
	var indices := {}
	for i in tracks.size():
		indices[tracks[i].id] = i
		if board._band_selection.has(tracks[i].id):
			lanes[_layers[i]] = []
	for id: String in board._band_selection:
		if indices.has(id):
			var index: int = indices[id]
			rows.append(index)
			_ids[index] = id
			held[id] = _layers[index]
	for i in tracks.size():
		if lanes.has(_layers[i]):
			lanes[_layers[i]].append(i)
		# クリッピング土台を共有する片は別段でも一列として扱う。
		var base: String = tracks[i].get("split_group",tracks[i].id)
		if _bases.has(base):
			if not lanes.has(base):
				lanes[base] = []
			lanes[base].append(i)
	for lane: Array in lanes.values():
		lane.sort_custom(func(a,b): return tracks[a].start < tracks[b].start)
		for j in range(1,lane.size()):
			if not _previous.has(lane[j]):
				_previous[lane[j]] = []
			if not _next.has(lane[j-1]):
				_next[lane[j-1]] = []
			_previous[lane[j]].append(lane[j-1])
			_next[lane[j-1]].append(lane[j])


func valid(tracks: Array) -> bool:
	if tracks.size()!=_layers.size():
		return false
	for i in rows:
		if tracks[i].id!=_ids[i] or tracks[i].get("locked",false):
			return false
	return true


# 同じ段の次の帯は、先に動かした帯の新しい位置で止める。
func plan(board: Control, left: bool, delta: float, shift: bool, fps: float) -> Dictionary:
	var tracks: Array = board.shot.tracks
	if not valid(tracks) or Groups.protected_group(board.shot,board._band_selection):
		return {}
	var first: Dictionary = tracks[rows[0]]
	var field := "start" if left else "end"
	var target := Keys.frame_boundary(float(first[field])+delta,fps)
	var previews := {}
	var edges := {}
	var duration: float = board.shot.duration
	for i in rows:
		var item: Dictionary = tracks[i]
		var lo := 0.0
		var hi := float(board.shot.duration) if _bases.has(item.get("split_group",item.id)) else INF
		for prev: int in _previous.get(i,[]):
			lo = maxf(lo,previews.get(prev,tracks[prev]).end)
		for following: int in _next.get(i,[]):
			hi = minf(hi,previews.get(following,tracks[following]).start)
		var start := float(item.start)
		var end := float(item.end)
		var length := end-start
		var minimum := minf(length,1.0/fps)
		var limit := Points.limit(item,left,fps)
		var preview := item.duplicate()
		if shift:
			var at := target
			if i==rows[0]:
				at = minf(at,minf(limit,end-minimum)) if left else maxf(at,maxf(limit,start+minimum))
			var offset := clampf(at-float(item[field]),lo-start,hi-end)
			preview.start = lo if offset==lo-start else Keys.frame_boundary(start+offset,fps)
			preview.end = hi if offset==hi-end else Keys.frame_boundary(end+offset,fps)
			Keys.shift_source_origins(preview,offset)
		else:
			minimum = maxf(minimum,board._aligned_minimum(item))
			var guide := PackedFloat64Array([start,end])
			if left:
				guide[0] = clampf(target,lo,minf(limit,end-minimum))
			else:
				guide[1] = clampf(target,maxf(limit,start+minimum),hi)
			Media.correct(board._canvas,item,left,guide,board._timeline.fixed_media_start,
				Points.limit(item,false,fps) if left and item.has("midpoints") else 0.0)
			if guide[0]!=start or guide[1]!=end:
				board._apply_single_edge(preview,left,guide)
		if i==rows[0]:
			target = preview[field]
		previews[i] = preview
		edges[i] = PackedFloat64Array([preview.start,preview.end])
		duration = maxf(duration,preview.end)
	return {"preview":previews,"edges":edges,"duration":duration,"target":target}


func commit(board: Control, row: int, result: Dictionary, at: float) -> void:
	if not valid(board.shot.tracks) or result.is_empty():
		return
	var draft: Dictionary = board.shot.duplicate()
	draft.duration = result.duration
	draft.tracks = board.shot.tracks.duplicate()
	for i in rows:
		draft.tracks[i] = result.preview[i]
	# 端合わせでは選択した分割片同士も重なる。後から選んだ片を先に分離する。
	for j in range(rows.size()-1,-1,-1):
		var i := rows[j]
		var item: Dictionary = draft.tracks[i]
		if item.has("split_group") and item!=board.shot.tracks[i]:
			draft = Split.prepare(draft,[item.id],0.0)
	var problem := Keys.Cuts.validate(draft)
	if not problem.is_empty():
		board._show_track_status(problem)
		return
	var before: Dictionary = board._edit_view()
	var changed: bool = draft.tracks!=board.shot.tracks
	if changed:
		board.pause()
		board.shot.duration = draft.duration
		board.shot.tracks = draft.tracks
	board._select_band(row,false,not board._timeline.select_group_on_click)
	if changed:
		board._changed("選択した帯の端をそろえる",before)
	else:
		board.seek(at)
