# 通常試遊・本編の普通PNG一帯にだけ、既存の付加フェードを借りる。
extends "cutscene_canvas.gd"

const Fade := preload("cutscene_preview_fade.gd")
const StoryAttached := preload("cutscene_attached_effects.gd")


func _init() -> void:
	_ordinary_layer_effects = true


func _apply_frame(frame: Dictionary, resolution: Vector2i, force := false) -> bool:
	return super._apply_frame(_fade_story_png_frame(frame,shot),resolution,force)


# 呼出側のframeも保存するtrackも変更しない。同じ入力を再評価しても前回のαは掛け直さない。
func _fade_story_png_frame(frame: Dictionary, document: Dictionary) -> Dictionary:
	if _inside_composition:
		return frame
	var pose: Dictionary = frame.pose
	var source: Array = pose.portraits
	var picked := -1
	for i: int in source.size():
		var portrait: Dictionary = source[i]
		if not _story_png_fade_target(portrait):
			continue
		if picked >= 0:
			return frame
		picked = i
	if picked < 0:
		return frame
	var isolated: Dictionary = source[picked].duplicate()
	isolated.pose = isolated.pose.duplicate()
	var base_opacity: float = float(isolated.pose.opacity)
	var scoped_pose: Dictionary = pose.duplicate()
	scoped_pose.portraits = [isolated]
	scoped_pose.backgrounds = []
	scoped_pose.texts = []
	var scoped_frame: Dictionary = frame.duplicate()
	scoped_frame.pose = scoped_pose
	Fade.apply(scoped_frame,document)
	if float(isolated.pose.opacity) == base_opacity:
		return frame
	var out: Array = source.duplicate()
	out[picked] = isolated
	scoped_pose.portraits = out
	scoped_pose.backgrounds = pose.backgrounds
	scoped_pose.texts = pose.texts
	return scoped_frame


static func _story_png_fade_target(art: Dictionary) -> bool:
	var track: Dictionary = art.track
	if track.kind != "portrait" or String(art.source).get_extension().nocasecmp_to("png") != 0 \
			or art.has("frame_clip") or art.has("figure") or art.has("trail_key") \
			or not Cuts.figure_outline(art.pose).is_empty():
		return false
	var effects: Variant = track.get(StoryAttached.KEY,[])
	if not effects is Array or effects.size() != 1 or not StoryAttached.valid(effects):
		return false
	var item: Dictionary = effects[0]
	return item.enabled and item.kind == StoryAttached.Filters.EFFECT \
		and item.filter_name == "フェード" and item.get("keys",{}) == {}
