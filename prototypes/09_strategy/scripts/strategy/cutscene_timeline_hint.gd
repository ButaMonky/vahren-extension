extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const MEDIA := {"portrait": "画像ファイル", "background": "画像ファイル", "audio": "音声ファイル", Cuts.COMPOSITION: "シーン"}


# 開始は時分秒、長さは通算分秒。秒の端数は百分の一秒まで切り捨てる。
static func _time(seconds: float, hours: bool) -> String:
	var ticks := floori(seconds * 100.0 + 0.0000001)
	var minutes := floori(ticks / 6000.0)
	var prefix := "%02d:" % floori(minutes / 60.0) if hours else ""
	return prefix + "%02d:%02d.%02d" % [minutes % 60 if hours else minutes, floori(ticks / 100.0) % 60, ticks % 100]


static func band(board: Control, track: Dictionary) -> String:
	var kind: String = MEDIA.get(track.kind, Cuts.KINDS.get(track.kind, track.kind))
	var title: String = board._object_label(track).get_slice("\n", 0).strip_edges()
	if title.length() > 48:
		title = title.left(47) + "…"
	var caption := kind if title.is_empty() or title == kind else "%s : %s" % [kind, title]
	return "%s\n%s (%s)" % [caption, _time(track.start, true), _time(track.end - track.start, false)]
