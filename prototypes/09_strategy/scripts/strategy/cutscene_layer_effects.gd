# Ordinary effect input before a single band joins the scene.
# This file does not load Canvas or Attached, so the inspector can query it without a cycle.
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const COLOR := "色調補正"
const OUTLINE := "縁取り"
const SHADOW := "ドロップシャドウ"
const MAX_OPS := 4
const LUMA := Vector3(0.299, 0.587, 0.114)
const TEXT_CLOSED := [&"color_runs", &"trail", &"mask", &"clip_base", &"frame_source", &"video"]

static func make_source(layer_id: String, texture: Texture2D, content_revision: int,
		origin_px: Vector2 = Vector2.ZERO, alpha_encoding: StringName = &"straight") -> Dictionary:
	if layer_id.is_empty() or texture == null or content_revision < 0 or not origin_px.is_finite() \
			or alpha_encoding not in [&"straight", &"opaque"]:
		return {}
	var size := Vector2i(texture.get_size())
	if size.x < 1 or size.y < 1:
		return {}
	return {"layer_id": layer_id, "texture": texture, "size_px": size, "origin_px": origin_px,
		"content_revision": content_revision, "alpha_encoding": alpha_encoding}


static func creation_capability(track: Dictionary, effect_name: String, prepared: Dictionary = {}) -> Dictionary:
	if effect_name not in [COLOR, OUTLINE, SHADOW]:
		return _capability(false, &"unconnected_effect")
	var kind := source_kind(track)
	if kind.is_empty() or (effect_name != COLOR and kind != &"png"):
		return _capability(false, &"unsupported_source")
	var row := prepared
	if row.is_empty():
		row = {"kind": Filters.EFFECT, "enabled": true}
		Filters.initialize(row, effect_name)
	if row.get("filter_name") != effect_name or not _ordinary_record(row):
		return _capability(false, &"unsupported_settings")
	if effect_name == COLOR and _color_op(row).is_empty():
		return _capability(false, &"unsupported_color_options")
	var options: Dictionary = row.get("filter_options", {})
	if effect_name == OUTLINE and not str(options.get("パターン画像", "")).is_empty():
		return _capability(false, &"unsupported_pattern")
	if effect_name == SHADOW and options.get("影を別オブジェクトで描画", false):
		return _capability(false, &"unsupported_separate_shadow")
	return _capability(true, &"ordinary")


static func source_kind(track: Dictionary) -> StringName:
	for key: StringName in TEXT_CLOSED:
		if track.has(key):
			return &""
	if track.get("blend", "normal") != "normal" or track.get("run_during_wait", false):
		return &""
	match track.get("kind"):
		"portrait":
			if str(track.get("source", "")).get_extension().nocasecmp_to("png") == 0:
				return &"png"
		"frame_clip":
			var figure: Variant = track.get("figure")
			if figure is Dictionary and not str(figure.get("type", "")).is_empty() and figure.type != "背景":
				return &"figure"
		"text":
			return &"text"
	return &""


static func compile_ops(rows: Array, shape_compile := Callable()) -> Dictionary:
	var ops: Array[Dictionary] = []
	for item: Variant in rows:
		if not item is Dictionary or not item.get("enabled") is bool:
			return _plan(&"unsupported")
		if not item.enabled:
			continue
		var name: String = str(item.get("filter_name", ""))
		if name == COLOR:
			var op := _color_op(item)
			if op.is_empty():
				return _plan(&"unsupported")
			if not _neutral_color(op.properties):
				ops.append(op)
		elif name in [OUTLINE, SHADOW] and shape_compile.is_valid():
			# The adapter maps the same one stored row into existing ordered FilterStack descriptors.
			var mapped: Variant = shape_compile.call([item])
			if not mapped is Dictionary or mapped.get("status") not in [&"ready", &"noop"] \
					or not mapped.get("ops") is Array:
				return _plan(&"unsupported")
			for op: Variant in mapped.ops:
				if not op is Dictionary or op.get("type") not in [&"border", &"shadow"] or not op.get("properties") is Dictionary:
					return _plan(&"unsupported")
				ops.append(op)
		else:
			return _plan(&"unsupported")
		if ops.size() > MAX_OPS:
			return _plan(&"unsupported")
	return _plan(&"noop" if ops.is_empty() else &"ready", ops)


static func correct_plain_color(col: Color, values: Dictionary) -> Color:
	# Constant-colour optimization for the exact neutral-hue existing COLOR mode 0.
	# It is linear until the last clamp, including signed luminance vs. the midpoint 100.
	var color := Vector3(col.r, col.g, col.b) * (float(values.brightness) / 100.0)
	color += Vector3.ONE * ((float(values.luminance) - 100.0) / 100.0)
	color = (color - Vector3.ONE * 0.5) * (float(values.contrast) / 100.0) + Vector3.ONE * 0.5
	var gray := color.dot(LUMA)
	color = (Vector3.ONE * gray).lerp(color, float(values.saturation) / 100.0)
	color = color.clamp(Vector3.ZERO, Vector3.ONE)
	return Color(color.x, color.y, color.z, col.a)


static func _color_op(row: Dictionary) -> Dictionary:
	if not _ordinary_record(row):
		return {}
	var opts: Dictionary = row.filter_options
	var n: Dictionary = row.properties
	if str(opts.get("色空間", "")) != "YUV" or opts.get("飽和する") != true \
			or n.filter_00_03 != 0.0 or n.filter_00_04 != 0.0:
		return {}
	return {"type": &"color_correct", "properties": {
		"brightness": float(n.filter_00_01), "contrast": float(n.filter_00_02),
		"hue": 0.0, "luminance": float(n.filter_00_05), "saturation": float(n.filter_00_06),
	}}


static func _ordinary_record(row: Dictionary) -> bool:
	if row.get("kind") != Filters.EFFECT or not row.get("properties") is Dictionary \
			or row.get("keys", {}) != {} or not Filters.valid(row):
		return false
	var numbers: Dictionary = row.properties
	var defaults := Filters.defaults(row.filter_name)
	if numbers.size() != defaults.size():
		return false
	for k: String in defaults:
		var value: Variant = numbers.get(k)
		var definition: Array = Filters.Fields.NUMBERS[k]
		if not (value is float or value is int) or not is_finite(value) \
				or value < definition[1] or value > definition[2] or (definition[3] == 1.0 and value != roundf(value)):
			return false
	return true


static func _neutral_color(values: Dictionary) -> bool:
	return values.brightness == 100.0 and values.contrast == 100.0 \
		and values.luminance == 100.0 and values.saturation == 100.0


static func _plan(status: StringName, ops: Array = []) -> Dictionary:
	return {"status": status, "ops": ops}


static func _capability(available: bool, reason: StringName) -> Dictionary:
	return {"available": available, "reason": reason}
