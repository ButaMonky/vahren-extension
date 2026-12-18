# Common layer effect execution. One instance is owned by one source layer.
extends "res://scripts/strategy/cutscene_filters.gd"

const Attached := preload("cutscene_attached_effects.gd")
const COPY_RGBA_PATH := "res://shaders/cutscene_filter_copy_straight_rgba.gdshader"
const BORDER_NAME := "縁取り"
const SHADOW_NAME := "ドロップシャドウ"
const FILTER_PASS_COST := {"border":4,"shadow":4,"blur":2,"color_correct":1,"monochrome":1}
const MAX_LAYER_OPS := 4
const MAX_LAYER_EDGE := 4096
# 24 million aggregate pixels × RGBA8 = 96 MB max nominal color storage, not a GPU measurement.
const MAX_PASS_PIXELS := 24_000_000
var _layer_id := ""
var _layer_layout: Array = []
var _awaiting_layer_draw := false
var _layer_shader_bank := {}


# Maps only the two geometry effect inspector rows. Core compiles other effect rows and owns order.
static func compile_attached(entries: Array) -> Dictionary:
	if not Attached.valid(entries):
		return {"status":&"unsupported","ops":[]}
	var ops: Array = []
	for item: Dictionary in entries:
		if not item.enabled:
			continue
		var keys: Variant = item.get("keys", {})
		if item.kind != Attached.Filters.EFFECT or not keys is Dictionary or not keys.is_empty():
			return {"status":&"unsupported","ops":[]}
		var props: Dictionary = item.properties
		var options: Dictionary = item.filter_options
		if item.filter_name == BORDER_NAME and options["パターン画像"] == "":
			var color := _hex(options["縁色"])
			if color.is_empty():
				return {"status":&"unsupported","ops":[]}
			if props.effect_23_01 > 0.0 and Color(color).a > 0.0:
				ops.append({"type":&"border","properties":{"size":float(props.effect_23_01),
					"blur":float(props.effect_23_02),"color":color}})
		elif item.filter_name == SHADOW_NAME and options["影を別オブジェクトで描画"] == false:
			var color := _hex(options["影色"])
			if color.is_empty():
				return {"status":&"unsupported","ops":[]}
			if props.effect_25_03 > 0.0 and Color(color).a > 0.0:
				ops.append({"type":&"shadow","properties":{
					"x":float(props.effect_25_01),"y":float(props.effect_25_02),
					"density":float(props.effect_25_03),"diffusion":float(props.effect_25_04),
					"color":color,"shadow_only":false}})
		else:
			return {"status":&"unsupported","ops":[]}
	if ops.size() > MAX_LAYER_OPS:
		return {"status":&"unsupported","ops":[]}
	return {"status":&"noop" if ops.is_empty() else &"ready","ops":ops}


# source is produced by CutsceneLayerEffects.make_source. origin_px is the owner's top-left;
# subtract padding exactly once so its geometry stays in place. pending prevents a premature draw.
func submit_layer(source: Dictionary, ops: Array) -> Dictionary:
	var id: Variant = source.get("layer_id")
	if not id is String or id.is_empty() or (not _layer_id.is_empty() and id != _layer_id):
		return _original(source,&"unsupported") # A foreign layer does not retire this node's actual owner.
	_layer_id = id
	var texture: Variant = source.get("texture")
	var raw_size: Variant = source.get("size_px")
	var generation: Variant = source.get("content_revision")
	var origin: Variant = source.get("origin_px")
	if not texture is Texture2D or not raw_size is Vector2i or raw_size.x <= 0 or raw_size.y <= 0 \
			or Vector2i(texture.get_size()) != raw_size or not generation is int or generation < 0 \
			or not origin is Vector2 or not origin.is_finite() \
			or source.get("alpha_encoding") not in [&"straight",&"opaque"]:
		return _retire(source,&"unsupported")
	var normalized: Dictionary = _normalize(ops)
	if not normalized.ok:
		return _retire(source,&"unsupported")
	var filters: Array = normalized.ops
	if filters.is_empty():
		return _retire(source,&"identity")
	var pad := _raw_padding(filters)
	var padded: Vector2i = raw_size + Vector2i.ONE * pad * 2
	var kinds: Array = filters.map(func(row: Dictionary) -> String: return row["type"])
	var pass_count := 1  # Padded straight-alpha copy to privately owned first pass.
	for kind: String in kinds:
		pass_count += int(FILTER_PASS_COST[kind])
	if pad > MAX_PADDING or padded.x > MAX_LAYER_EDGE or padded.y > MAX_LAYER_EDGE \
			or padded.x*padded.y*pass_count > MAX_PASS_PIXELS:
		return _retire(source,&"unsupported")
	var stamp: Array = [texture.get_instance_id(),generation,raw_size,source.alpha_encoding,filters]
	if _static_updates and stamp == _static_stamp:
		return _result(source,&"same")
	if not _static_updates or output_size != padded or padding != pad or _layer_layout != kinds:
		if not _prepare_layer_shaders(kinds):
			return _retire(source,&"unsupported")
		_build_layer(texture,raw_size,padded,pad,filters,kinds)
	else:
		for i in filters.size():
			_filters[i]["properties"] = filters[i].properties
		if _source != texture:
			_source = texture
			_static_source_rect.texture = texture
		update(0.0)
	_static_stamp = stamp.duplicate(true)
	_awaiting_layer_draw = true
	for viewport: SubViewport in _static_viewports:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return _result(source,&"dirty")


# The borrowed FilterStack defines the operations, not the lifetime of their GPU programs.
# The Canvas shares this bank across its bands and releases it after retiring the scene.
func use_layer_shader_bank(bank: Dictionary) -> void:
	_layer_shader_bank = bank


func _load_layer_shader(path: String) -> bool:
	if path.is_empty():
		return false
	if _layer_shader_bank.has(path):
		return true
	var shader := ResourceLoader.load(path, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	if shader == null:
		return false
	_layer_shader_bank[path] = shader
	return true


func _prepare_layer_shaders(kinds: Array) -> bool:
	if not _load_layer_shader(COPY_RGBA_PATH):
		return false
	for kind: String in kinds:
		var templates: Array[Shader] = []
		match kind:
			"color_correct", "monochrome":
				templates = [COLOR]
			"blur":
				templates = [BLUR]
			"border", "shadow":
				templates = [SILHOUETTE, BLUR, COMPOSITE]
			_:
				return false
		for shader: Shader in templates:
			if not _load_layer_shader(shader.resource_path):
				return false
	return true


# The inherited pass graph still chooses its original shader and update callback.
# Only swap the Shader Resource to our prepared copy before assigning it to a material.
func _new_pass(inner: SubViewport, shader: Shader) -> Dictionary:
	var local: Shader = _layer_shader_bank[shader.resource_path] if shader != null else null
	return super._new_pass(inner, local)


func _build_layer(texture: Texture2D, extent: Vector2i, padded: Vector2i, pad: int,
		filters: Array, kinds: Array) -> void:
	_clear()
	_static_updates = true
	_layer_layout = kinds.duplicate()
	_source = texture
	_filters = filters
	padding = pad
	output_size = padded
	var first := _new_pass(null,null)
	var base: SubViewport = first.viewport
	base.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	var holder := TextureRect.new()
	holder.texture = texture
	holder.position = Vector2(pad,pad)
	holder.size = Vector2(extent)
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = _layer_shader_bank[COPY_RGBA_PATH]
	holder.material = material
	base.add_child(holder)
	_static_source_rect = holder
	var tail: SubViewport = base
	for fx: Dictionary in _filters:
		# Existing silhouette/blur/color/composite implementation, in the exact input row order.
		tail = _build_filter(fx,tail)
	output = tail.get_texture()
	update(0.0)


static func _normalize(ops: Array) -> Dictionary:
	if ops.size() > MAX_LAYER_OPS:
		return {"ok":false}
	var normalized_ops: Array = []
	for raw: Variant in ops:
		if not raw is Dictionary:
			return {"ok":false}
		var kind: Variant = raw.get("type")
		var fields: Variant = raw.get("properties")
		var keys: Variant = raw.get("keys", {})
		if not (kind is String or kind is StringName) or not FILTER_PASS_COST.has(String(kind)) \
				or not fields is Dictionary or not keys is Dictionary or not keys.is_empty():
			return {"ok":false}
		var title := String(kind)
		var props: Dictionary = TYPES[title].duplicate()
		props.merge(fields,true)
		for name_: Variant in props:
			var value: Variant = props[name_]
			if not name_ is String or ((value is float or value is int) and not is_finite(value)):
				return {"ok":false}
		if props.has("color"):
			var tint := _hex(props["color"])
			if tint.is_empty():
				return {"ok":false}
			props["color"] = tint
		var candidate := {"type":title,"enabled":true,"properties":props}
		if not validate([candidate]).is_empty():
			return {"ok":false}
		if title == "border":
			if props.size < 0.0 or props.size > 500.0 or props.blur < 0.0 or props.blur > 100.0:
				return {"ok":false}
			if props.size == 0.0 or Color(props.color).a == 0.0:
				continue
		elif title == "shadow":
			if props.shadow_only != false or absf(float(props.x)) > 1000.0 or absf(float(props.y)) > 1000.0 \
					or props.diffusion > 500.0 or props.diffusion < 0.0:
				return {"ok":false}
			if props.density == 0.0 or Color(props.color).a == 0.0:
				continue
		if title == "blur" and props.range == 0.0:
			continue
		normalized_ops.append(candidate)
	return {"ok":true,"ops":normalized_ops}


# Match the stock expansion rule without hiding overflow with padding_for's existing clamp.
static func _raw_padding(ops: Array) -> int:
	var spread := 0.0
	for fx: Dictionary in ops:
		var p: Dictionary = fx.properties
		match fx.type:
			"border":
				spread += float(p.size) * (1.0 + float(p.blur)/100.0) + 1.0
			"shadow":
				spread += maxf(absf(float(p.x)),absf(float(p.y))) + float(p.diffusion)*1.5
			"blur":
				spread += float(p.range)*1.5
	return int(ceil(spread))+2 if spread > 0.0 else 0


static func _hex(value: Variant) -> String:
	if value is Color:
		return "#" + value.to_html(true)
	if not value is String:
		return ""
	var raw: String = value.substr(1) if value.begins_with("#") else value
	if raw.length() not in [6,8] or not Color.html_is_valid(raw):
		return ""
	return "#" + Color(raw).to_html(true)


func _result(src: Dictionary,status: StringName) -> Dictionary:
	# The node property retains the setter value after rendering; only the server flips
	# UPDATE_ONCE to disabled. A settled generation does not query the server again.
	if status == &"same" and _awaiting_layer_draw:
		_awaiting_layer_draw = _static_viewports.any(func(v: SubViewport) -> bool:
			return RenderingServer.viewport_get_update_mode(v.get_viewport_rid()) == RenderingServer.VIEWPORT_UPDATE_ONCE)
	return {"texture":output,"origin_px":Vector2(src.origin_px)-Vector2(padding,padding),
		"padding_px":padding,"status":status,"pending":_awaiting_layer_draw}


func _retire(src: Dictionary,status: StringName) -> Dictionary:
	if output != null:
		_clear()
	padding = 0
	output_size = Vector2i.ZERO
	_source = null
	_filters = []
	_layer_layout.clear()
	_awaiting_layer_draw = false
	return _original(src,status)


static func _original(src: Dictionary,status: StringName) -> Dictionary:
	return {"texture":src.get("texture"),"origin_px":src.get("origin_px",Vector2.ZERO),
		"padding_px":0,"status":status,"pending":false}
