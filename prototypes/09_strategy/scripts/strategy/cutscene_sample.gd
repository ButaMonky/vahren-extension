# 戦略の演出画面とゲームで同じ時刻を使う。再生前の状態は読まず、時刻から全項目を求める。
extends RefCounted

const Keyframes := preload("res://scripts/keyframes.gd")
const REGION_GRAYSCALE := "region_grayscale"
const KINDS := {
	"background": "背景", "portrait": "立ち絵", "camera": "カメラ", "caption": "文字",
	"audio": "音", "effect": "画面の色", REGION_GRAYSCALE: "一部を白黒にする",
}
const CHANNELS := {
	"background": {"x": 0.0, "y": 0.0, "scale": 1.0, "opacity": 1.0},
	"portrait": {"x": 960.0, "y": 900.0, "scale": 6.0, "opacity": 1.0, "rotation": 0.0,
		"clip": "idle", "expression": "", "facing": "near", "silhouette": 0.0},
	"camera": {"x": 960.0, "y": 540.0, "zoom": 1.0},
	"caption": {"x": 960.0, "y": 930.0, "opacity": 1.0, "text": ""},
	"audio": {"volume": 1.0},
	"effect": {"color": "#FFFFFF00", "opacity": 1.0},
	REGION_GRAYSCALE: {"strength": 100.0},
}
const ARRAY_KEYS := {"background": "backgrounds", "portrait": "portraits", "caption": "captions",
	"audio": "audio", "effect": "effects", REGION_GRAYSCALE: "grayscale_regions"}
const EASINGS := ["linear", "in", "out", "inout", "step", "curve"]
const STAGE_SIZE := Vector2(1920, 1080)
const STAGE_RECT_LIMITS := {"x": Vector2(0, STAGE_SIZE.x - 1), "y": Vector2(0, STAGE_SIZE.y - 1),
	"width": Vector2(1, STAGE_SIZE.x), "height": Vector2(1, STAGE_SIZE.y)}
const GRAYSCALE_DEFAULT_RECT := {"x": 640.0, "y": 360.0, "width": 640.0, "height": 360.0}
const PORTRAIT_FRAME_MODES := {"none": "なし", "inside": "枠内", "open_top": "上にはみ出す"}
const PORTRAIT_FRAME_DEFAULT := {"mode": "none", "x": 470.0, "y": 210.0, "width": 980.0, "height": 650.0}


static func validate(shot: Variant) -> String:
	if not shot is Dictionary or not _num(shot.get("duration")) or float(shot.duration) <= 0.0:
		return "演出の長さを指定してください。"
	if not shot.get("tracks") is Array:
		return "演出のトラックがありません。"
	var used := {}
	var grayscale_seen := false
	for track in shot.tracks:
		if not track is Dictionary or not track.get("id") is String or track.id.is_empty() or used.has(track.id):
			return "トラックのIDが空か重複しています。"
		var kind: Variant = track.get("kind")
		var start: Variant = track.get("start")
		var end: Variant = track.get("end")
		if not KINDS.has(kind) or not _num(start) or not _num(end) or start < 0 or end <= start or end > shot.duration:
			return "トラック「%s」の種類、開始・終了時刻を確認してください。" % track.id
		if not track.get("source", "") is String:
			return "トラック「%s」の素材名を確認してください。" % track.id
		if track.has("frame") and (kind != "portrait" or not _valid_portrait_frame(track.frame)):
			return "トラック「%s」の立ち絵の枠を確認してください。" % track.id
		if kind == REGION_GRAYSCALE:
			if grayscale_seen:
				return "一部を白黒にするトラックは、一つの場面に一つだけ使えます。"
			if not track.get("enabled", true) is bool or not _valid_stage_rect(track.get("region")):
				return "トラック「%s」の白黒にする範囲を確認してください。" % track.id
			grayscale_seen = true
		var props: Variant = track.get("properties", {})
		var key_map: Variant = track.get("keys", {})
		if not props is Dictionary or not key_map is Dictionary:
			return "トラック「%s」の項目を確認してください。" % track.id
		var schema: Dictionary = CHANNELS[kind]
		for prop in props:
			if not schema.has(prop) or not _value_matches(prop, props[prop], schema[prop]):
				return "トラック「%s」の値を確認してください。" % track.id
		for prop in key_map:
			if not schema.has(prop) or not _keys_match(prop, key_map[prop], schema[prop], end - start):
				return "トラック「%s」のキーを確認してください。" % track.id
		used[track.id] = true
	return ""


# 演出画面の座標で指定し、幅と高さは正の値に限る。
static func _valid_portrait_frame(value: Variant) -> bool:
	return value is Dictionary and PORTRAIT_FRAME_MODES.has(value.get("mode")) and _valid_stage_rect(value)


# 画面からはみ出した部分は描画時に切り、入力は見えている左上と正の寸法に限る。
static func _valid_stage_rect(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: String in STAGE_RECT_LIMITS:
		var bounds: Vector2 = STAGE_RECT_LIMITS[key]
		var number: Variant = value.get(key)
		if not _num(number) or number < bounds.x or number > bounds.y:
			return false
	return true


static func _num(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _value_matches(prop: String, value: Variant, example: Variant) -> bool:
	if prop == "color":
		return value is String and Color.html_is_valid(value)
	if prop in ["strength", "silhouette"]:
		return _num(value) and value >= 0 and value <= 100
	if example is String:
		return value is String
	return _num(value)


static func _keys_match(prop: String, keys: Variant, example: Variant, duration: float) -> bool:
	if not keys is Array:
		return false
	var previous := -1.0
	for key in keys:
		if not key is Array or key.size() < 2 or key.size() > 4 or not _num(key[0]) or not _value_matches(prop, key[1], example):
			return false
		var time := float(key[0])
		if time <= previous or time < 0.0 or time > duration:
			return false
		previous = time
		var ease: Variant = key[2] if key.size() >= 3 else "linear"
		if ease not in EASINGS:
			return false
		if ease == "curve":
			if key.size() != 4 or not key[3] is Array or key[3].size() != 4:
				return false
			for handle in key[3]:
				if not _num(handle) or handle < 0.0 or handle > 1.0:
					return false
	return true


static func sample(shot: Dictionary, time: float) -> Dictionary:
	var duration := float(shot.get("duration", 0))
	var at := clampf(time, 0.0, duration)
	var result := {"backgrounds": [], "portraits": [], "captions": [], "audio": [], "effects": [],
		"grayscale_regions": [], "camera": CHANNELS.camera.duplicate()}
	for track: Dictionary in shot.get("tracks", []):
		var start := float(track.start)
		var end := float(track.end)
		if at < start or at > end or (at == end and end < duration):
			continue
		var offset := at - start
		var kind: String = track.kind
		if kind == REGION_GRAYSCALE and not track.get("enabled", true):
			continue
		var pose: Dictionary = CHANNELS[kind].duplicate()
		pose.merge(track.get("properties", {}), true)
		for prop: String in track.get("keys", {}):
			var keys: Array = track.keys[prop]
			if keys.is_empty():
				continue
			if pose[prop] is String and prop != "color":
				var previous := step_key(keys, offset)
				if not previous.is_empty():
					pose[prop] = previous[1]
					if prop == "clip":
						pose["clip_offset"] = offset - float(previous[0])
			else:
				pose[prop] = Keyframes.sample(keys, offset)
		if pose.get("color") is String:
			pose["color"] = Color(pose.color)
		if kind == "camera":
			result.camera = pose
		else:
			result[ARRAY_KEYS[kind]].append({"id": track.id, "source": track.get("source", ""),
				"offset": offset, "pose": pose, "track": track})
	return result


static func step_key(keys: Array, time: float) -> Array:
	var result: Array = []
	for key: Array in keys:
		if float(key[0]) > time:
			break
		result = key
	return result
