# 演出の再生位置と、待っている間も進む経過時間を計算する。
extends RefCounted

const KIND_LABEL := "label"
const KIND_STOP := "stop"
const DEFAULT_WAIT := 1.0


class State:
	var t := 0.0
	var e := 0.0
	var next_stop := 0
	var waiting := false
	var waits := PackedFloat64Array()
	var finished := false
	var duration := INF

	func to_dict() -> Dictionary:
		return {"t": t, "e": e, "next_stop": next_stop, "waiting": waiting,
			"waits": Array(waits), "finished": finished}

	static func from_dict(data: Dictionary, limit := INF) -> State:
		var state := State.new()
		state.duration = limit
		state.t = float(data.get("t", 0.0))
		state.e = float(data.get("e", 0.0))
		state.next_stop = int(data.get("next_stop", 0))
		state.waiting = bool(data.get("waiting", false))
		state.waits = PackedFloat64Array(data.get("waits", []))
		state.finished = bool(data.get("finished", false))
		return state


static func stop_markers(shot: Dictionary) -> Array:
	var markers: Array = shot.get("markers", []).filter(
		func(marker: Dictionary) -> bool: return marker.get("kind") == KIND_STOP)
	markers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	return markers


static func stop_times(shot: Dictionary) -> PackedFloat64Array:
	var times := PackedFloat64Array()
	for marker: Dictionary in stop_markers(shot):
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
	state.e = elapsed_at(stops, state.waits, state.t)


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
