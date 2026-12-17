# 通常の編集下見で、付加フェードの秒数を描画姿勢の不透明度にだけ反映する。
extends RefCounted

const Canvas := preload("cutscene_canvas.gd")
const Cuts := preload("cutscene_sample.gd")
const Attached := preload("cutscene_attached_effects.gd")
const IN := "effect_57_01"
const OUT := "effect_57_02"
const TARGETS := ["portraits", "texts", "backgrounds"]
const CONTROLS := [Cuts.GROUP_CONTROL, Cuts.CAMERA_CONTROL, Cuts.TIME_CONTROL_OBJECT, Cuts.IMAGE_COMPOSITE]


# 毎回作る sample を編集下見でだけ使う。作品・共通の描画経路・素材には書かない。
static func apply(frame: Dictionary, shot: Dictionary, inside_composition := false) -> void:
	var pose: Dictionary = frame.pose
	if inside_composition or not frame.children.is_empty() or not frame.clip_runs.is_empty() \
			or not pose.get("frame_buffers", []).is_empty() or not pose.get("clip_masks", []).is_empty() \
			or not pose.glow_regions.is_empty() or not pose.distortion_regions.is_empty() or not pose.grayscale_regions.is_empty():
		return
	var checked_path := false
	var at := float(frame.time)
	for key: String in TARGETS:
		for entry: Dictionary in pose[key]:
			var track: Dictionary = entry.track
			if not track.has("attached_effects"):
				continue
			var opacity := float(entry.pose.opacity)
			if opacity <= 0.0:
				continue
			var effects: Array = track.attached_effects
			var fade: Variant = effects[0] if effects.size() == 1 else null
			# 複数付加を確認するのは通常図形の新しい経路だけ。単独や別素材は従来のまま。
			if effects.size() > 1 and track.kind == Cuts.FRAME_CLIP and entry.has("figure") \
					and entry.figure.get("type", "背景") != "背景":
				fade = _only_enabled_fade(effects)
			if fade == null or not fade.enabled or fade.filter_name != "フェード" or not _ordinary(entry, track):
				continue
			if not checked_path:
				for band: Dictionary in shot.get("tracks", []):
					if band.kind in CONTROLS:
						return
				checked_path = true
			var factor := _opacity_at(track, fade.properties, at)
			if factor < 1.0:
				entry.pose.opacity = opacity * factor


# 明示OFFの付加は数えない。有効2件目・別種・不正があれば従来の描画に戻す。
static func _only_enabled_fade(effects: Array) -> Variant:
	var picked: Variant = null
	for item: Variant in effects:
		if not item is Dictionary or not item.get("enabled") is bool:
			return null
		if not item.enabled:
			continue
		if picked != null or item.get("kind") != Attached.Filters.EFFECT or item.get("filter_name") != "フェード":
			return null
		picked = item
	return picked if picked != null and Attached.valid(effects) else null


# 別の絵・時計・合成面を作る経路は変更しない。
static func _ordinary(entry: Dictionary, track: Dictionary) -> bool:
	if track.get("run_during_wait", false) or track.has("mask") or track.has("clip_base") \
			or track.has("trail") or track.has("video") or track.has("frame_source") \
			or entry.has("trail_key") or entry.get("blend", "normal") != "normal" \
			or not entry.get("portrait_frame", {}).is_empty():
		return false
	var flags := Cuts.heading_flags(track)
	if flags.upper or flags.light:
		return false
	if track.kind in ["background", "portrait"]:
		return String(entry.source).get_extension().to_lower() in Canvas.IMAGE_EXTENSIONS
	if track.kind == Cuts.FRAME_CLIP:
		return entry.has("figure") and Cuts.figure_outline(entry.pose).is_empty()
	if track.kind == "text":
		var style: Dictionary = track.get("text_style", {})
		var decoration := int(entry.pose.get("decoration", -1))
		return not entry.get("dialogue", false) and not style.get("individual", false) \
			and not style.get("auto_scroll", false) and (decoration == 0 \
			or (decoration < 0 and float(entry.pose.get("outline_size", 0.0)) <= 0.0))
	return false


# 分割前の時間を共有する帯では、切れ目からイン・アウトを掛け直さない。
static func _opacity_at(track: Dictionary, properties: Dictionary, at: float) -> float:
	var start := float(track.start)
	var end := float(track.end)
	if track.has("split_group") and track.has("key_start") and track.has("key_duration"):
		var origin := float(track.key_start)
		var limit := origin + float(track.key_duration)
		if origin <= start and limit >= end:
			start = origin
			end = limit
	var fade_in := float(properties[IN])
	var fade_out := float(properties[OUT])
	var entering := clampf((at - start) / fade_in, 0.0, 1.0) if fade_in > 0.0 else 1.0
	var leaving := clampf((end - at) / fade_out, 0.0, 1.0) if fade_out > 0.0 else 1.0
	return minf(entering, leaving)
