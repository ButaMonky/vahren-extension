# 音に掛ける音声フィルタ効果（AviUtl2 の 音量フェード・音量調整・モノラル化）。
# 音の帯に付いた効果、段に置いた音声フィルタ効果、音声フィルタオブジェクトを、上から順に音の値へ重ねる。
# 音量は pose.volume（倍）、左右は pose.pan（-100〜100）、モノラル化は pose.mono（比率 -1〜1）に入れる。
# 鳴らすとき（cutscene_canvas.gd の _sync_audio）が音量と左右を使い、モノラル化は音の通り道（バス）で左右をまとめる。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const Fields := preload("cutscene_filter_fields.gd")

const TITLES := ["音量フェード", "モノラル化", "音量調整"]
const PAN_LIMIT := 100.0


# items は効果の並び。レイヤーのものは自分の帯の時刻（at・span）を持つ。
static func apply(track: Dictionary, pose: Dictionary, age: float, length: float, extra: Array = []) -> void:
	var own: Variant = track.get("attached_effects", [])
	var items: Array = own.duplicate() if own is Array else []
	items.append_array(extra)
	if items.is_empty():
		return
	var gain := 1.0
	var pan := float(pose.get("pan", 0.0))
	for item: Variant in items:
		if not _enabled(item):
			continue
		var at: Variant = item.get("at")
		var span: Variant = item.get("span")
		var t := float(at) if at is float or at is int else age
		var whole := float(span) if span is float or span is int else length
		match String(item.filter_name):
			"音量フェード":
				gain *= fade(number(item, "filter_45_01"), number(item, "filter_45_02"), t, whole)
			"音量調整":
				gain *= number(item, "filter_47_01") / 100.0
				pan = clampf(pan + number(item, "filter_47_02"), -PAN_LIMIT, PAN_LIMIT)
			"モノラル化":
				pose.mono = number(item, "filter_46_01") / 100.0
	pose.volume = float(pose.get("volume", 1.0)) * gain
	pose.pan = pan


# 音量フェード：始めの fade_in 秒で 0 から、終わりの fade_out 秒で 0 へ（帯の長さが足りなければ重ねて掛ける）。
static func fade(fade_in: float, fade_out: float, age: float, length: float) -> float:
	var gain := 1.0
	if fade_in > 0.0:
		gain *= clampf(age / fade_in, 0.0, 1.0)
	if fade_out > 0.0:
		gain *= clampf((length - age) / fade_out, 0.0, 1.0)
	return gain


static func _enabled(item: Variant) -> bool:
	return item is Dictionary and str(item.get("kind")) == Filters.AUDIO_EFFECT and typeof(item.get("enabled")) == TYPE_BOOL \
		and item.enabled and str(item.get("filter_name")) in TITLES


static func number(item: Dictionary, key: String) -> float:
	var spec: Array = Fields.NUMBERS[key]
	var value: Variant = item.get("properties", {}).get(key)
	if (value is float or value is int) and is_finite(value):
		return clampf(float(value), float(spec[1]), float(spec[2]))
	return float(spec[4])
