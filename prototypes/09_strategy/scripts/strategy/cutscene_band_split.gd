# 編集メニュー・S・帯の右クリックで、選択帯のうち再生位置をまたぐものだけを一度に分ける。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Groups := preload("cutscene_band_groups.gd")


static func active(board: Control) -> bool:
	return board._ctrl_bands or board._band_selection.size() > 1


static func crosses(track: Dictionary, at: float, minimum: float) -> bool:
	return at >= track.start + minimum - 0.000001 and at <= track.end - minimum + 0.000001


static func targets(board: Control, at: float, ids: Dictionary) -> Dictionary:
	var result := {}
	for track: Dictionary in board.shot.tracks:
		if ids.has(track.id) and crosses(track, at, board.TRACK_MIN_LENGTH):
			result[track.id] = true
	return result


# 参照元と参照先を一緒に選んでも、片方だけ分割した状態を作らない。
static func plan(board: Control, at: float, selection: Dictionary, focus: int) -> Dictionary:
	if Groups.protected_group(board.shot, selection):
		return {"problem": "組に鍵のかかった帯があります。"}
	var ids := targets(board, at, selection)
	if ids.is_empty():
		return {"problem": "再生位置を選んだ帯の中に置いてください。"}
	var shot: Dictionary = board.shot
	var reserved := {}
	var pairs := {}
	for track: Dictionary in shot.tracks:
		if selection.has(track.id) and track.get("locked", false):
			return {"problem": "鍵をかけた帯は分割できません。"}
		reserved[track.id] = true
		reserved[track.get("split_group", track.id)] = true
		if ids.has(track.get("bone_emitter", {}).get("portrait", "")):
			return {"problem": "粒子の発生に使う立ち絵は、粒子帯で骨の指定を外してから分割してください。"}
		if track.get("kind") == Cuts.GPU_PARTICLE:
			var link := Cuts.gpu_link_ids(track)
			if ids.has(link.object) or ids.has(link.attach):
				return {"problem": "GPU粒子が使う帯は、発生源と付いていく先を外してから分割してください。"}
		if ids.has(track.get("followup", {}).get("parent", "")) or (ids.has(track.id) and track.has("followup")):
			return {"problem": "粒子連鎖で使う帯は、連鎖の設定を外してから分割してください。"}
		var group := Groups.group_of(track)
		if ids.has(track.id) and not group.is_empty():
			pairs[group] = 0
	var names := Groups.fresh(shot, pairs.size() * 2)
	var offset := 0
	for group: String in pairs:
		pairs[group] = offset
		offset += 2
	var draft := shot.duplicate()
	var arranged := []
	var primary := -1
	var serial := 0
	for index in shot.tracks.size():
		var track: Dictionary = shot.tracks[index]
		if ids.has(track.id):
			serial += 1
			while reserved.has("split_%d" % serial):
				serial += 1
			var halves := Cuts.split_parts(track, at, "split_%d" % serial)
			var group := Groups.group_of(track)
			if pairs.has(group):
				# 元の組のうち分割しなかった帯は、左右のどちらにも混ぜない。
				halves[0].band_group = names[pairs[group]]
				halves[1].band_group = names[pairs[group] + 1]
			arranged.append_array(halves)
		else:
			arranged.append(track)
		if index == focus:
			primary = arranged.size() - 1
	draft.tracks = arranged
	return {"problem": Cuts.validate(draft), "shot": draft, "primary": primary}
