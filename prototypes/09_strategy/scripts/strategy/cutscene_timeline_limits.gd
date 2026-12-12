# 演出のタイムラインで、目印の移動や場面の長さの変更を受け付けられないときの「原因」と「理由の文」を作る。
# #1193：同じ時刻に2つ目のクリック待ちは置けない。どの待ちとぶつかったかを示す。
# #1192：場面の長さは、帯の終わりと目印より短くできない。最短値と、それを決めている帯・待ち・目印を示す。
# ここでは作品のデータを読むだけで、変更しない。
extends RefCounted

const Clock := preload("cutscene_clock.gd")
# 理由の文に名前を並べる数の上限。超えた分は「ほか N 件」にまとめる。
const LIST_LIMIT := 3
# 同じ最終時刻とみなす差（秒）。
const SAME_TIME := 0.0005


# at にある、excluded 以外のクリック待ちの番号。なければ -1。重複の判定は従来どおり時刻の完全一致。
static func stop_conflict(markers: Array, at: float, excluded: int) -> int:
	for index in markers.size():
		var marker: Dictionary = markers[index]
		if index != excluded and marker.get("kind") == Clock.KIND_STOP and float(marker.get("time", 0.0)) == at:
			return index
	return -1


# 「2.000秒には『一つ目』のクリック待ちがあります。…」。目印の欄とタイムラインの両方で使う。
static func stop_conflict_text(marker: Dictionary, duplicate_rule: String) -> String:
	return "%.3f秒には『%s』のクリック待ちがあります。%s" % [float(marker.get("time", 0.0)), String(marker.get("name", "")), duplicate_rule]


# 場面の長さの最短値と、その時刻で最後まで残る帯・目印。
# {"required": 秒, "tracks": [帯の番号...], "markers": [目印の番号...]}。どれもなければ tracks と markers は空。
static func duration_limit(shot: Dictionary, minimum: float) -> Dictionary:
	var required := minimum
	for track: Dictionary in shot.get("tracks", []):
		required = maxf(required, float(track.get("end", 0.0)))
	var markers: Array = shot.get("markers", [])
	for marker: Dictionary in markers:
		required = maxf(required, float(marker.get("time", 0.0)))
	var tracks: Array[int] = []
	var stops: Array[int] = []
	var tracks_list: Array = shot.get("tracks", [])
	for index in tracks_list.size():
		if required > minimum and absf(float(tracks_list[index].get("end", 0.0)) - required) <= SAME_TIME:
			tracks.append(index)
	for index in markers.size():
		if required > minimum and absf(float(markers[index].get("time", 0.0)) - required) <= SAME_TIME:
			stops.append(index)
	return {"required": required, "tracks": tracks, "markers": stops}


# 「4.00秒にはできません。帯「字幕」が8.00秒まであるため、8.00秒より短くできません。」
# 帯・クリック待ち・再生を止めない目印を分けて書き、同じ時刻に複数あれば全部（多ければ件数）を示す。
static func duration_limit_text(shot: Dictionary, limit: Dictionary, wanted: float, title_of: Callable) -> String:
	var required := float(limit.required)
	var parts: Array[String] = []
	var bands: Array[String] = []
	for index: int in limit.tracks:
		bands.append("「%s」" % String(title_of.call(shot.tracks[index])))
	if not bands.is_empty():
		parts.append("帯%sが%.2f秒まで" % [_names(bands), required])
	var stops: Array[String] = []
	var labels: Array[String] = []
	for index: int in limit.markers:
		var marker: Dictionary = shot.markers[index]
		if marker.get("kind") == Clock.KIND_STOP:
			stops.append("『%s』" % String(marker.get("name", "")))
		else:
			labels.append("『%s』" % String(marker.get("name", "")))
	if not stops.is_empty():
		parts.append("クリック待ち%sが%.2f秒に" % [_names(stops), required])
	if not labels.is_empty():
		parts.append("再生を止めない目印%sが%.2f秒に" % [_names(labels), required])
	if parts.is_empty():
		return ""
	return "%.2f秒にはできません。%sあるため、%.2f秒より短くできません（帯や目印は消していません）。" % [wanted, "、".join(parts), required]


# 名前を LIST_LIMIT 件まで並べ、残りは件数で示す。
static func _names(names: Array[String]) -> String:
	if names.size() <= LIST_LIMIT:
		return "・".join(names)
	return "%s ほか%d件" % ["・".join(names.slice(0, LIST_LIMIT)), names.size() - LIST_LIMIT]
