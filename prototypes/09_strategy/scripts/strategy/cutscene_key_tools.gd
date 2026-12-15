# 選択したキーを舞台の秒で編集し、各帯の曲線の時刻に戻す。
extends RefCounted

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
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


# 選んだ帯の時計をまとめて進め、移動後の段と重なりを検査する。
static func translate_bands(shot: Dictionary, ids: Array, shift: float, target_layers := {}, fps := 0.0,
		timeline_drag := false) -> Dictionary:
	if ids.is_empty() or not is_finite(shift):
		return _problem("移す帯と時刻の差を指定してください。")
	var failure := Cuts.validate(shot)
	if not failure.is_empty():
		return _problem(failure)
	var indices := {}
	for id: Variant in ids:
		if not id is String or id.is_empty() or indices.has(id):
			return _problem("移す帯のIDが空、不正、または重複しています。")
		var index := track_index(shot, id)
		if index < 0:
			return _problem("選んだ帯「%s」がありません。" % id)
		var track: Dictionary = shot.tracks[index]
		if track.get("locked", false):
			return _problem("帯「%s」は鍵がかかっています。" % id)
		indices[id] = index
	for id: Variant in target_layers:
		if not indices.has(id) or not Layers.valid_value(target_layers[id]):
			return _problem("移す帯と移動先の段を確認してください。")
		if Layers.reserved(shot, target_layers[id]):
			return _problem("鍵のかかった段には移せません。")

	var draft := shot.duplicate(true)
	var duration := float(draft.duration)
	var fixed_split_parts := {}
	for other: Dictionary in shot.tracks:
		if other.has("split_group") and not indices.has(other.id):
			var group: String = other.split_group
			if not fixed_split_parts.has(group):
				fixed_split_parts[group] = []
			fixed_split_parts[group].append(other)
	for index: int in indices.values():
		var track: Dictionary = draft.tracks[index]
		var first := float(track.start)
		var last := float(track.end)
		# 境界から求めた差を使う場合は、足し戻しの丸めを避けて同じ境界に置く。
		var start := 0.0 if shift == -first else first + shift
		var end := duration if shift == duration - last else last + shift
		if fps > 0.0:
			start = frame_boundary(start, fps)
			end = minf(duration, frame_boundary(end, fps))
		for sibling: Dictionary in fixed_split_parts.get(track.get("split_group", ""), []):
			var previous_end := float(sibling.end)
			var next_start := float(sibling.start)
			# 別の片を追い越すと接する側が逆になる。移動前の前後関係には依存しない。
			if shift == previous_end - first:
				start = previous_end
			if shift == next_start - last:
				end = next_start
		if not is_finite(start) or not is_finite(end) or start < 0.0 or end <= start or end > duration:
			return _problem("帯「%s」を指定した時刻へ移すと演出の範囲を超えるか幅がなくなります。" % track.id)
		track.start = start
		track.end = end
		shift_source_origins(track, shift)
		if fps > 0.0 and track.has("key_start"):
			track.key_start = frame_boundary(track.key_start, fps)
		if fps > 0.0 and track.has("source_clock"):
			track.source_clock[0] = frame_boundary(track.source_clock[0], fps)

	if not target_layers.is_empty():
		Layers.normalize(draft)
		for track: Dictionary in draft.tracks:
			if target_layers.has(track.id):
				track.layer = int(target_layers[track.id])
		Layers.sort(draft)
	# コマ境界を確定してから分離する。足し戻し誤差だけで接点が重なって見える場合がある。
	if timeline_drag:
		draft = preload("cutscene_split_drag.gd").prepare(draft, ids, 0.0)
	failure = Cuts.validate(draft)
	return {"shot": draft, "problem": ""} if failure.is_empty() else _problem(failure)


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
		for point in changed.get("midpoints", []).size():
			changed.midpoints[point] *= factor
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
	return prop in ["x", "y"] and entry.kind in ["portrait", "text"] and track.kind in ["portrait", "text"]


# 途中まで作った候補は返さず、失敗の理由を返す。
static func _problem(message: String) -> Dictionary:
	return {"problem": message}


# 指定した区間が固定帯に重なる移動量だけを追加する。
static func _block_overlaps(blocked: Array[PackedFloat64Array], fixed: Array, first: float, last: float, minimum: float) -> void:
	for other: Dictionary in fixed:
		var until := float(other.end) - first
		if until > minimum:
			blocked.append(PackedFloat64Array([float(other.start) - last, until]))


# 全段の禁止区間をまとめて走査する。端同士が接する一点も置き場所になる。
static func _open_shift(blocked: Array[PackedFloat64Array], wanted: float, minimum: float) -> float:
	blocked.sort_custom(func(a, b): return a[0] < b[0])
	var left := -INF
	var right := minimum
	for interval in blocked:
		if interval[0] >= right - TIME_EPSILON:
			if right > wanted:
				break
			if interval[0] >= wanted - TIME_EPSILON:
				return wanted
			left = maxf(right, interval[0])
		right = maxf(right, interval[1])
	if right <= wanted:
		return wanted
	# 前後が等距離なら後ろ。開始前には移動しない。
	return left if left >= minimum and wanted - left < right - wanted - TIME_EPSILON else right


# 同じ段に入る固定帯ごとに、重なりを生む時間差の範囲を求める。
# 先頭から一度走査し、選択の一部だけをずらさず全員が収まる位置を探す。
static func group_drag_plan(shot: Dictionary, ids: Array, delta: float, layer_delta: int, keep_gaps := false, dragging := false) -> Dictionary:
	if ids.is_empty() or not is_finite(delta):
		return _problem("移す帯と時刻を確認してください。")
	var wanted := {}
	for id: String in ids:
		wanted[id] = true
	var moving := {}
	var fixed := {}
	var selected_groups := {}
	var bases := preload("cutscene_split_drag.gd").clip_bases(shot.tracks) if dragging else {}
	var low := Layers.LAYER_HARD_MAX
	var high := Layers.LAYER_MIN
	var first := INF
	var last := 0.0
	var explicit_layers := Layers.layered(shot)
	for i in shot.tracks.size():
		var track: Dictionary = shot.tracks[i]
		var layer: int = Layers.layer_of(track) if explicit_layers else i + 1
		if not wanted.has(track.id):
			if not fixed.has(layer):
				fixed[layer] = []
			fixed[layer].append(track)
			continue
		if track.get("locked", false):
			return _problem("鍵のかかった帯は移動できません。")
		moving[track.id] = layer
		if bases.has(track.get("split_group", track.id)):
			var group: String = track.get("split_group", track.id)
			if not selected_groups.has(group):
				selected_groups[group] = []
			selected_groups[group].append(track)
		low = mini(low, layer)
		high = maxi(high, layer)
		first = minf(first, track.start)
		last = maxf(last, track.end)
	if moving.size() != ids.size():
		return _problem("選択した帯を確認してください。")
	var step := clampi(layer_delta, Layers.LAYER_MIN - low, Layers.LAYER_HARD_MAX - high)
	var shift := maxf(delta, -first)
	# 帯のドラッグや段移動では手前も探す。素材追加と複写は指定位置から後ろへ送る。
	var minimum := -first if dragging or step != 0 else shift
	var blocked: Array[PackedFloat64Array] = []
	# Ctrl移動では各段の先頭から末尾までを一続きとする。吸着して移動量がゼロなら位置を保つ。
	var spans := {}
	var merge_rows := keep_gaps and (step != 0 or absf(shift) > TIME_EPSILON)
	for track: Dictionary in shot.tracks:
		if not moving.has(track.id):
			# 土台を共有する分割片は別段でも重なりを避ける。
			var group: String = track.get("split_group", track.id)
			if selected_groups.has(group):
				for member: Dictionary in selected_groups[group]:
					_block_overlaps(blocked, [track], member.start, member.end, minimum)
			continue
		var target := int(moving[track.id]) + step
		moving[track.id] = target
		if not fixed.has(target):
			continue
		if merge_rows:
			var span: PackedFloat64Array = spans.get(target, PackedFloat64Array([INF, -INF]))
			span[0] = minf(span[0], track.start)
			span[1] = maxf(span[1], track.end)
			spans[target] = span
		else:
			_block_overlaps(blocked, fixed[target], track.start, track.end, minimum)
	for target: int in spans:
		_block_overlaps(blocked, fixed[target], spans[target][0], spans[target][1], minimum)
	shift = _open_shift(blocked, shift, minimum)
	return {"shift": shift, "layers": moving, "duration": maxf(shot.duration, last + shift), "problem": ""}


# 移動と複写で、トリミング前の素材とキーの基準時刻を同じ量だけずらす。
static func shift_source_origins(track: Dictionary, shift: float) -> void:
	if track.has("key_start"):
		track.key_start = float(track.key_start) + shift
	if track.has("source_clock"):
		var clock: Array = track.source_clock
		var origin := float(clock[0]) + shift
		if track.kind == Cuts.COMPOSITION and track.get("loop", false):
			# 参照演出の繰り返し範囲の始点にも使うので、素材時刻は変えない。
			track.source_clock = [origin, clock[1]]
		else:
			track.source_clock = [maxf(0.0, origin), float(clock[1]) - minf(0.0, origin)]


# 整数フレーム付近の加算誤差だけを除く。マウスで置いた端数は残す。
static func frame_boundary(at: float, fps: float) -> float:
	var exact := roundf(at * fps) / fps
	return exact if absf(exact - at) < 1e-12 else at
