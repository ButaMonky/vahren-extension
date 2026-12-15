extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const MEDIA := {"portrait": "画像ファイル", "background": "画像ファイル", "audio": "音声ファイル",
	Cuts.COMPOSITION: "シーン", Cuts.PARTICLE: "パーティクル出力"}


# 開始は時分秒、長さは通算分秒。秒の端数は百分の一秒まで切り捨てる。
static func _time(seconds: float, hours: bool) -> String:
	var ticks := floori(seconds * 100.0 + 0.0000001)
	var minutes := floori(ticks / 6000.0)
	var prefix := "%02d:" % floori(minutes / 60.0) if hours else ""
	return prefix + "%02d:%02d.%02d" % [minutes % 60 if hours else minutes, floori(ticks / 100.0) % 60, ticks % 100]


static func band(board: Control, track: Dictionary) -> String:
	var kind: String = MEDIA.get(track.kind, Cuts.KINDS.get(track.kind, track.kind))
	if track.kind in Cuts.FilterObjects.KINDS:
		kind = track.filter_name
	if Cuts.ScreenEffects.PROPS.has(track.get("frame_source", {}).get("type")):
		kind = Cuts.FRAME_SOURCE_NAMES[track.frame_source.type]
	if Cuts.Custom.Fields.NAMES.has(track.get("frame_source", {}).get("type")):
		kind = Cuts.Custom.Fields.NAMES[track.frame_source.type]
	if track.has("particle_output"):
		kind = preload("cutscene_particle_output.gd").title(track)
	if track.has("clear_audio_buffer"):
		kind = "オーディオバッファ"
	var title: String
	if track.kind == Cuts.PARTICLE:
		# 帯の自動名「粒子」は足さず、作者が同じ「粒子」と名付けた場合だけ残す。
		title = String(track.get("name", "")).get_slice("\n", 0).strip_edges()
		if title.is_empty():
			title = String(track.get("title", "")).get_slice("\n", 0).strip_edges()
	else:
		title = board._object_label(track).get_slice("\n", 0).strip_edges()
	if title.length() > 48:
		title = title.left(47) + "…"
	var caption := kind if title.is_empty() or title == kind else "%s : %s" % [kind, title]
	return "%s\n%s (%s)" % [caption, _time(track.start, true), _time(track.end - track.start, false)]
