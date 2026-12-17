# 閉じた通常下見で素材の左右・上下だけを反転する。作品には書かない。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const MARK := "_preview_orientation_flip"
const LEFT_RIGHT := "左右反転"
const TOP_BOTTOM := "上下反転"
const CHANNELS := ["輝度反転", "色相反転", "透明度反転"]
const CONTROLS := [Cuts.GROUP_CONTROL, Cuts.CAMERA_CONTROL, Cuts.TIME_CONTROL_OBJECT, Cuts.IMAGE_COMPOSITE]


# 単独で有効な付加効果だけ。色・αの反転や壊れた外部値は通さない。
static func axes(effects: Variant) -> int:
	if not effects is Array or effects.size() != 1 or not effects[0] is Dictionary:
		return 0
	var effect: Dictionary = effects[0]
	if (
		effect.get("kind") != "effect_band" or effect.get("filter_name") != "反転"
		or not effect.get("enabled") is bool or not effect.enabled
	):
		return 0
	var options: Variant = effect.get("filter_options")
	if (
		not options is Dictionary or options.size() != 5
		or not options.get(LEFT_RIGHT) is bool or not options.get(TOP_BOTTOM) is bool
	):
		return 0
	for key: String in CHANNELS:
		if not options.get(key) is bool or options[key]:
			return 0
	return int(options[LEFT_RIGHT]) | (int(options[TOP_BOTTOM]) << 1)


# 停止時に変えた値も、下見に渡す姿勢の差分として比較する。
static func stamp(frame: Dictionary, shot: Dictionary, inside_composition: bool) -> void:
	var pose: Dictionary = frame.pose
	if (
		inside_composition or not frame.children.is_empty() or not frame.clip_runs.is_empty()
		or not pose.get("frame_buffers", []).is_empty() or not pose.get("clip_masks", []).is_empty()
		or not pose.glow_regions.is_empty() or not pose.distortion_regions.is_empty() or not pose.grayscale_regions.is_empty()
	):
		return
	var checked := false
	for item: Dictionary in pose.portraits:
		var track: Dictionary = item.track
		if not track.has("attached_effects") or float(item.pose.opacity) <= 0.0:
			continue
		var bits := axes(track.attached_effects)
		if bits == 0 or not _ordinary(item, track):
			continue
		if not checked:
			for band: Dictionary in shot.get("tracks", []):
				if band.kind in CONTROLS:
					return
			checked = true
		var copy: Dictionary = item.pose.duplicate()
		copy[MARK] = bits
		item.pose = copy


# 静止PNGと普通図形以外、別画面で加工されるものは元の描画へ返す。
static func _ordinary(item: Dictionary, track: Dictionary) -> bool:
	if (
		track.get("run_during_wait", false) or track.has("mask") or track.has("clip_base")
		or track.has("video") or track.has("frame_source") or track.has("trail")
		or item.has("trail_key") or item.has("frame_clip") or not item.get("mask", {}).is_empty()
		or item.get("blend", "normal") != "normal" or not item.get("portrait_frame", {}).is_empty()
		or not Cuts.figure_outline(item.pose).is_empty()
	):
		return false
	var flags := Cuts.heading_flags(track)
	if flags.upper or flags.light:
		return false
	if track.kind == Cuts.FRAME_CLIP:
		return item.has("figure") and item.figure.type != "背景"
	return track.kind == "portrait" and String(item.get("source", "")).get_extension().to_lower() == "png"


# 元の矩形の中でだけ入れ替える。対象の支点から舞台への行列は呼び出し側で従来どおり。
static func reflection(rect: Rect2, bits: int) -> Transform2D:
	var signs := Vector2(-1.0 if bits & 1 else 1.0, -1.0 if bits & 2 else 1.0)
	return Transform2D(Vector2(signs.x, 0.0), Vector2(0.0, signs.y), rect.get_center() * (Vector2.ONE - signs))
