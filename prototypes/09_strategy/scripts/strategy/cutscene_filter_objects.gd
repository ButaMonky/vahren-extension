# 空白へ追加するフィルタ帯。直前のメディアに掛けるフィルタ効果とは区別する。
extends RefCounted

const Fields := preload("cutscene_filter_fields.gd")
const IMAGE := "filter_object"
const AUDIO := "audio_filter_object"
const TRANSITION := "transition_object"
const EFFECT := "effect_band"
const AUDIO_EFFECT := "audio_effect_band"
const KINDS := [IMAGE, AUDIO, TRANSITION, EFFECT, AUDIO_EFFECT]
const EFFECT_KINDS := [EFFECT, AUDIO_EFFECT]
const AUDIO_KINDS := ["audio", AUDIO, AUDIO_EFFECT]


# 同じ効果名でも追加元で帯の種類が異なる。シーンチェンジはオブジェクト側だけ。
static func kind_for(title: String, as_effect := false) -> String:
	if not Fields.ROWS.has(title):
		return ""
	if title == "シーンチェンジ" or title.ends_with("(シーンチェンジ)"):
		return "" if as_effect else TRANSITION
	if title in ["音量フェード", "モノラル化", "音量調整", "エコー", "残響", "音の高さ"]:
		return AUDIO_EFFECT if as_effect else AUDIO
	if as_effect:
		return EFFECT
	return "" if title in Fields.EFFECT_ONLY else IMAGE


static func defaults(title: String) -> Dictionary:
	var result := {}
	for key: String in Fields.ROWS.get(title, []):
		if Fields.NUMBERS.has(key):
			result[key] = Fields.NUMBERS[key][4]
	return result


static func initialize(track: Dictionary, title: String) -> void:
	track.filter_name = title
	track.filter_options = Fields.OPTIONS.get(title, {}).duplicate()
	track.properties = defaults(title)


static func valid(track: Dictionary) -> bool:
	var title: Variant = track.get("filter_name")
	var options: Variant = track.get("filter_options")
	var as_effect: bool = track.kind in EFFECT_KINDS
	if not title is String or kind_for(title, as_effect) != track.kind:
		return false
	var expected: Dictionary = Fields.OPTIONS.get(title, {})
	if not options is Dictionary or options.size() != expected.size():
		return false
	for key: String in expected:
		if typeof(options.get(key)) != typeof(expected[key]):
			return false
	return true
