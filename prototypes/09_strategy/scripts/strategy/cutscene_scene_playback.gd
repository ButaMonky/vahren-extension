# 戦略演出の再生用のシーン木。子の停止点は必要な周回だけ親の時刻へ写す。
# 参照の原文と、再生中の配置・周回は別々のIDで扱う。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Clock := preload("cutscene_clock.gd")
const SCENE_KEY := "scene:"

var root: Dictionary
var has_messages: bool
var has_nested_stops: bool


# 各台本の停止と配置は一度だけ読み、ループの回数だけコピーしない。
func _init(shot: Dictionary, origin: Dictionary = {}, text_speed := 1.0) -> void:
	root = _build(shot, [origin.get("event", ""), origin.get("node", "")], text_speed, true)
	has_messages = root.has_messages
	has_nested_stops = root.branches.values().any(func(branch: Dictionary) -> bool: return branch.node.has_stops)


# ルートだけの台本も再生側に同じ台詞の識別情報を渡す。
func root_stops() -> Array:
	var result: Array = []
	for local: Dictionary in root.stops:
		var marker := _place(local, [], root.source)
		if result.is_empty() or float(marker.time) - float(result.back().time) >= Clock.SAME_STOP:
			result.append(marker)
		else:
			result[-1] = _merge(result.back(), marker)
	return result


# 指定の親時刻から次の停止を探す。解除直後は同時に解除済みの印も渡す。
func next_stop(at: float, released: Dictionary = {}) -> Dictionary:
	var floor_time := float(released.get("floor", at))
	var seen: Dictionary = released.get("seen", {})
	var candidates := _candidates(root, floor_time, INF, [], seen)
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	var first: Dictionary = candidates[0]
	var merged := first
	var used := seen.duplicate()
	for marker: Dictionary in candidates:
		if absf(float(marker.time) - float(merged.time)) >= Clock.SAME_STOP:
			break
		if not is_same(marker, first):
			merged = _merge(merged, marker)
		used[marker.release_key] = marker.time
	merged.search = {"from": floor_time, "seen": seen}
	merged.floor = merged.time
	for key: String in used.keys():
		if float(used[key]) < float(merged.floor):
			used.erase(key)
	merged.seen = used
	return merged


# 保存された出現を階層と周回から直接引き、途中の周回には立ち寄らない。
func find_stop(key: String, previous_time: float, saved_search: Dictionary = {}) -> Dictionary:
	var from: Variant = saved_search.get("from")
	var seen: Variant = saved_search.get("seen")
	if (from is int or from is float) and float(from) >= 0.0 and float(from) <= previous_time and seen is Dictionary:
		# 保存時の範囲と解除済みの印から、近接した停止の分かれ方まで再現する。
		var original := next_stop(float(from), {"seen": seen})
		if key in original.get("keys", []) and same_time(float(original.time), previous_time):
			return original
	if not key.begins_with(SCENE_KEY):
		var best := INF
		for local: Dictionary in root.stops:
			if _key(local, [], root.source) == key and absf(float(local.time) - previous_time) < absf(best - previous_time):
				best = float(local.time)
		return _group_at(key, best) if is_finite(best) else {}
	var address: Variant = JSON.parse_string(key.trim_prefix(SCENE_KEY))
	if not address is Array or address.size() != 5 or not address[0] is Array or not address[1] is Array:
		return {}
	var node := root
	var windows: Array[Dictionary] = []
	for segment: Variant in address[0]:
		if not segment is Array or segment.size() != 2 or not segment[0] is String or not segment[1] is String:
			return {}
		var branch: Dictionary = node.branches.get(segment[0], {})
		if branch.is_empty():
			return {}
		var window: Dictionary = branch.window
		if (window.period > 0.0 and not String(segment[1]).is_valid_int()) or (window.period == 0.0 and segment[1] != ""):
			return {}
		windows.append({"window": window, "cycle": String(segment[1]).to_int()})
		node = branch.node
	if node.source != address[1]:
		return {}
	var best := INF
	for local: Dictionary in node.stops:
		if _key(local, address[0], node.source) == key:
			var time := _parent_time(float(local.time), windows)
			if absf(time - previous_time) < absf(best - previous_time):
				best = time
	return _group_at(key, best) if is_finite(best) else {}


# 保存データと再計算の丸めが違っても、同じ時計位置なら経過を引き継ぐ。
static func same_time(a: float, b: float) -> bool:
	return absf(a - b) <= maxf(absf(a) * 1e-14, 1e-14)


# 読み始めと帯の終わりで切り取られた停止は、保存した道筋からも見つけられない。
func _parent_time(local: float, windows: Array[Dictionary]) -> float:
	for i in range(windows.size() - 1, -1, -1):
		var entry: Dictionary = windows[i]
		var window: Dictionary = entry.window
		var base := float(window.origin) + int(entry.cycle) * float(window.period)
		local = _project_time(local, window, base, float(window.start), float(window.end))
		if not is_finite(local):
			return INF
	return local


# 位置が動いた版では同じ出現から探し、同時停止の作者の目印があればそちらを採る。
func _group_at(key: String, exact: float) -> Dictionary:
	var earlier := next_stop(maxf(0.0, exact - Clock.SAME_STOP))
	if earlier.has("name") and key in earlier.keys:
		return earlier
	var group := next_stop(maxf(0.0, exact - maxf(absf(exact) * 1e-15, 1e-15)))
	return group if key in group.get("keys", []) else {}


# 配置された台本に原文の所属を付け、描画と停止検索に渡す。
func _build(shot: Dictionary, source: Array, text_speed: float, top: bool) -> Dictionary:
	var stops := Clock.raw_stops(shot, text_speed, top)
	var branches := {}
	var messages := false
	var any_stops := not stops.is_empty()
	for track: Dictionary in shot.get("tracks", []):
		if track.kind == Cuts.COMPOSITION and track.has("shot"):
			var child_source: Array = track.get("playback_reference", source + [track.id])
			var child := _build(track.shot, child_source, text_speed, false)
			branches[track.id] = {"node": child, "window": Cuts.composition_window(track),
				"sync": child.has_messages or child.has_stops}
			messages = messages or child.has_messages
			any_stops = any_stops or child.has_stops
		else:
			messages = messages or Cuts.Message.is_dialogue(track)
	return {"source": source, "stops": stops, "branches": branches, "has_messages": messages, "has_stops": any_stops}


# 帯ごとに、最初の未解除の周回と隣の周回から候補を集める。
func _candidates(node: Dictionary, from: float, until: float, path: Array, seen: Dictionary) -> Array:
	var found: Array = []
	var first := INF
	for local: Dictionary in node.stops:
		var t := float(local.time)
		if t >= until or t - first >= 2.0 * Clock.SAME_STOP:
			break
		if t >= from:
			var marker := _place(local, path, node.source)
			if not seen.has(marker.release_key):
				found.append(marker)
				first = minf(first, t)
	for id: String in node.branches:
		var branch: Dictionary = node.branches[id]
		if not branch.node.has_stops:
			continue
		var window: Dictionary = branch.window
		var low := maxf(from, float(window.start))
		var high := minf(until, float(window.end))
		if low < high:
			_collect_branch(found, branch, low, high, path, id, seen)
	return found


# 短周期でも初期評価の候補数を周回数で増やさない。
# 候補がない完全周回は飛ばし、解除済みの印が原因のときだけ次を探す。
func _collect_branch(found: Array, branch: Dictionary, low: float, high: float, path: Array,
		id: String, seen: Dictionary) -> void:
	var window: Dictionary = branch.window
	var period := float(window.period)
	var cycle := Cuts.composition_cycle(window, low)
	var first := INF
	# 先頭の途中の周回、解除済みの印がある周回、次の候補と隣の周回。
	var attempts := seen.size() + 3 if period > 0.0 else 1
	for attempt in attempts:
		var base := float(window.origin) + cycle * period
		if base >= high or base - first >= 2.0 * Clock.SAME_STOP:
			break
		var segment := path + [[id, str(cycle) if period > 0.0 else ""]]
		var local := _cycle_candidates(branch.node, window, base, low, high, segment, seen)
		found.append_array(local)
		if first < INF:
			break
		if not local.is_empty():
			for candidate: Dictionary in local:
				first = minf(first, float(candidate.time))
		elif attempt > 0 and (seen.is_empty() or _cycle_candidates(branch.node, window, base, low, high, segment, {}).is_empty()):
			break
		if base + period <= base:
			break
		cycle += 1


# 子の位置を親に戻してから帯の終端を検査し、丸め差で表示範囲外の停止を足さない。
func _cycle_candidates(node: Dictionary, window: Dictionary, base: float, low: float, high: float,
		path: Array, seen: Dictionary) -> Array:
	var begin := float(window.begin)
	var finish := float(window.finish)
	var source_in := float(window.source_in)
	var roundoff := maxf(absf(low), absf(high)) * 2e-16
	var child_from := maxf(begin, (low - base) + source_in)
	var child_until := minf(finish, (high - base) + source_in + roundoff)
	var result: Array = []
	if child_from >= child_until:
		return result
	for marker: Dictionary in _candidates(node, child_from, child_until, path, seen):
		var time := _project_time(float(marker.time), window, base, low, high)
		if is_finite(time):
			marker.time = time
			if marker.has("messages"):
				marker.messages[0].time = time
				marker.messages[0].scene_times.push_front(time)
			result.append(marker)
	return result


# 開始位置は描画と同じ引き算で照合する。一致する位置は逆変換でわずかに戻っても残す。
func _project_time(local: float, window: Dictionary, base: float, low: float, high: float) -> float:
	var source_in := float(window.source_in)
	var finish := float(window.finish)
	var child_from := maxf(float(window.begin), (low - base) + source_in)
	if local < child_from or local >= finish:
		return INF
	var time := maxf(low, base + (local - source_in))
	return time if time < minf(high, base + (finish - source_in)) else INF


# 一つの目印にまとめる場合も、各原文に対応する台詞の情報を残す。
func _merge(first: Dictionary, second: Dictionary) -> Dictionary:
	var merged := Clock.merge_stop(first, second)
	merged.keys = first.keys + second.keys
	return merged


# 描画が使う配置の道筋と同じ書式で、親の待ち時刻と保存用の印を作る。
func _place(local: Dictionary, path: Array, source: Array) -> Dictionary:
	var marker := local.duplicate()
	# #1196：自動で進むのは親の場面の目印だけ（子の待ちは #1141）。
	if not path.is_empty():
		marker.erase("auto")
		marker.erase("auto_wait")
	var key := _key(local, path, source)
	marker.keys = [key]
	# 同じ名前の目印は保存時に時刻で照合し、再生中の解除は個々の目印に対応させる。
	marker.release_key = key if local.has("text") or local.has("choice") else JSON.stringify([key, local.time], "", true, true)
	if local.has("text"):
		marker.messages = [{"path": path, "source": source, "track": local.text,
			"index": local.index, "time": marker.time, "scene_times": [marker.time]}]
	return marker


# 区切り文字を含むIDも、配置・原文・停止の種類を取り違えない。
func _key(local: Dictionary, path: Array, source: Array) -> String:
	if path.is_empty():
		if local.has("text"):
			return "text:%s/%d" % [local.text, local.index]
		if local.has("choice"):
			return "choice:" + String(local.choice)
		return "stop:" + String(local.get("name", ""))
	var kind := "text" if local.has("text") else "stop"
	var id: String = local.get("text", local.get("name", ""))
	return SCENE_KEY + JSON.stringify([path, source, kind, id, int(local.get("index", 0))])
