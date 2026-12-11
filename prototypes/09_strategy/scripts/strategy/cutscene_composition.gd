# 同じ戦略作品の演出をイベントIDと場面IDで参照し、再生用の台本を組み立てる。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")


# 選択肢には場面の表示名と長さを添え、保存には変わらないIDだけを使う。
static func choices(project: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _index(project).values():
		result.append({"event": entry.event, "node": entry.node, "label": entry.label,
			"duration": float(entry.shot.get("duration", 0.0))})
	return result


# 編集中の台本を変更せず、現在の参照先に基づく再生用の台本を返す。
static func resolve(shot: Dictionary, project: Dictionary, origin: Dictionary = {}) -> Dictionary:
	return _resolve(shot, _index(project), [origin.get("event", ""), origin.get("node", "")])


# 分割の候補を仮に置き、参照元も含めて正常だった場面が再生できることを確かめる。
static func replacement_problem(shot: Dictionary, project: Dictionary, origin: Dictionary) -> String:
	var indexed := _index(project)
	var key := [origin.get("event", ""), origin.get("node", "")]
	var problem: String = _resolve(shot, indexed, key).problem
	if not problem.is_empty() or not indexed.has(key):
		return problem

	var before := indexed.duplicate()
	var replacement: Dictionary = indexed[key].duplicate()
	replacement.shot = shot
	indexed[key] = replacement
	var seen := {key: true}
	var pending: Array[Array] = [key]
	while not pending.is_empty():
		var target: Array = pending.pop_back()
		for ref_key: Array in indexed:
			var entry: Dictionary = indexed[ref_key]
			if seen.has(ref_key) or not _uses(entry.shot, target[0], target[1], 0):
				continue
			seen[ref_key] = true
			pending.append(ref_key)
			problem = _resolve(entry.shot, indexed, ref_key).problem
			if not problem.is_empty() and _resolve(entry.shot, before, ref_key).problem.is_empty():
				return "この分割で「%s」を再生できなくなります。%s" % [entry.label, problem]
	return ""


# 参照切れや循環があるとき、作品の検査から参照している場面を選べるようにする。
static func issues(project: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var indexed := _index(project)
	for key: Array in indexed:
		var entry: Dictionary = indexed[key]
		if not _has_compositions(entry.shot):
			continue
		var resolved := _resolve(entry.shot, indexed, key)
		if not resolved.problem.is_empty():
			result.append({"event": entry.event, "node": entry.node, "label": entry.label, "problem": resolved.problem})
	return result


# 他の場面から使われている演出を削除するときに、参照している場面を示す。
static func referrer(project: Dictionary, event: String, node: String) -> String:
	for entry: Dictionary in _index(project).values():
		if _uses(entry.shot, event, node, 0):
			return entry.label
	return ""


# イベントをまとめて消す場合は、同じイベントにある演出からの参照を除く。
static func event_referrer(project: Dictionary, event: String) -> String:
	for entry: Dictionary in _index(project).values():
		if entry.event != event and _uses(entry.shot, event, "", 0):
			return entry.label
	return ""


static func _index(project: Dictionary) -> Dictionary:
	var result := {}
	var events: Variant = project.get("events", [])
	if not events is Array:
		return result
	for event: Variant in events:
		if not event is Dictionary or not event.get("id") is String or not event.get("nodes") is Array:
			continue
		for node: Variant in event.nodes:
			if not node is Dictionary or node.get("kind") != "shot" or not node.get("id") is String or not node.get("shot") is Dictionary:
				continue
			var key := [event.id, node.id]
			result[key] = {"event": event.id, "node": node.id, "shot": node.shot,
				"label": "%s ／ %s" % [event.get("name", event.id), node.get("title", node.id)]}
	return result


static func _resolve(shot: Dictionary, indexed: Dictionary, origin: Array) -> Dictionary:
	var problem := Cuts.validate(shot)
	if not problem.is_empty() or not _has_compositions(shot):
		return {"shot": shot if problem.is_empty() else {}, "problem": problem}
	var active := {}
	if not String(origin[0]).is_empty() and not String(origin[1]).is_empty():
		active[origin] = true
	var limit := {"tracks": 0, "problem": ""}
	var output := _expand(shot, indexed, active, limit, 0)
	if limit.problem.is_empty():
		limit.problem = Cuts.validate(output)
	return {"shot": output if limit.problem.is_empty() else {}, "problem": limit.problem}


static func _has_compositions(shot: Dictionary) -> bool:
	var tracks: Variant = shot.get("tracks", [])
	if not tracks is Array:
		return false
	return tracks.any(func(track: Variant): return track is Dictionary and track.get("kind") == "composition")


# 選択した参照先だけをその場で展開し、階層の途中で元に戻る参照を止める。
static func _expand(shot: Dictionary, indexed: Dictionary, active: Dictionary, limit: Dictionary, depth: int) -> Dictionary:
	var tracks: Variant = shot.get("tracks")
	if not tracks is Array:
		limit.problem = "参照先の演出にトラックがありません。"
		return {}
	limit.tracks += tracks.size()
	if depth > Cuts.COMPOSITION_MAX_DEPTH or limit.tracks > Cuts.COMPOSITION_MAX_TRACKS:
		limit.problem = "演出の参照は%d階層・合計%dトラックまでです。" % [Cuts.COMPOSITION_MAX_DEPTH, Cuts.COMPOSITION_MAX_TRACKS]
		return {}
	var output := shot.duplicate()
	output.tracks = []
	for raw: Variant in tracks:
		if not raw is Dictionary:
			limit.problem = "参照先のトラックを確認してください。"
			return {}
		var track: Dictionary = raw.duplicate()
		if track.get("kind") == "composition":
			var child := _expand_track(track, indexed, active, limit, depth + 1)
			if not limit.problem.is_empty():
				return {}
			# 再生時にだけ参照元を残し、別の配置から同じ原文を識別できるようにする。
			if track.has("shot_ref"):
				track.playback_reference = [track.shot_ref.event, track.shot_ref.node]
			else:
				track.erase("playback_reference")
			track.erase("shot_ref")
			track["shot"] = child
		output.tracks.append(track)
	return output


static func _expand_track(track: Dictionary, indexed: Dictionary, active: Dictionary, limit: Dictionary, depth: int) -> Dictionary:
	var ref: Variant = track.get("shot_ref")
	if track.has("shot") and not track.has("shot_ref") and track.shot is Dictionary:
		return _expand(track.shot, indexed, active, limit, depth)
	if track.has("shot") or not ref is Dictionary or not ref.get("event") is String or not ref.get("node") is String:
		limit.problem = "演出を参照するトラック「%s」の参照先を確認してください。" % track.get("id", "")
		return {}
	var target := [ref.event, ref.node]
	if not indexed.has(target):
		limit.problem = "参照する演出「%s ／ %s」が見つかりません。" % target
		return {}
	var entry: Dictionary = indexed[target]
	if active.has(target):
		limit.problem = "演出の参照が「%s」で循環しています。" % entry.label
		return {}
	active[target] = true
	var result := _expand(entry.shot, indexed, active, limit, depth)
	active.erase(target)
	return result


# 場面IDが空ならイベント全体を調べ、埋め込んだ演出の内側も探す。
static func _uses(shot: Dictionary, event: String, node: String, depth: int) -> bool:
	if depth > Cuts.COMPOSITION_MAX_DEPTH or not shot.get("tracks", []) is Array:
		return false
	for track: Variant in shot.get("tracks", []):
		if not track is Dictionary or track.get("kind") != "composition":
			continue
		var ref: Variant = track.get("shot_ref")
		if ref is Dictionary and ref.get("event") == event and (node.is_empty() or ref.get("node") == node):
			return true
		if track.get("shot") is Dictionary and _uses(track.shot, event, node, depth + 1):
			return true
	return false
