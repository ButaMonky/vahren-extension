# 編集下見の切り抜きへ渡す4辺と、1回の描画で使う矩形を計算する。
# 素材・姿勢・既存のマスクを編集せず、元の位置を維持する。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const MARK := "_preview_rectangular_clip"
const CONTROLS := [Cuts.GROUP_CONTROL, Cuts.CAMERA_CONTROL, Cuts.TIME_CONTROL_OBJECT, Cuts.IMAGE_COMPOSITE]
const EDGES := ["filter_07_01", "filter_07_02", "filter_07_03", "filter_07_04"]
const CHANGE_CENTER := "中心の位置を変更"


# 有効な通常クリッピングが1件で、他が明示OFFなら上・下・左・右を返す。
static func enabled_edges(effects: Array) -> Vector4:
	var count := effects.size()
	if count == 0:
		return Vector4.ZERO
	var selected := 0
	if count > 1:
		selected = -1
		for i: int in range(count):
			var item: Variant = effects[i]
			if not item is Dictionary or not item.get("enabled") is bool:
				return Vector4.ZERO
			if item.enabled:
				if selected >= 0:
					return Vector4.ZERO
				selected = i
		if selected < 0:
			return Vector4.ZERO
	if not effects[selected] is Dictionary:
		return Vector4.ZERO
	var effect: Dictionary = effects[selected]
	if effect.get("kind") != "effect_band" or effect.get("filter_name") != "クリッピング" \
			or not effect.get("enabled") is bool or not effect.enabled:
		return Vector4.ZERO
	if count > 1 and not preload("cutscene_attached_effects.gd").valid(effects):
		return Vector4.ZERO
	var options: Variant = effect.get("filter_options")
	if not options is Dictionary or not options.get(CHANGE_CENTER) is bool or options[CHANGE_CENTER]:
		return Vector4.ZERO
	var properties: Variant = effect.get("properties")
	if not properties is Dictionary:
		return Vector4.ZERO
	var result := Vector4.ZERO
	for i: int in range(EDGES.size()):
		var value: Variant = properties.get(EDGES[i])
		if not (value is float or value is int) or not is_finite(value) \
				or value < 0.0 or value > 4000.0 or value != roundf(value):
			return Vector4.ZERO
		result[i] = float(value)
	return result


# サンプルに有限な4辺を残して、停止したままでも親の既存差分判定を働かせる。
static func stamp(frame: Dictionary, shot: Dictionary, inside_composition: bool) -> void:
	var pose: Dictionary = frame.pose
	if inside_composition or not frame.children.is_empty() or not frame.clip_runs.is_empty() \
			or not pose.get("frame_buffers", []).is_empty() or not pose.get("clip_masks", []).is_empty() \
			or not pose.glow_regions.is_empty() or not pose.distortion_regions.is_empty() or not pose.grayscale_regions.is_empty():
		return
	var checked_path := false
	for item: Dictionary in pose.portraits:
		var track: Dictionary = item.track
		if not track.has("attached_effects") or not _ordinary(item, track) or float(item.pose.opacity) <= 0.0:
			continue
		var values := enabled_edges(track.attached_effects)
		if values == Vector4.ZERO:
			continue
		if not checked_path:
			for band: Dictionary in shot.get("tracks", []):
				if band.kind in CONTROLS:
					return
			checked_path = true
		var copy: Dictionary = item.pose.duplicate()
		copy[MARK] = values
		item.pose = copy


# 既存のマスク、別画面、別の時計を使う帯は従来の描画経路に残す。
static func _ordinary(item: Dictionary, track: Dictionary) -> bool:
	if track.get("run_during_wait", false) or track.has("mask") or track.has("clip_base") \
			or track.has("video") or track.has("frame_source") or track.has("trail") or item.has("trail_key") \
			or not item.get("mask", {}).is_empty() or item.get("blend", "normal") != "normal" \
			or not item.get("portrait_frame", {}).is_empty() or not Cuts.figure_outline(item.pose).is_empty():
		return false
	var flags := Cuts.heading_flags(track)
	if flags.upper or flags.light:
		return false
	if track.kind == Cuts.FRAME_CLIP:
		return item.has("figure") and item.figure.type != "背景"
	return track.kind == "portrait" and String(item.get("source", "")).get_extension().to_lower() == "png"


# 元の領域を削った割合だけ描画位置も動かし、固定された足元と倍率を維持する。
static func slice(source: Rect2, destination: Rect2, edges: Vector4) -> Dictionary:
	if not source.is_finite() or not destination.is_finite() or not source.has_area() or not destination.has_area() \
			or not edges.is_finite() or minf(minf(edges.x, edges.y), minf(edges.z, edges.w)) < 0.0:
		return {}
	var removed := Vector2(edges.z, edges.x)
	var rest := source.size - removed - Vector2(edges.w, edges.y)
	if rest.x <= 0.0 or rest.y <= 0.0:
		return {}
	var scale := destination.size / source.size
	return {"source": Rect2(source.position + removed, rest),
		"destination": Rect2(destination.position + removed * scale, rest * scale)}
