# 編集下見の採時済みの姿勢だけを扱う。作品の帯・画像・共通プレビューには書かない。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Attached := preload("cutscene_attached_effects.gd")
const Clock := preload("cutscene_clock.gd")
const FPS := 60.0  # 編集タイムラインと同じ計時。エンジンの描画速度とは独立。
const SPEED := "effect_75_01"
const DUTY := "effect_75_02"
const RISE := "effect_75_03"
const FALL := "effect_75_04"
const ENTRY_TIME := "effect_67_01"
const ENTRY_INTERVAL := "effect_67_02"
const ENTRY_FIXED := "点滅間隔を一定にする"
const CONTROLS := [Cuts.GROUP_CONTROL, Cuts.CAMERA_CONTROL, Cuts.TIME_CONTROL_OBJECT, Cuts.IMAGE_COMPOSITE, Cuts.COMPOSITION]


# 付加名・種類だけを先に見て、対象外で値の検査や文書の走査をしない。
static func stamp(frame: Dictionary, shot: Dictionary, inside_composition: bool) -> void:
	if inside_composition or frame.pose.portraits.is_empty():
		return
	var pose: Dictionary = frame.pose
	if not frame.children.is_empty() or not frame.clip_runs.is_empty() or not pose.get("clip_masks", []).is_empty() \
			or not pose.get("frame_buffers", []).is_empty() or not pose.glow_regions.is_empty() \
			or not pose.distortion_regions.is_empty() or not pose.grayscale_regions.is_empty() or not pose.effects.is_empty():
		return
	var checked_scene := false
	var entry_camera := -1
	var at := float(frame.time)
	var portraits: Array = pose.portraits
	for i in portraits.size():
		var art: Dictionary = portraits[i]
		var track: Dictionary = art.track
		var effects: Variant = track.get("attached_effects")
		if not effects is Array or effects.size() != 1 or not effects[0] is Dictionary:
			continue
		var effect: Dictionary = effects[0]
		var title: Variant = effect.get("filter_name")
		var entrance: bool = title == "点滅して登場"
		if effect.get("kind") != Attached.Filters.EFFECT or (title != "点滅" and not entrance) \
				or not effect.get("enabled", false) or float(art.pose.opacity) <= 0.0 or not _ordinary(art, track):
			continue
		if not Attached.valid(effects):
			continue
		var props: Dictionary = effect.properties
		if entrance:
			# 全画面の背景は「点滅して登場」だけ除外する。
			if track.kind == Cuts.FRAME_CLIP and art.figure.type == "背景":
				continue
			if float(props[ENTRY_TIME]) < 0.1 or track.has("key_start") or track.has("split_group"):
				continue
		elif float(props[SPEED]) == 0.0:
			continue
		if not checked_scene:
			if not _ordinary_scene(shot):
				return
			checked_scene = true
		var gain := 1.0
		if entrance:
			# この付加だけはカメラのある場面を除く。別帯の通常点滅には影響させない。
			if entry_camera < 0:
				entry_camera = int(shot.get("tracks", []).any(
					func(row: Dictionary) -> bool: return row.kind in ["camera", Cuts.CAMERA_SHAKE]))
			if entry_camera != 0:
				continue
			gain = float(_entry_visible(at - float(track.start), float(props[ENTRY_TIME]),
				float(props[ENTRY_INTERVAL]), effect.filter_options[ENTRY_FIXED]))
		else:
			gain = _gain(at - Cuts.key_origin(track), props)
		if gain >= 1.0:
			continue
		var draw_only := art.duplicate()
		draw_only.pose = art.pose.duplicate()
		draw_only.pose.opacity = float(art.pose.opacity) * gain
		portraits[i] = draw_only


static func _ordinary_scene(shot: Dictionary) -> bool:
	for track: Dictionary in shot.get("tracks", []):
		if track.kind in CONTROLS or track.get("run_during_wait", false) or Cuts.Message.is_dialogue(track) \
				or track.kind == Cuts.Choice.KIND:
			return false
	for marker: Dictionary in shot.get("markers", []):
		if marker.get("kind") == Clock.KIND_STOP:
			return false
	return true


static func _ordinary(art: Dictionary, track: Dictionary) -> bool:
	if track.has("video") or track.has("frame_source") or track.has("mask") or track.has("clip_base") \
			or track.has("trail") or art.has("trail_key") or art.get("blend", "normal") != "normal" \
			or not art.get("portrait_frame", {}).is_empty():
		return false
	var flags := Cuts.heading_flags(track)
	if flags.light or flags.upper:
		return false
	if track.kind == Cuts.FRAME_CLIP:
		return art.has("figure") and Cuts.figure_outline(art.pose).is_empty()
	return track.kind == "portrait" and String(art.source).get_extension().to_lower() == "png"


# 時間をフレーム単位にし、時間の終端を含む以降は元の絵に戻す。
static func _entry_visible(age: float, duration: float, interval: float, fixed: bool) -> bool:
	if not is_finite(age) or age < 0.0 or age >= duration:
		return true
	var total := duration * FPS
	var edge := total * 0.0001  # 採時の境界で隣の区間へ振れないよう、同じ側を取る。
	if fixed:
		var remaining := (duration - age) * FPS
		return posmod(floori((remaining - edge) / interval), 2) == 0
	# 変速は曲線の区間境界を越えたコマだけ点灯する。
	var progress := (age * FPS + edge) / total
	var next := progress + interval / total
	var bands := total / interval * 0.5
	return floorf(progress * progress * bands) != floorf(next * next * bands)


# 60fpsの区間を先に割り振り、1コマ進めた地点で傾きを採る。両端の割合は明示的な恒等・全消灯。
static func _gain(age: float, properties: Dictionary) -> float:
	var duty := float(properties[DUTY]) / 100.0
	if duty == 0.0 or duty == 1.0:
		return duty
	var cycle_frames := roundi(FPS / float(properties[SPEED]))
	var light_time := maxf(1, floorf(cycle_frames * duty)) / FPS
	var dark_time := maxf(1, floorf(cycle_frames * (1.0 - duty))) / FPS
	var phase := fposmod(age + 0.0001, light_time + dark_time)
	if phase < light_time:
		var rise_time := light_time * (1.0 - float(properties[RISE]) / 100.0)
		return minf((phase + 1.0 / FPS) / rise_time, 1.0) if rise_time > 0.0 else 1.0
	var fall_time := dark_time * (1.0 - float(properties[FALL]) / 100.0)
	return maxf(1.0 - (phase - light_time + 1.0 / FPS) / fall_time, 0.0) if fall_time > 0.0 else 0.0
