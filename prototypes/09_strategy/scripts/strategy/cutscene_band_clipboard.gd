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


static func paste(shot: Dictionary, bands: Array[Dictionary], at: float, same_scene := true, target_layer := false) -> Dictionary:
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
	_remap_references(copies, names)
	for track: Dictionary in copies:
		first = minf(first, track.start)
		ids[track.id] = true
	var arranged: Array = model.tracks + copies
	var child_layers := {}
	var copied_names := names.values()
	for copy: Dictionary in copies:
		if copy.has("clip_base") and copied_names.has(copy.clip_base):
			child_layers[copy.layer] = true
	if not child_layers.is_empty() and not Cuts.clipping_problem({"tracks": arranged}, true).is_empty():
		# 段内の描画順だけを変える。子の段の既存帯はコピーの後へ回し、
		# 実際の時刻の衝突は通常の一括移動に任せる。
		var earlier := []
		var later := []
		for track: Dictionary in model.tracks:
			if child_layers.has(track.layer):
				later.append(track)
			else:
				earlier.append(track)
		arranged = earlier + copies + later
		if not Cuts.clipping_problem({"tracks": arranged}, true).is_empty():
			# カーソル段が指定されたときは既存の組との時間差を移動後に判定する。
			if target_layer:
				var placed := _place(model, model.tracks + copies, ids, at, first)
				if placed.problem.is_empty():
					return placed
			var offset := Layers.max_layer(model) + 1 - int(copies[0].layer)
			for copy: Dictionary in copies:
				copy.layer += offset
				if not Layers.valid_value(copy.layer):
					return {"problem": "クリッピングをまとめて貼れる空き段がありません。"}
			arranged = model.tracks + copies
	return _place(model, arranged, ids, at, first)


static func _place(original: Dictionary, arranged: Array, ids: Dictionary, at: float, first: float) -> Dictionary:
	var model := original.duplicate()
	model.tracks = arranged
	var plan := Tools.group_drag_plan(model, ids.keys(), at - first, 0)
	if not plan.problem.is_empty():
		return plan
	model.duration = plan.duration
	for i in model.tracks.size():
		if not ids.has(model.tracks[i].id):
			continue
		var track: Dictionary = model.tracks[i].duplicate()
		model.tracks[i] = track
		track.start += plan.shift
		track.end += plan.shift
		Tools.shift_source_origins(track, plan.shift)
	Layers.sort(model)
	return {"problem": Cuts.validate(model), "shot": model, "ids": ids, "at": first + plan.shift}


static func _remap_references(copies: Array[Dictionary], names: Dictionary) -> void:
	for track: Dictionary in copies:
		for field: String in ["id", "split_group", "clip_base"]:
			if track.has(field) and names.has(track[field]):
				track[field] = names[track[field]]
		if track.has("followup") and names.has(track.followup.parent):
			track.followup.parent = names[track.followup.parent]
		if track.has("bone_emitter") and names.has(track.bone_emitter.portrait):
			track.bone_emitter.portrait = names[track.bone_emitter.portrait]


# 元の段の直下に同じ時刻で挿入する。鍵付きも含め、クリップボードは変更しない。
static func duplicate_layer(shot: Dictionary, layer: int) -> Dictionary:
	var model := shot.duplicate(true)
	Layers.normalize(model)
	if maxi(Layers.max_layer(model), Layers.last_named(model)) >= Layers.LAYER_HARD_MAX:
		return {"problem": "一番下のレイヤーを空けてから複製してください。"}
	var copies: Array[Dictionary] = []
	for track: Dictionary in model.tracks:
		if track.layer > layer:
			track.layer += 1
		elif track.layer == layer:
			var copy := track.duplicate(true)
			copy.layer = layer + 1
			copies.append(copy)
	Layers.remap_names(model, func(n: int) -> int: return n + 1 if n > layer else n)
	if Layers.reserved(model, layer):
		model.layer_locks[str(layer + 1)] = true
	if model.get("layer_names", {}).has(str(layer)):
		model.layer_names[str(layer + 1)] = model.layer_names[str(layer)]
	preload("cutscene_band_groups.gd").remap(model, copies)
	var names := _new_ids(model, copies)
	var copied_ids := {}
	for copy: Dictionary in copies:
		copied_ids[copy.id] = names[copy.id]
	_remap_references(copies, names)
	model.tracks.append_array(copies)
	Layers.sort(model)
	return {"problem": Cuts.validate(model), "shot": model, "copied_ids": copied_ids}
