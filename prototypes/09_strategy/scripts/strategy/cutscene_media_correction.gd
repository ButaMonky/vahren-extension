# 単独の音声帯。左を素材の先頭より前に伸ばしたときだけ、どちらの端を残すか選ぶ。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")


static func available(canvas: Control, track: Dictionary) -> float:
	if track.kind != "audio" or track.get("loop", false):
		return 0.0
	return canvas.audio_source_length(track.get("source", ""))


static func correct(canvas: Control, track: Dictionary, left: bool, guide: PackedFloat64Array,
		fixed_start: bool, minimum_end: float) -> void:
	var duration := available(canvas, track)
	if duration <= 0.0:
		return
	var start := float(track.start)
	var end := float(track.end)
	var zero := start - Cuts._media_time(track, start)
	if not left:
		# 既に素材より長い帯は、つかんだだけで縮めない。
		guide[1] = minf(guide[1], maxf(end, zero + duration))
	elif guide[0] < zero:
		if fixed_start:
			# 中間点は場面内の元の位置に留めるので、その手前までしか動かさない。
			var shift := minf(zero - guide[0], maxf(0.0, end - minimum_end))
			guide[0] = zero - shift
			guide[1] = end - shift
		else:
			guide[0] = zero


static func offset(canvas: Control, track: Dictionary, position: float) -> float:
	if available(canvas, track) <= 0.0:
		return NAN
	return maxf(0.0, Cuts._media_time(track, position))


# 同じ長さでも 1.0 - 0.8 は 0.2 よりわずかに短い。音量等の末尾キー自体は動かさない。
static func preserve_last_key(track: Dictionary) -> void:
	var horizon := Cuts._key_horizon(track)
	for lane: Array in track.get("keys", {}).values():
		if not lane.is_empty() and float(lane.back()[0]) > horizon:
			horizon = float(lane.back()[0])
			track.key_duration = horizon
