# 時間制御の曲線（AviUtl2 の「時間制御編集」に合わせた作り）。
# 曲線は項目（X・Y・拡大率など）ごとに1本で、物の開始から終了までをまとめて受け持つ。
# 区間（中間点と中間点の間）ごとには持たない。
#
# 保存の形（帯の中）：
#   track.time_curves = {"x": {"points": [[時間, 値, 時間の速さ, 値の速さ], ...], "link": false}, ...}
#   - 時間・値は 0〜1。時間は物の長さに対する割合、値は「進み具合」。
#   - 最初の点は必ず [0, 0, …]、最後の点は必ず [1, 1, …]。制御点は両端を含め最大256点。
#   - 速さは、その点から出る取っ手の向きと長さ（取っ手の位置＝点＋速さ）。入る側は反対向きの同じ長さ。
#   - link が true のとき「中間点と制御点をリンク」：間の点は帯の中間点と1対1で、
#     点の時間は中間点の時刻から決まる（保存した時間は使わない）。点の値と速さは番号順に保存する。
extends RefCounted

# 曲線を変えていない項目の形。取っ手を 1/4 と 3/4 に置いた直線（等速）。
const DEFAULT_POINTS := [[0.0, 0.0, 0.25, 0.25], [1.0, 1.0, 0.25, 0.25]]
# 検査と非リンクの編集で共通の、始点・終点を含む点数の上限。
const MAX_POINTS := 256
# 隣の点と近すぎる点を作らないための最小の間隔（時間の割合）。
const MIN_GAP := 0.001
# 曲線の時刻から進み具合を求める二分法の回数。旧来の Keys.ease_t と同じ回数にして結果を揃える。
const STEPS := 20


# 物の長さ（キーの時刻の単位、秒）。分割した帯も元の物の長さを使う。
static func span(track: Dictionary, keys: Array = []) -> float:
	if track.has("end"):
		var origin := float(track.get("key_start", track.get("start", 0.0)))
		return maxf(0.0001, maxf(float(track.get("key_duration", 0.0)), float(track.end) - origin))
	var last := 0.0
	for key: Variant in keys:
		if key is Array and not key.is_empty():
			last = maxf(last, float(key[0]))
	return maxf(0.0001, last)


static func stored(track: Dictionary, channel: String) -> Dictionary:
	var curves: Variant = track.get("time_curves")
	if not curves is Dictionary:
		return {}
	var curve: Variant = curves.get(channel)
	return curve if curve is Dictionary else {}


static func linked(track: Dictionary, channel: String) -> bool:
	return stored(track, channel).get("link", false) == true


# 中間点の時刻を、物の長さに対する割合で返す。[割合, 中間点の番号] の並び。
static func midpoint_ratios(track: Dictionary) -> Array:
	var result := []
	var offsets: Variant = track.get("midpoints", [])
	if not offsets is Array:
		return result
	var length := span(track)
	for i in offsets.size():
		if not _num(offsets[i]):
			continue
		var ratio := float(offsets[i]) / length
		if ratio > MIN_GAP and ratio < 1.0 - MIN_GAP:
			result.append([ratio, i])
	return result


# 再生と編集で使う点の並び。リンク中は中間点の時刻を当てはめる。
static func resolve(track: Dictionary, channel: String) -> Array:
	var curve := stored(track, channel)
	var points := normalize(curve.get("points"))
	if curve.get("link", false) != true:
		return points
	return _linked_points(points, midpoint_ratios(track))


static func _linked_points(points: Array, ratios: Array) -> Array:
	var inner := points.slice(1, points.size() - 1)
	var result := [points[0]]
	var base := [points[0], points.back()] if inner.is_empty() else points
	for i in ratios.size():
		var ratio: float = ratios[i][0]
		if ratio <= float(result.back()[0]) + MIN_GAP:
			continue
		if i < inner.size():
			result.append([ratio, inner[i][1], inner[i][2], inner[i][3]])
		else:
			result.append(point_on(base, ratio))
	result.append(points.back())
	return result


# 曲線の上に、形をなるべく変えない制御点を作る（追加やリンクで使う）。
# 【未確認】AviUtl2 で追加した点の値と速さ。ここでは「その時刻の曲線の値」と「その場の傾き」にした。
static func point_on(points: Array, at: float) -> Array:
	var value := progress(points, at)
	var step := 0.002
	var slope := (progress(points, minf(1.0, at + step)) - progress(points, maxf(0.0, at - step))) / (minf(1.0, at + step) - maxf(0.0, at - step))
	var reach := 0.25 * _neighbour_gap(points, at)
	return [at, value, reach, clampf(reach * slope, -1.0, 1.0)]


static func _neighbour_gap(points: Array, at: float) -> float:
	var gap := 1.0
	for point: Array in points:
		var distance := absf(float(point[0]) - at)
		if distance > MIN_GAP:
			gap = minf(gap, distance)
	return gap


# 壊れた値や古い形を、使える点の並びに直す。読めなければ等速。
static func normalize(raw: Variant) -> Array:
	if not problem_points(raw).is_empty():
		return DEFAULT_POINTS.duplicate(true)
	var result := []
	for point: Array in raw:
		result.append([float(point[0]), float(point[1]), float(point[2]), float(point[3])])
	return result


static func problem_points(raw: Variant) -> String:
	if not raw is Array or raw.size() < 2 or raw.size() > MAX_POINTS:
		return "時間制御の点の数が正しくありません。"
	var previous := -1.0
	for i in raw.size():
		var point: Variant = raw[i]
		if not point is Array or point.size() != 4:
			return "時間制御の点は4つの数で書いてください。"
		for n: Variant in point:
			if not _num(n):
				return "時間制御の点に数でない値があります。"
		var at := float(point[0])
		var value := float(point[1])
		if at < 0.0 or at > 1.0 or value < 0.0 or value > 1.0:
			return "時間制御の点が範囲外です。"
		if float(point[2]) < 0.0 or float(point[2]) > 1.0 or absf(float(point[3])) > 1.0:
			return "時間制御の速さが範囲外です。"
		if i > 0 and at <= previous:
			return "時間制御の点は時間の順に並べてください。"
		previous = at
	if float(raw[0][0]) != 0.0 or float(raw[0][1]) != 0.0 or float(raw.back()[0]) != 1.0 or float(raw.back()[1]) != 1.0:
		return "時間制御の始点と終点が正しくありません。"
	return ""


# 帯の time_curves を確かめる。channels は帯の項目の一覧。
static func problem(curves: Variant, channels: Dictionary) -> String:
	if not curves is Dictionary:
		return "時間制御の形が正しくありません。"
	for channel: Variant in curves:
		var curve: Variant = curves[channel]
		if not channel is String or not channels.has(channel) or not curve is Dictionary:
			return "時間制御の項目が正しくありません。"
		for field: Variant in curve:
			if field not in ["points", "link"]:
				return "時間制御に知らない設定があります。"
		if curve.has("link") and not curve.link is bool:
			return "中間点と制御点のリンクは真偽値で書いてください。"
		var points_problem := problem_points(curve.get("points"))
		if not points_problem.is_empty():
			return points_problem
	return ""


# 時間の割合 at（0〜1）での進み具合（0〜1）。点の間は3次ベジェ曲線でつなぐ。
static func progress(points: Array, at: float) -> float:
	at = clampf(at, 0.0, 1.0)
	if points.size() < 2:
		return at
	var index := 0
	while index < points.size() - 2 and at > float(points[index + 1][0]):
		index += 1
	var a: Array = points[index]
	var b: Array = points[index + 1]
	var t0 := float(a[0])
	var t1 := float(b[0])
	if t1 - t0 <= 0.0:
		return float(b[1])
	if at <= t0:
		return float(a[1])
	if at >= t1:
		return float(b[1])
	# 時間が後戻りしないよう、取っ手の時間は区間の中に収める。値は 0〜1 に収める。
	var c1 := Vector2(clampf(t0 + float(a[2]), t0, t1), clampf(float(a[1]) + float(a[3]), 0.0, 1.0))
	var c2 := Vector2(clampf(t1 - float(b[2]), t0, t1), clampf(float(b[1]) - float(b[3]), 0.0, 1.0))
	var low := 0.0
	var high := 1.0
	for i in STEPS:
		var middle := (low + high) * 0.5
		if bezier_interpolate(t0, c1.x, c2.x, t1, middle) < at:
			low = middle
		else:
			high = middle
	return bezier_interpolate(float(a[1]), c1.y, c2.y, float(b[1]), (low + high) * 0.5)


# 旧来の取っ手2つ [x1, y1, x2, y2] を点の並びに直す（プリセットの読み込み用）。
static func from_handles(handles: Array) -> Array:
	return [[0.0, 0.0, float(handles[0]), float(handles[1])], [1.0, 1.0, 1.0 - float(handles[2]), 1.0 - float(handles[3])]]


# 保存する。リンク中は間の点の数を中間点に合わせ、時間を中間点の時刻にそろえる。
static func store(track: Dictionary, channel: String, points: Array, link: bool) -> void:
	var curves: Dictionary = track.get_or_add("time_curves", {})
	var clean := normalize(points)
	if link:
		clean = _linked_points(clean, midpoint_ratios(track))
	curves[channel] = {"points": clean, "link": link}


# リンクを切り替える。入れるときは今の曲線の上に中間点ごとの点を作る。
static func set_link(track: Dictionary, channel: String, link: bool) -> void:
	var current := resolve(track, channel)
	if link:
		var ratios := midpoint_ratios(track)
		var points := [current[0]]
		for entry: Array in ratios:
			points.append(point_on(current, entry[0]))
		points.append(current.back())
		store(track, channel, points, true)
	else:
		store(track, channel, current, false)


# 中間点を足す（offset はキーの時刻）。リンク中の項目は、その場所に曲線の形を保つ点を足す。足した番号を返す。
static func add_midpoint(track: Dictionary, offset: float) -> int:
	var before := midpoint_ratios(track)
	var shown := {}
	for channel: String in _linked_channels(track, ""):
		shown[channel] = _linked_points(normalize(track.time_curves[channel].get("points")), before)
	var offsets: Array = track.get("midpoints", [])
	var index := offsets.bsearch(offset)
	offsets.insert(index, offset)
	track.midpoints = offsets
	var at := offset / span(track)
	for channel: String in shown:
		var points: Array = shown[channel]
		var place := 1
		while place < points.size() - 1 and float(points[place][0]) < at:
			place += 1
		points.insert(place, point_on(points, at))
		store(track, channel, points, true)
	return index


# 中間点を消す。リンク中の項目は、その中間点に結んだ点も消す。
static func remove_midpoint(track: Dictionary, index: int) -> void:
	var offsets: Array = track.get("midpoints", [])
	if index < 0 or index >= offsets.size():
		return
	var ratios := midpoint_ratios(track)
	var shown := {}
	for channel: String in _linked_channels(track, ""):
		var points := resolve(track, channel)
		for i in ratios.size():
			if ratios[i][1] == index and i + 1 < points.size() - 1:
				points.remove_at(i + 1)
		shown[channel] = points
	offsets.remove_at(index)
	if offsets.is_empty():
		track.erase("midpoints")
	for channel: String in shown:
		store(track, channel, shown[channel], true)


static func _linked_channels(track: Dictionary, except: String) -> Array:
	var result := []
	var curves: Variant = track.get("time_curves", {})
	if curves is Dictionary:
		for channel: String in curves:
			if channel != except and linked(track, channel):
				result.append(channel)
	return result


static func _num(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


# 中間点の位置（T4「中間点の位置を表示」）。中間点ごとに Vector2(時間の割合, 値の割合) を返す。
# リンク中：中間点の時刻で曲線を読んだ値（制御点そのものの場所）。
# リンクなし：中間点を値の上に等間隔に置き（再生の計算と同じ考え方）、曲線がその値に届く時刻を探す。
#   曲線が届かない値のときは時間を負にする（値の目盛りだけ描く）。
# 【未確認】AviUtl2 が中間点の位置として何を描くか（ここでは「物がその中間点を通る所」にした）。
static func midpoint_positions(points: Array, ratios: Array, link: bool) -> Array:
	var result := []
	for i in ratios.size():
		if link:
			var at := float(ratios[i])
			result.append(Vector2(at, progress(points, at)))
		else:
			var value := float(i + 1) / float(ratios.size() + 1)
			result.append(Vector2(time_of(points, value), value))
	return result


# 曲線が初めて値 value を通る時間の割合。通らなければ -1。
static func time_of(points: Array, value: float, samples := 512) -> float:
	var before := progress(points, 0.0)
	if absf(before - value) < 0.000001:
		return 0.0
	for i in range(1, samples + 1):
		var at := float(i) / samples
		var now := progress(points, at)
		if (before - value) * (now - value) <= 0.0:
			var part := 0.0 if absf(now - before) < 0.000001 else (value - before) / (now - before)
			return (float(i - 1) + part) / samples
		before = now
	return -1.0
