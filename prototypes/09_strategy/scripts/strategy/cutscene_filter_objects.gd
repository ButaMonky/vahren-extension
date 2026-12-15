# 空白へ追加するフィルタ帯。直前のメディアに掛けるフィルタ効果とは区別する。
extends RefCounted

const Fields := preload("cutscene_filter_fields.gd")
const IMAGE := "filter_object"
const AUDIO := "audio_filter_object"
const TRANSITION := "transition_object"
const KINDS := [IMAGE, AUDIO, TRANSITION]


static func kind_for(title: String) -> String:
	if title in ["音量フェード", "モノラル化", "音量調整"]:
		return AUDIO
	if title == "シーンチェンジ" or title.ends_with("(シーンチェンジ)"):
		return TRANSITION
	return IMAGE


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
	if not title is String or not Fields.ROWS.has(title) or kind_for(title) != track.kind:
		return false
	var expected: Dictionary = Fields.OPTIONS.get(title, {})
	if not options is Dictionary or options.size() != expected.size():
		return false
	for key: String in expected:
		if typeof(options.get(key)) != typeof(expected[key]):
			return false
	return true
