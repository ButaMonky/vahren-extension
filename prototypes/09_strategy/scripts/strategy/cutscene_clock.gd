# 演出の再生位置と、待っている間も進む経過時間を計算する。
extends RefCounted

const Message := preload("cutscene_message.gd")
const Choice := preload("cutscene_choice.gd")

const KIND_LABEL := "label"
const KIND_MEMO := "memo"
const KIND_STOP := "stop"
const DEFAULT_WAIT := 1.0
const DEFAULT_AUTO_WAIT := 3.0
const SAME_STOP := 1.0 / 120.0


class State:
	var t := 0.0
	var e := 0.0
	var next_stop := 0
	var waiting := false
	var waits := PackedFloat64Array()
	var finished := false
	var duration := INF
	# 目印へ飛んだとき経過時間 e を戻さないための差（e = 待ちを足した時刻 + shift）。
	var shift := 0.0
	# 選択画面の結果：結果の名前 → 選んだ項目の値。
	var choices := {}

	func to_dict() -> Dictionary:
		return {"t": t, "e": e, "next_stop": next_stop, "waiting": waiting,
			"waits": Array(waits), "finished": finished, "shift": shift, "choices": choices.duplicate()}

	static func from_dict(data: Dictionary, limit := INF) -> State:
		var state := State.new()
		state.duration = limit
		state.t = float(data.get("t", 0.0))
		state.e = float(data.get("e", 0.0))
		state.next_stop = int(data.get("next_stop", 0))
		state.waiting = bool(data.get("waiting", false))
		state.waits = PackedFloat64Array(data.get("waits", []))
		state.finished = bool(data.get("finished", false))
		state.shift = float(data.get("shift", 0.0))
		var saved_choices: Variant = data.get("choices", {})
		state.choices = saved_choices.duplicate() if saved_choices is Dictionary else {}
		return state


# 粒が生まれた時刻を変換する。待ちの累計をフレームごとに一度だけ作る。
class BirthTimeline:
	var _origin: float
	var _stops := PackedFloat64Array()
	var _waits := PackedFloat64Array()
	var _arrivals := PackedFloat64Array()
	var _departures := PackedFloat64Array()
	var _wait_sums := PackedFloat64Array([0.0])

	# 入れ子の台本時刻に対し、親の停止点を含む経過時間を扱う。
	func _init(clock: Dictionary) -> void:
		_origin = float(clock.get("origin", 0.0))
		var stops: PackedFloat64Array = clock.get("stops", PackedFloat64Array())
		var waits: PackedFloat64Array = clock.get("waits", PackedFloat64Array())
		var total := 0.0
		for i in mini(stops.size(), waits.size()):
			var wait := waits[i]
			if wait == 0.0:
				continue
			var stop := stops[i]
			_stops.append(stop)
			_waits.append(wait)
			_arrivals.append(stop + total)
			total += wait
			_departures.append(stop + total)
			_wait_sums.append(total)

	# 停止点のちょうど上では、クリックを待ち始めた瞬間に変換する。
	func elapsed_on_arrival(local_time: float) -> float:
		var parent_time := local_time + _origin
		return parent_time + _wait_sums[_stops.bsearch(parent_time)]

	# 停止点のちょうど上では、記録されている待ち時間も足す。
	func elapsed_after_wait(local_time: float) -> float:
		var parent_time := local_time + _origin
		return parent_time + _wait_sums[_stops.bsearch(parent_time, false)]

	# 待ちの中の時刻を停止点へ戻す。解除の瞬間も同じ停止点にいる。
	func local_at_elapsed(elapsed: float) -> float:
		var prior := _arrivals.bsearch(elapsed, false)
		if prior > 0 and elapsed <= _departures[prior - 1]:
			return _stops[prior - 1] - _origin
		return elapsed - _wait_sums[prior] - _origin


	# 同じ台本時刻で再描画を省けるかを、そこで既に終えた待ちと原点で判定する。
	func completed_wait_signature(local_time: float) -> Array:
		var prior := _stops.bsearch(local_time + _origin)
		if prior == 0:
			return [_origin]
		return [_origin, _stops.slice(0, prior), _waits.slice(0, prior)]


static func stop_markers(shot: Dictionary) -> Array:
	var markers: Array = shot.get("markers", []).filter(
		func(marker: Dictionary) -> bool: return marker.get("kind") == KIND_STOP)
	markers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	return markers


# 作者の目印と台詞の待ち（text の <p>）を同じ再生位置にまとめる。台詞から作った印は保存しない。
# 差が 1/120 秒未満なら1回だけ止め、名前と下見の待ちは作者の目印を優先する。
static func effective_stops(shot: Dictionary, text_speed := 1.0) -> Array:
	var unique: Array = []
	for marker: Dictionary in raw_stops(shot, text_speed):
		if unique.is_empty() or absf(float(unique.back().time) - float(marker.time)) >= SAME_STOP:
			unique.append(marker)
		else:
			unique[-1] = merge_stop(unique.back(), marker)
	return unique


# 配置した子の範囲で絞る前に、まとめていない作者の印と台詞の待ちを得る。
static func raw_stops(shot: Dictionary, text_speed: float, include_choices := true) -> Array:
	var markers := stop_markers(shot)
	for track: Dictionary in shot.get("tracks", []):
		if track.kind == "text":
			for stop: Dictionary in Message.text_stops(track, text_speed):
				markers.append({"time": stop.time, "kind": KIND_STOP, "text": track.id, "index": stop.index})
		elif include_choices and track.kind == Choice.KIND:
			markers.append({"time": choice_stop_time(track), "kind": KIND_STOP, "choice": track.id})
	markers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	return markers


# 選択画面の止まる時刻＝終わりの少し手前（台詞の待ちと同じ決まり）。
static func choice_stop_time(track: Dictionary) -> float:
	var start := float(track.get("start", 0.0))
	var end := float(track.get("end", 0.0))
	return end - minf(0.000001, (end - start) * 0.5)


static func _is_generated(marker: Dictionary) -> bool:
	return marker.has("text") or marker.has("choice")


# 作者の目印があればそれを土台にし、台詞側の持ち主（text・index など）だけ足す。
static func merge_stop(first: Dictionary, second: Dictionary) -> Dictionary:
	var base := second if _is_generated(first) and not _is_generated(second) else first
	var other := first if base == second else second
	var merged := base.duplicate()
	for key: String in ["text", "index", "choice"]:
		if other.has(key) and not merged.has(key):
			merged[key] = other[key]
	if other.get("auto", false) and not merged.get("auto", false):
		merged.auto = true
		merged.auto_wait = other.get("auto_wait", DEFAULT_AUTO_WAIT)
	if first.has("messages") or second.has("messages"):
		merged.messages = first.get("messages", []) + second.get("messages", [])
	return merged


static func stop_times(shot: Dictionary) -> PackedFloat64Array:
	var times := PackedFloat64Array()
	for marker: Dictionary in effective_stops(shot):
		times.append(float(marker.time))
	return times


static func label_time(shot: Dictionary, name: String) -> float:
	for marker: Dictionary in shot.get("markers", []):
		if marker.name == name and marker.get("kind", KIND_LABEL) == KIND_LABEL:
			return float(marker.time)
	return -1.0


static func advance(state: State, stops: PackedFloat64Array, duration: float, delta: float) -> void:
	state.duration = duration
	if state.finished:
		return
	state.waits.resize(stops.size())
	var remaining := maxf(delta, 0.0)
	if state.waiting:
		state.waits[state.next_stop] += remaining
	elif state.next_stop < stops.size() and stops[state.next_stop] <= state.t + remaining:
		var next := stops[state.next_stop]
		state.waits[state.next_stop] += maxf(0.0, remaining - (next - state.t))
		state.t = next
		state.waiting = true
	else:
		state.t = minf(duration, state.t + remaining)
		state.finished = state.t >= duration
	state.e = elapsed_at(stops, state.waits, state.t) + state.shift


# 目印の時刻 time へ飛ぶ。次に止まるのは時刻 >= time の最初の印で、そこから先の待ちは 0 に戻す。
# 経過時間 e は戻さず、差を shift に残す。
static func jump(state: State, stops: PackedFloat64Array, time: float) -> void:
	var old_e := state.e
	state.t = clampf(time, 0.0, state.duration)
	state.waiting = false
	state.finished = false
	state.waits.resize(stops.size())
	var first := 0
	while first < stops.size() and stops[first] < state.t:
		first += 1
	state.next_stop = first
	for i in range(first, stops.size()):
		state.waits[i] = 0.0
	state.shift = old_e - elapsed_at(stops, state.waits, state.t)
	state.e = old_e


static func release(state: State) -> void:
	if state.waiting:
		state.waiting = false
		state.next_stop += 1
		state.finished = state.t >= state.duration


static func elapsed_at(stops: PackedFloat64Array, waits: PackedFloat64Array, t: float) -> float:
	var result := t
	for i in mini(stops.size(), waits.size()):
		if stops[i] > t:
			break
		result += waits[i]
	return result


static func preview_at(stops: PackedFloat64Array, planned_waits: PackedFloat64Array, duration: float, at: float) -> State:
	var state := State.new()
	state.t = at
	state.duration = duration
	state.waits.resize(stops.size())
	while state.next_stop < stops.size() and stops[state.next_stop] < at:
		state.waits[state.next_stop] = planned_waits[state.next_stop]
		state.next_stop += 1
	state.e = elapsed_at(stops, state.waits, at)
	return state
