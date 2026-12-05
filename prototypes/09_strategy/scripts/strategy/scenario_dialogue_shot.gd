# 会話の台詞を、後から個別に直せる字幕・立ち絵・音声とクリック待ちに写す。
extends RefCounted

const Flow := preload("scenario_event.gd")
const View := preload("scenario_event_view.gd")
const Cuts := preload("cutscene_sample.gd")
const Canvas := preload("cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")

# 演出編集の長さ欄は0.01秒刻み、最大600秒。
const MAX_CENTISECONDS := 60000


static func from_dialogue(node: Dictionary, project: Dictionary, prefer_rig: bool = false) -> Dictionary:
	if node.get("kind") != "dialogue":
		return {}
	# 元のイベントの前後を必要とせず、通常の会話と同じ規則で台詞欄だけを検査する。
	var dialogue := node.duplicate()
	dialogue.id = "dialogue"
	dialogue.next = "end"
	if not Flow.validate({"start": "dialogue", "nodes": [dialogue, {"id": "end", "kind": "end"}]}).is_empty():
		return {}
	var shot := {"layer_order": "free", "tracks": [], "markers": [], "duration": 0.0}
	var lines := Flow.dialogue_lines(node)
	var elapsed := 0
	for index: int in lines.size():
		var line: Dictionary = lines[index]
		var person := Flow.dialogue_person(line, project)
		var speaker: String = person.get("name", "")
		if speaker.is_empty():
			speaker = line.speaker
		var length := maxf(2.5, 1.0 + String(line.text).length() / 12.0)
		var voice: String = line.get("voice", "")
		var voice_length := 0.0
		if not voice.is_empty():
			var stream := View.load_dialogue_voice(voice)
			if stream == null:
				return {}
			voice_length = stream.get_length()
			if not is_finite(voice_length) or voice_length <= 0.0:
				return {}
			length = maxf(length, voice_length + 0.02)
		var start := elapsed / 100.0
		elapsed += ceili(length * 100.0)
		if elapsed > MAX_CENTISECONDS:
			return {}
		var end := elapsed / 100.0
		var row := "台詞%d" % (index + 1)
		var prefix := "line_%d_" % (index + 1)
		var portrait := _portrait(person, line.get("expression", ""), prefer_rig)
		if not portrait.is_empty():
			portrait.properties.x = 1510.0 if line.get("portrait_side", "left") == "right" else 410.0
			portrait.properties.y = 690.0
			portrait.merge({"kind": "portrait", "id": prefix + "portrait", "name": row + "の立ち絵", "start": start, "end": end})
			shot.tracks.append(portrait)
		shot.tracks.append({"kind": "caption", "id": prefix + "caption", "name": row + "の字幕", "start": start, "end": end,
			"properties": {"speaker": speaker, "text": line.text, "x": 960.0, "y": 810.0, "line_width": 1620.0}})
		if not voice.is_empty():
			shot.tracks.append({"kind": "audio", "id": prefix + "voice", "name": row + "の音声",
				"audio_group": "voice", "source": _asset_source(voice), "start": start, "end": start + voice_length})
		shot.markers.append({"kind": "stop", "name": row + "を読み終える", "time": (elapsed - 1) / 100.0})
	shot.duration = elapsed / 100.0
	return shot if Cuts.validate(shot).is_empty() else {}


# 書き出し時には元の作品にあるファイルも持ち運べるよう、実体の場所を渡す。
static func _asset_source(path: String) -> String:
	var resolved := Rig.image_path(Canvas.SOURCE_BASE, path)
	return ProjectSettings.globalize_path(resolved) if FileAccess.file_exists(resolved) else resolved


static func _portrait(person: Dictionary, expression: String, prefer_rig: bool) -> Dictionary:
	var motion: String = person.get("leader_motion", "")
	if prefer_rig and not motion.is_empty():
		var source := _asset_source(motion)
		var rig := Rig.load_file(source)
		var face := "" if expression == "default" else expression
		if not rig.is_empty() and (face.is_empty() or rig.get("expressions", {}).has(face)):
			return {"source": source, "properties": {"expression": face, "scale": 6.0}}
	var faces: Dictionary = person.get("portraits", {})
	for key: String in [expression, "default"]:
		if key.is_empty() or not faces.has(key):
			continue
		var path: String = faces[key]
		var image := Rig.read_image(Canvas.SOURCE_BASE, path)
		if image != null:
			return {"source": _asset_source(path), "properties": {
				"scale": minf(680.0 / image.get_width(), 570.0 / image.get_height())}}
	return {}
