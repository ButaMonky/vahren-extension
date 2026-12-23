# 物の透明度だけを変える付加効果（フェード・点滅・点滅して登場）を AviUtl2 と同じにかける。
# AviUtl2 ではどれも物全体の透明度（obj.alpha）に掛けるだけなので、絵は作り直さず描く前の不透明度に掛ける。
# 編集画面の下見もゲーム内の再生も同じ Canvas（cutscene_canvas.gd）からここを通る。
extends RefCounted

const Chain := preload("cutscene_object_filter_chain.gd")
const Filters := preload("cutscene_filter_objects.gd")
const Units := preload("cutscene_time_units.gd")
const TITLES := ["フェード", "点滅", "点滅して登場"]
# 透明度を持つ物の並び（立ち絵・画像・図形、文字、背景）。
const TARGETS := ["portraits", "texts", "backgrounds"]
const MARK := "alpha_effect_gain"


# frame.pose の物ごとに、付いている効果を上から順に掛ける。作品の帯は書き換えず、物の写しを置き換える。
static func apply(frame: Dictionary) -> void:
	var pose: Variant = frame.get("pose")
	if not pose is Dictionary:
		return
	var at := float(frame.get("time", 0.0))
	# シーンのフレームレート（採時の結果に入る。無ければ 60）。点滅のコマはこれで数える。
	var rate := float(pose.get("scene_fps", Units.FPS))
	for key: String in TARGETS:
		var entries: Variant = pose.get(key)
		if not entries is Array:
			continue
		for i in entries.size():
			var entry: Variant = entries[i]
			# 同じ frame をもう一度描くときに二重に掛けない（掛けた写しには印がある）。
			if not entry is Dictionary or not entry.get("track") is Dictionary or not entry.get("pose") is Dictionary \
					or entry.has(MARK):
				continue
			var gain := factor(entry.track, age_of(entry, at), entry.pose.get("object_effects"), rate)
			if gain >= 1.0:
				continue
			var copy: Dictionary = entry.duplicate()
			copy.pose = entry.pose.duplicate()
			copy.pose.opacity = float(entry.pose.get("opacity", 1.0)) * gain
			copy[MARK] = gain
			entries[i] = copy


# 物が出てからの秒数。採時で決まった帯の時刻（待ちの間も動く帯などはその時計）を使う。動画は再生位置なので場面の時刻から求める。
static func age_of(entry: Dictionary, at: float) -> float:
	var track: Dictionary = entry.track
	var offset: Variant = entry.get("offset")
	if (offset is float or offset is int) and not track.has("video"):
		return float(offset)
	return at - float(track.get("key_start", track.get("start", 0.0)))


# 帯に付いた有効な効果をすべて掛けた倍率（0〜1）。age は物が出てからの秒数。
# listed はその時刻のフィルタの並び（レイヤーのフィルタ効果を足したもの）。無ければ帯に付いた効果。
# レイヤーのフィルタ効果は自分の帯の時刻（at）と長さ（span）で動く。
static func factor(track: Dictionary, own_age: float, listed: Variant = null, rate := Units.FPS) -> float:
	var items: Variant = listed if listed is Array else track.get("attached_effects", [])
	if not items is Array:
		return 1.0
	var gain := 1.0
	var own_length := object_length(track)
	for item: Variant in items:
		if not item is Dictionary or str(item.get("kind")) != Filters.EFFECT or typeof(item.get("enabled")) != TYPE_BOOL \
				or not item.enabled or str(item.get("filter_name")) not in TITLES:
			continue
		var at: Variant = item.get("at")
		var span: Variant = item.get("span")
		var age := float(at) if at is float or at is int else own_age
		var length := float(span) if span is float or span is int else own_length
		match String(item.filter_name):
			"フェード":
				gain *= fade(Chain.number(item, "effect_57_01"), Chain.number(item, "effect_57_02"), age, length)
			"点滅":
				gain *= blink(Chain.number(item, "effect_75_01"), Chain.number(item, "effect_75_02"),
					Chain.number(item, "effect_75_03"), Chain.number(item, "effect_75_04"), age, rate)
			"点滅して登場":
				gain *= blink_entry(Chain.number(item, "effect_67_01"), Chain.number(item, "effect_67_02"),
					bool(Chain.option(item, "点滅間隔を一定にする")), age, length, rate)
	return clampf(gain, 0.0, 1.0)


# 物が出ている長さ（秒）。分割した帯は分割前の長さで数える。
static func object_length(track: Dictionary) -> float:
	var origin := float(track.get("key_start", track.get("start", 0.0)))
	return maxf(float(track.get("key_duration", 0.0)), float(track.get("end", origin)) - origin)


# フェード：イン秒で 0→1、終わりのアウト秒で 1→0。0 秒の側はかけない。
static func fade(fade_in: float, fade_out: float, age: float, length: float) -> float:
	var gain := 1.0
	if fade_in > 0.0:
		gain = minf(gain, age / fade_in)
	if fade_out > 0.0:
		gain = minf(gain, (length - age) / fade_out)
	return clampf(gain, 0.0, 1.0)


# 点滅（AviUtl2 のスクリプトと同じ式。1秒は rate コマ＝シーンのフレームレート）。
static func blink(speed: float, duty: float, rise: float, fall: float, age: float, rate := Units.FPS) -> float:
	if speed <= 0.0:
		# 速さ 0 は AviUtl2 では周期が求まらない（値が壊れる）。点けたままにする。
		return 1.0
	var frames := floorf(rate / speed + 0.5)
	var dark := maxf(floorf(frames * (100.0 - duty) / 100.0), 1.0) / rate
	var light := maxf(floorf(frames * duty / 100.0), 1.0) / rate
	var t := fposmod(age + 0.0001, light + dark)
	if t < light:
		var span := light * (100.0 - rise) / 100.0
		t += 1.0 / rate
		return t / span if t < span else 1.0
	t -= light
	var span := dark * (100.0 - fall) / 100.0
	t += 1.0 / rate
	return 1.0 - t / span if t < span else 0.0


# 点滅して登場（AviUtl2 のスクリプトと同じ式）。時間が負なら終わりの側で点滅して消える。
static func blink_entry(duration: float, interval: float, constant: bool, age: float, length: float, rate := Units.FPS) -> float:
	if duration == 0.0:
		return 1.0
	var t := (duration - age + length) / duration if duration < 0.0 else (duration - age) / duration
	var steps := rate * duration / maxf(interval, 1.0)
	if t <= 0.0:
		return 1.0
	if constant:
		t -= 0.0001
		return 0.0 if posmod(floori(t * steps), 2) != 0 else 1.0
	t = 1.0 - t + 0.0001
	var s := t * t / 2.0
	t += 1.0 / steps
	var e := t * t / 2.0
	return 0.0 if floorf(s * steps) == floorf(e * steps) else 1.0
