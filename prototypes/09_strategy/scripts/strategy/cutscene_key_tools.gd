# 選択したキーを舞台の秒で編集し、各帯の曲線の時刻に戻す。
extends RefCounted

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const TIME_EPSILON := 0.000001
const PORTRAIT_ASSET_CHANNELS := ["clip", "expression", "mouth"]


# 並べ替えても選択先を見つけられるよう、帯のIDから現在の位置を引く。
static func track_index(shot: Dictionary, id: String) -> int:
	return shot.tracks.find_custom(func(track: Dictionary) -> bool: return track.id == id)


# 帯のキー時刻は、曲線の基準点からの相対秒。
static func key_index(track: Dictionary, prop: String, offset: float) -> int:
	var keys: Array = track.get("keys", {}).get(prop, [])
	return keys.find_custom(func(key: Array) -> bool: return float(key[0]) == offset)


# コピー後に元のキーを編集しても、値と制御点を保つ。
static func capture(shot: Dictionary, selection: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for ref: Array in selection:
		var index := track_index(shot, ref[0])
		if index < 0:
			continue
		var track: Dictionary = shot.tracks[index]
		var prop: String = ref[1]
		var offset: float = ref[2]
		var at := Cuts.key_origin(track) + offset
		var key := key_index(track, prop, offset)
		if key < 0 or not Cuts.channels_for(track).has(prop) or at < float(track.start) - TIME_EPSILON \
				or at > float(track.end) + TIME_EPSILON:
			continue
		var entry := {"ref": ref.duplicate(), "key": track.keys[prop][key].duplicate(true),
			"at": at, "kind": track.kind, "source": track.get("source", "")}
		var control := Cuts.expression_parameter(track, prop)
		if not control.is_empty():
			entry.expression_name = control.name
		entries.append(entry)
	return entries


# 先頭のキーは舞台上の秒で決める。
static func first_time(entries: Array[Dictionary]) -> float:
	var first := INF
	for entry: Dictionary in entries:
		first = minf(first, entry.at)
	return first


# 候補をすべて評価し、衝突や範囲違反があれば元の演出を保つ。
static func transform(shot: Dictionary, entries: Array[Dictionary], target: float, factor: float,
		moving: bool, destination: Array = []) -> Dictionary:
	if entries.is_empty():
		return _problem("先にキーを選んでください。")
	if not is_finite(target) or not is_finite(factor) or factor <= 0.0:
		return _problem("時刻と倍率を確認してください。倍率は0より大きい数です。")
	var draft := shot.duplicate()
	draft.tracks = shot.tracks.duplicate()
	var copied := {}
	var groups := {}
	var anchor := first_time(entries)
	if moving:
		for entry: Dictionary in entries:
			var ref: Array = entry.ref
			var index := track_index(shot, ref[0])
			if index < 0:
				return _problem("選んだ帯がなくなりました。")
			var track := _editable_track(draft, copied, index)
			var prop: String = ref[1]
			var remove := key_index(track, prop, ref[2])
			if remove < 0:
				return _problem("選んだキーがなくなりました。")
			track.keys[prop].remove_at(remove)

	var result: Array = []
	for entry: Dictionary in entries:
		var ref: Array = entry.ref
		var id: String = ref[0] if destination.is_empty() else destination[0]
		var prop: String = ref[1] if destination.is_empty() else destination[1]
		var index := track_index(shot, id)
		if index < 0:
			return _problem("貼り付け先の帯「%s」がありません。" % id)
		var track := _editable_track(draft, copied, index)
		if not _compatible(entry, track, prop):
			return _problem("「%s」に値の意味や単位が異なるキーを貼り付けられません。" % track.get("title", id))
		var at: float = target + (float(entry.at) - anchor) * factor
		if not is_finite(at) or at < float(track.start) - TIME_EPSILON or at > float(track.end) + TIME_EPSILON:
			return _problem("「%s」の帯からはみ出すキーがあります。" % track.get("title", id))
		var offset := clampf(at, float(track.start), float(track.end)) - Cuts.key_origin(track)
		var lane_id := [id, prop]
		if not groups.has(lane_id):
			var key_map: Dictionary = track.get("keys", {})
			if not key_map.has(prop):
				key_map[prop] = []
			track.keys = key_map
			groups[lane_id] = key_map[prop]
		var lane: Array = groups[lane_id]
		if lane.any(func(key: Array) -> bool: return absf(float(key[0]) - offset) <= TIME_EPSILON):
			return _problem("「%s」の同じ項目に %.3f 秒のキーが重なります。" % [track.get("title", id), at])
		var new_key: Array = entry.key.duplicate(true)
		new_key[0] = offset
		lane.append(new_key)
		result.append([id, prop, offset])

	for lane: Array in groups.values():
		lane.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var failure := Cuts.validate(draft)
	return {"shot": draft, "selection": result, "problem": ""} if failure.is_empty() else _problem(failure)


# 帯の境界と曲線の時計を伸縮し、素材の等速再生と素材の読み始めを保つ。
static func stretch_bands(shot: Dictionary, ids: Array, factor: float) -> Dictionary:
	if ids.is_empty() or not is_finite(factor) or factor <= 0.0:
		return _problem("対象の帯と、0より大きい倍率を指定してください。")
	var origin := INF
	var indices: Array[int] = []
	for id: String in ids:
		var index := track_index(shot, id)
		if index < 0:
			return _problem("選んだ帯「%s」がありません。" % id)
		var track: Dictionary = shot.tracks[index]
		if track.has("split_group"):
			return _problem("「%s」は分割済みです。つながりを保つため、帯ではなくキーを伸縮してください。" % track.get("title", id))
		origin = minf(origin, float(track.start))
		indices.append(index)
	var draft := shot.duplicate()
	draft.tracks = shot.tracks.duplicate()
	for index: int in indices:
		var track: Dictionary = shot.tracks[index]
		var old_start := float(track.start)
		var start := origin + (old_start - origin) * factor
		var end := origin + (float(track.end) - origin) * factor
		if not is_finite(end) or end > float(shot.duration) + TIME_EPSILON or end <= start:
			return _problem("「%s」をこの倍率で伸縮すると、演出の長さを超えるか幅がなくなります。" % track.get("title", track.id))
		var changed := track.duplicate(true)
		changed.start = start
		changed.end = minf(end, float(shot.duration))
		if track.has("key_start"):
			changed.key_start = origin + (Cuts.key_origin(track) - origin) * factor
		if track.has("key_duration"):
			changed.key_duration = float(track.key_duration) * factor
		var horizon := maxf(float(changed.get("key_duration", 0.0)), float(changed.end) - Cuts.key_origin(changed))
		for lane: Array in changed.get("keys", {}).values():
			for key: Array in lane:
				var offset := float(key[0]) * factor
				key[0] = minf(offset, horizon) if offset <= horizon + TIME_EPSILON else offset
		if track.has("source_clock"):
			changed.source_in = (old_start - float(track.source_clock[0])) + float(track.source_clock[1])
			changed.erase("source_clock")
		draft.tracks[index] = changed
	var failure := Cuts.validate(draft)
	return {"shot": draft, "problem": ""} if failure.is_empty() else _problem(failure)


# 影響する帯を一度だけ写し、確定前に元のキーへ触れない。
static func _editable_track(draft: Dictionary, copied: Dictionary, index: int) -> Dictionary:
	if not copied.has(index):
		draft.tracks[index] = draft.tracks[index].duplicate(true)
		copied[index] = true
	return draft.tracks[index]


# 数字の型に加え、演出での意味と素材固有の項目を確認する。
static func _compatible(entry: Dictionary, track: Dictionary, prop: String) -> bool:
	if entry.ref[1] != prop or not Cuts.channels_for(track).has(prop):
		return false
	if entry.kind == track.kind:
		if entry.has("expression_name"):
			var control := Cuts.expression_parameter(track, prop)
			# 別の立ち絵帯で同じIDが作られても、素材と項目名が一致するときだけ使う。
			return entry.source == track.get("source", "") and control.get("name", "") == entry.expression_name
		return (prop not in PORTRAIT_ASSET_CHANNELS and not Cuts.is_expression_motion_channel(prop)
			or entry.source == track.get("source", ""))
	if prop == "opacity":
		return true
	return prop in ["x", "y"] and entry.kind in ["portrait", "caption"] and track.kind in ["portrait", "caption"]


# 途中まで作った候補は返さず、失敗の理由を返す。
static func _problem(message: String) -> Dictionary:
	return {"problem": message}
