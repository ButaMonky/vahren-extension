# タイムラインで複写した帯。元の場面を変更せず、貼り付け全体を検査する。
extends RefCounted

const Layers := preload("cutscene_layers.gd")
const Tools := preload("cutscene_key_tools.gd")
const Cuts := preload("cutscene_sample.gd")


static func capture(shot: Dictionary, ids: Dictionary) -> Array[Dictionary]:
	var bands: Array[Dictionary] = []
	for track: Dictionary in shot.tracks:
		if ids.has(track.id) and not track.get("locked", false):
			var copy := track.duplicate(true)
			copy.layer = Layers.of(shot, track)
			bands.append(copy)
	return bands


# 分割元が選択外でも、複写した断片には共通の新しいグループ名を割り当てる。
static func _new_ids(model: Dictionary, bands: Array[Dictionary]) -> Dictionary:
	var used := {}
	for track: Dictionary in model.tracks:
		used[track.id] = true
		used[track.get("split_group", track.id)] = true
	var names := {}
	var n := 0
	for track: Dictionary in bands:
		for old: String in [track.id, track.get("split_group", track.id)]:
			if names.has(old):
				continue
			n += 1
			while used.has("copy_%d" % n):
				n += 1
			names[old] = "copy_%d" % n
	return names


static func paste(shot: Dictionary, bands: Array[Dictionary], at: float, same_scene := true) -> Dictionary:
	var model := shot.duplicate(true)
	Layers.normalize(model)
	var copies := bands.duplicate(true)
	preload("cutscene_band_groups.gd").remap(model, copies)
	var names := _new_ids(model, copies)
	if not same_scene:
		for band: Dictionary in copies:
			for ref: String in [band.get("clip_base", ""), band.get("followup", {}).get("parent", ""),
					band.get("bone_emitter", {}).get("portrait", "")]:
				if not ref.is_empty() and not names.has(ref):
					return {"problem": "別の場面へは参照先の帯「%s」も一緒にコピーしてください。" % ref}
	var ids := {}
	var first := INF
	for track: Dictionary in copies:
		for field: String in ["id", "split_group", "clip_base"]:
			if track.has(field) and names.has(track[field]):
				track[field] = names[track[field]]
		if track.has("followup") and names.has(track.followup.parent):
			track.followup.parent = names[track.followup.parent]
		if track.has("bone_emitter") and names.has(track.bone_emitter.portrait):
			track.bone_emitter.portrait = names[track.bone_emitter.portrait]
		first = minf(first, track.start)
		ids[track.id] = true
	# クリッピングの土台と子は描画順でも連続させる。既存の列には割り込ませない。
	if copies.any(func(t: Dictionary) -> bool: return t.has("clip_base") and names.values().has(t.clip_base)):
		var offset := Layers.max_layer(model) + 1 - int(copies[0].layer)
		for copy: Dictionary in copies:
			copy.layer += offset
			if not Layers.valid_value(copy.layer):
				return {"problem": "クリッピングをまとめて貼れる空き段がありません。"}
	model.tracks.append_array(copies)
	var plan := Tools.group_drag_plan(model, ids.keys(), at - first, 0)
	if not plan.problem.is_empty():
		return plan
	model.duration = plan.duration
	for track: Dictionary in copies:
		track.start += plan.shift
		track.end += plan.shift
		Tools.shift_source_origins(track, plan.shift)
	Layers.sort(model)
	return {"problem": Cuts.validate(model), "shot": model, "ids": ids, "at": first + plan.shift}
