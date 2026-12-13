# ファイルを離した位置を、読み込み前に時間軸の段とフレームに変換する。
extends RefCounted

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
	return {"layer": int(row.layer), "at": frame / float(line.FPS)}


static func from_window(line: Control, window: Window) -> Dictionary:
	if not line.is_visible_in_tree() or line.get_window() != window:
		return {}
	var hovered := window.gui_get_hovered_control()
	if hovered != line and (hovered == null or not line.is_ancestor_of(hovered)):
		return {}
	return at_point(line, line.get_local_mouse_position())


# まとまりを一度に動かし、映像と音声、PSDの各段の同期を保つ。
static func arrange(model: Dictionary, additions: Array[Dictionary], target: Dictionary) -> String:
	var ids := []
	var occupied := {}
	for track: Dictionary in model.tracks:
		if track.get("locked", false):
			occupied[Layers.layer_of(track)] = true
	for i in additions.size():
		var layer := int(target.layer) + i
		if not Layers.valid_value(layer):
			return "素材を置ける段がありません。"
		if occupied.has(layer) or Layers.reserved(model, layer):
			return "鍵のかかった段には置けません。"
		additions[i].layer = layer
		ids.append(additions[i].id)
	var plan := Tools.group_drag_plan(model, ids, target.at, 0)
	if not plan.problem.is_empty():
		return plan.problem
	for track: Dictionary in additions:
		track.start += plan.shift
		track.end += plan.shift
		Tools.shift_source_origins(track, plan.shift)
	model.duration = plan.duration
	Layers.sort(model)
	return ""
