# ファイルを離した位置を、読み込み前に時間軸の段とフレームに変換する。
extends RefCounted

const TimeUnits := preload("cutscene_time_units.gd")
const SceneValues := preload("cutscene_scene_values.gd")
const Layers := preload("cutscene_layers.gd")
const Tools := preload("cutscene_key_tools.gd")


static func at_point(line: Control, point: Vector2) -> Dictionary:
	if not Rect2(Vector2.ZERO, line.size).has_point(point):
		point = line.last_drop_point()
	if not Rect2(Vector2.ZERO, line.size).has_point(point) or point.x < line.LABELS:
		return {}
	var row: Dictionary = line._row_data(point)
	if row.is_empty():
		return {}
	var frame := floori(line.ruler_time(point.x) * line.FPS + 0.000001)
	# 先頭と末尾を含む80px分を、終了時刻が開区間の帯へ変換する。
	var frames_per_pixel: float = line._visible_duration() * line.FPS / line._timeline_width()
	var length := floori(80.0 * frames_per_pixel + 0.000001) + 1
	return {"layer": int(row.layer), "at": frame / float(line.FPS), "still_length": length / float(line.FPS)}


static func from_window(line: Control, window: Window) -> Dictionary:
	if not line.is_visible_in_tree() or line.get_window() != window:
		return {}
	var hovered := window.gui_get_hovered_control()
	if hovered != line and (hovered == null or not line.is_ancestor_of(hovered)):
		return {}
	return at_point(line, line.get_local_mouse_position())


# まとまりを一度に動かし、映像と音声、PSDの各段の同期を保つ。
static func arrange(model: Dictionary, additions: Array[Dictionary], target: Dictionary, stills_only := false) -> String:
	var ids := []
	var occupied := {}
	for track: Dictionary in model.tracks:
		if track.get("locked", false):
			occupied[Layers.layer_of(track)] = true
	var sounds: Dictionary = {}
	for i in additions.size():
		var layer := int(target.layer) + i
		# 分離する音声は、先に映像の配置時刻が決まってから下の空き段を探す。
		if target.get("separate_audio", false) and i > 0 and additions[i].kind == "audio" and additions[i - 1].has("video"):
			sounds[additions[i].id] = layer
			continue
		if not Layers.valid_value(layer):
			return "素材を置ける段がありません。"
		if occupied.has(layer) or Layers.reserved(model, layer):
			return "鍵のかかった段には置けません。"
		additions[i].layer = layer
		ids.append(additions[i].id)
	if stills_only:
		_place_stills(model, additions, target)
		return ""
	var placement := model
	if not sounds.is_empty():
		placement = model.duplicate()
		placement.tracks = model.tracks.filter(func(item: Dictionary) -> bool: return not sounds.has(item.id))
	var plan := Tools.group_drag_plan(placement, ids, target.at, 0)
	if not plan.problem.is_empty():
		return plan.problem
	for track: Dictionary in additions:
		track.start += plan.shift
		track.end += plan.shift
		Tools.shift_source_origins(track, plan.shift)
	for track: Dictionary in additions:
		if not sounds.has(track.id):
			continue
		var layer: int = sounds[track.id]
		while Layers.valid_value(layer) and (occupied.has(layer) or Layers.reserved(placement, layer) \
				or Layers.overlaps(placement, layer, track.start, track.end)):
			layer += 1
		if not Layers.valid_value(layer):
			return "音声を置ける段がありません。"
		track.layer = layer
		placement.tracks.append(track)
	model.duration = plan.duration
	Layers.sort(model)
	return ""

# 静止画は各段で独立に、重なる帯の直後から次の帯の手前までに収める。
static func _place_stills(model: Dictionary, additions: Array[Dictionary], target: Dictionary) -> void:
	var by_layer := {}
	for i in model.tracks.size() - additions.size():
		var fixed: Dictionary = model.tracks[i]
		var layer := Layers.layer_of(fixed)
		if layer >= target.layer and layer < target.layer + additions.size():
			by_layer.get_or_add(layer, []).append(fixed)
	for track in additions:
		var at := float(target.at)
		var until := INF
		var bands: Array = by_layer.get(track.layer, [])
		bands.sort_custom(func(a,b): return a.start < b.start)
		for fixed: Dictionary in bands:
			if fixed.end <= at:
				continue
			if fixed.start <= at + 0.00000001:
				at = fixed.end
			else:
				until = fixed.start
				break
		track.start = at
		track.end = minf(until, Tools.frame_boundary(at + track.end, SceneValues.rate(model)))
		model.duration = maxf(model.duration, track.end)
	Layers.sort(model)
