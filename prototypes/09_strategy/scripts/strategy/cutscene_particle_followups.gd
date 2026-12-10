# 同じ場面の帯を参照する粒子連鎖。再生前に、循環と指定時刻を調べる粒の上限を検査する。
extends RefCounted

const Bursts := preload("cutscene_particle_bursts.gd")
const MAX_DEPTH := 3
const MAX_PER_EVENT := 8
const MAX_CANDIDATES := 1536
const TRIGGERS := {"birth":"生まれた時", "death":"消えた時"}


# 配布後のJSONからも、同じ結果になる並びと上限を組み立てる。
static func plan(tracks: Array, longest_lifetime: Callable) -> Dictionary:
	var result := {"problem":"", "depth":0, "candidates":0, "roots":{}, "windows":{}, "ordered":[], "tracks":{}}
	var links := {}
	for track: Dictionary in tracks:
		if track.kind == "particle":
			result.tracks[track.id] = track
		if not track.has("followup"):
			continue
		var link: Variant = track.followup
		if (track.kind != "particle" or not link is Dictionary
				or not link.get("parent") is String or link.parent.is_empty()
				or not TRIGGERS.has(link.get("on")) or not Bursts._integer(link.get("count"), 1, MAX_PER_EVENT)):
			result.problem = "帯「%s」の連鎖は元の粒子帯、時点、一度に出す数（1〜%d）を指定してください。" % [track.id, MAX_PER_EVENT]
			return result
		links[track.id] = link
	if links.is_empty():
		return result
	var metadata := {}
	for id: String in links:
		var path := {}
		var current := id
		var strands := 1
		var window: float = longest_lifetime.call(result.tracks[current].emitter)
		while links.has(current):
			if path.has(current):
				result.problem = "帯「%s」の粒子連鎖に循環があります。" % id
				return result
			path[current] = true
			result.windows[current] = maxf(float(result.windows.get(current, 0.0)), window)
			var link: Dictionary = links[current]
			strands = mini(strands * int(link.count), MAX_CANDIDATES + 1)
			current = link.parent
			if not result.tracks.has(current):
				result.problem = "帯「%s」の元の粒子帯「%s」がありません。" % [id, current]
				return result
			# 出生で引き継ぐ場合は同じ時刻で求まる。消滅だけ元粒の最長寿命ぶん遡る。
			if link.on == "death":
				window += float(longest_lifetime.call(result.tracks[current].emitter))
		var depth := path.size()
		if depth > MAX_DEPTH:
			result.problem = "粒子連鎖は%d段までです。「%s」は%d段です。" % [MAX_DEPTH, id, depth]
			result.depth = depth
			return result
		result.depth = maxi(result.depth, depth)
		result.roots[current] = maxf(float(result.roots.get(current, 0.0)), window)
		metadata[id] = {"depth":depth, "root":current, "strands":strands}
	var totals := {}
	for id: String in result.roots:
		var track: Dictionary = result.tracks[id]
		var lifetime: float = longest_lifetime.call(track.emitter)
		var span := _active_span(track, lifetime)
		# 寿命ちょうどの古い粒は、次の粒が生まれる時点で残っていない。
		var live_window := float(maxi(0, ceili(span * Bursts.FPS - 1e-7) - 1)) / Bursts.FPS
		if _max_burst_births(track.emitter, live_window) > Bursts.LIMIT:
			result.problem = "元の帯「%s」の一斉発生は元粒の生存上限%d粒を超えます。個数・寿命・周期を見直してください。" % [id, Bursts.LIMIT]
			return result
		totals[id] = _max_births(track, result.roots[id])
		result.candidates += totals[id]
	for id: String in metadata:
		var entry: Dictionary = metadata[id]
		result.candidates += int(totals[entry.root]) * int(entry.strands)
	if int(result.candidates) > MAX_CANDIDATES:
		result.problem = "粒子連鎖の計算上限は%d粒です。最大%d粒になるため、元粒の数・子粒の数・寿命を見直してください。" % [MAX_CANDIDATES, result.candidates]
		return result
	# 同じ深さの帯は、元と同じ並びを維持する。
	for depth in range(1, int(result.depth) + 1):
		for id: String in metadata:
			if metadata[id].depth == depth:
				result.ordered.append({"id":id, "root":metadata[id].root, "link":links[id]})
	return result


# クリック待ちが続く間、台本の短い帯でも寿命ぶんの粒が生まれる。
static func _active_span(track: Dictionary, window: float) -> float:
	return window if track.get("run_during_wait", false) else minf(window, float(track.end) - float(track.start))


static func _max_births(track: Dictionary, window: float) -> int:
	var span := _active_span(track, window)
	var emitter: Dictionary = track.emitter
	var regular := floori(span * float(emitter.rate) + 1e-7) + 1 if emitter.get("continuous", true) else 0
	return regular + _max_burst_births(emitter, span)


# 反復のある一斉発生も、短い区間に入る最大の粒数を求める。
static func _max_burst_births(emitter: Dictionary, window: float) -> int:
	var rows: Array = emitter.get("bursts", [])
	var period := int(emitter.get("burst_period", 0))
	var total := 0
	for row: Array in rows:
		total += int(row[1])
	if period == 0 or total == 0:
		return total
	var span := floori(window * Bursts.FPS + 1e-7)
	@warning_ignore("integer_division")
	var whole := span / period
	var rest := span % period
	var partial := 0
	var sum := 0
	var end := 0
	var count := rows.size()
	for first in count:
		while end < first + count:
			var next: Array = rows[end % count]
			var elapsed := int(next[0]) + (period if end >= count else 0) - int(rows[first][0])
			if elapsed > rest:
				break
			sum += int(next[1])
			end += 1
		partial = maxi(partial, sum)
		sum -= int(rows[first][1])
	return total * whole + partial


# 最古から最新へ、閉じた区間に入る元粒の出生を番号付きで返す。
static func root_births(track: Dictionary, origin: float, first: float, last: float) -> Array:
	var emitter: Dictionary = track.emitter
	var result := []
	var start := maxf(first, float(track.start)) - origin
	var end := minf(last, float(track.end)) - origin
	if end < start or end < 0.0:
		return result
	var rate := float(emitter.rate)
	if emitter.get("continuous", true):
		for n in range(maxi(0, ceili(start * rate - 1e-7)), floori(end * rate + 1e-7) + 1):
			var birth := origin + float(n) / rate
			if birth < float(track.end):
				result.append([birth, n])
	var rows: Array = emitter.get("bursts", [])
	var period := int(emitter.get("burst_period", 0))
	if not rows.is_empty():
		var from := maxi(0, ceili(start * Bursts.FPS - 1e-7))
		var to := floori(end * Bursts.FPS + 1e-7)
		@warning_ignore("integer_division")
		var first_cycle := from / period if period > 0 else 0
		@warning_ignore("integer_division")
		var last_cycle := to / period if period > 0 else 0
		for cycle in range(first_cycle, last_cycle + 1):
			for row: Array in rows:
				var index := cycle * period + int(row[0])
				if index < from or index > to:
					continue
				var birth := origin + float(index) / Bursts.FPS
				if birth < float(track.end):
					for n in int(row[1]):
						result.append([birth, -(index * Bursts.LIMIT + n + 2)])
	result.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] > b[1]))
	return result


# 元粒の出生番号と子の並びから、同じ種に対して毎回同じ番号を作る。
static func child_ordinal(parent: int, index: int) -> int:
	var mapped := parent * 2 if parent >= 0 else -2 * parent - 1
	return mapped * MAX_PER_EVENT + index
