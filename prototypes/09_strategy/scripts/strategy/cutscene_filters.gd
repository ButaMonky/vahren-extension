# 演出の物の絵に「フィルタ効果」を上から順にかける部品（#895、AviUtl のフィルタ効果）。
# データの形は TASK-118 の filters と同じ：
#   {"type": "blur", "enabled": true, "properties": {"range": 10}, "keys": {"range": [[0.0, 10, "linear"]]}}
# 作り：子画面（SubViewport）を1段ずつつなぎ、前の段の絵を次の段のシェーダーが読む。
# 後の段ほど外側に入れ子にするので、同じコマの中で内側（前の段）から順に描かれる。
extends Node

const Motion := preload("res://scripts/strategy/cutscene_motion.gd")
const BLUR := preload("res://shaders/cutscene_filter_blur.gdshader")
const COLOR := preload("res://shaders/cutscene_filter_color.gdshader")
const SILHOUETTE := preload("res://shaders/cutscene_filter_silhouette.gdshader")
const COMPOSITE := preload("res://shaders/cutscene_filter_composite.gdshader")

const MAX_FILTERS := 16
const MAX_PADDING := 512

# 種類ごとの項目と既定値（AviUtl の呼び名は言葉の表で引く。ここは保存の名前）。
const TYPES := {
	"blur": {"range": 10.0, "aspect": 0.0},
	"color_correct": {"brightness": 100.0, "contrast": 100.0, "hue": 0.0, "luminance": 100.0, "saturation": 100.0},
	"monochrome": {"color": "#ffffffff", "strength": 100.0, "keep_luminance": true},
	"glow": {"strength": 40.0, "range": 30.0, "threshold": 40.0, "color": ""},
	"border": {"size": 3.0, "blur": 10.0, "color": "#000000ff"},
	"shadow": {"x": 20.0, "y": 20.0, "density": 60.0, "diffusion": 10.0, "color": "#000000ff", "shadow_only": false},
}

# 数値の範囲（検査用）。
const RANGES := {
	"range": [0.0, 500.0], "aspect": [-100.0, 100.0],
	"brightness": [0.0, 200.0], "contrast": [0.0, 200.0], "hue": [-360.0, 360.0], "luminance": [0.0, 200.0], "saturation": [0.0, 200.0],
	"strength": [0.0, 200.0], "threshold": [0.0, 100.0],
	"size": [0.0, 500.0], "blur": [0.0, 100.0],
	"x": [-2000.0, 2000.0], "y": [-2000.0, 2000.0], "density": [0.0, 100.0], "diffusion": [0.0, 500.0],
}

var output: Texture2D
var padding := 0
var output_size := Vector2i.ZERO

var _source: Texture2D
var _filters: Array = []
var _passes: Array[Dictionary] = []
var _outermost: SubViewport


# 絵と filters を渡して、子画面のつながりを作り直す。output が仕上がりの絵。
func setup(source: Texture2D, filters: Array) -> void:
	_clear()
	_source = source
	_filters = filters.filter(func(f: Variant) -> bool: return f is Dictionary and f.get("enabled", true) and TYPES.has(f.get("type")))
	padding = padding_for(_filters)
	var source_size := Vector2i(source.get_size()) if source != null else Vector2i(1, 1)
	output_size = source_size + Vector2i(padding, padding) * 2
	# 1段目：元の絵を余白つきで置く。
	var first := _new_pass(null, null)
	var holder := TextureRect.new()
	holder.texture = source
	holder.position = Vector2(padding, padding)
	holder.size = Vector2(source_size)
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	first.viewport.add_child(holder)
	var current: SubViewport = first.viewport
	for index in _filters.size():
		current = _build_filter(index, current)
	output = current.get_texture()
	update(0.0)


# 帯の中の時刻 time の値で、各段のシェーダーの値を入れる。
func update(time: float) -> void:
	for pass_info: Dictionary in _passes:
		var callback: Callable = pass_info.get("apply", Callable())
		if callback.is_valid():
			callback.call(values_at(_filters[pass_info.filter], time))


func _clear() -> void:
	if _outermost != null:
		remove_child(_outermost)
		_outermost.queue_free()
	_outermost = null
	_passes.clear()
	output = null


# 新しい段の子画面を作る。前の段（inner）を子として入れ子にして、先に描かれるようにする。
func _new_pass(inner: SubViewport, shader: Shader) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.size = output_size
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	var info := {"viewport": viewport}
	if inner != null:
		# 前の段は今いちばん外側の子画面。これを新しい段の中へ移す。
		inner.get_parent().remove_child(inner)
		viewport.add_child(inner)
	if shader != null:
		var rect := TextureRect.new()
		rect.size = Vector2(output_size)
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var material := ShaderMaterial.new()
		material.shader = shader
		rect.material = material
		viewport.add_child(rect)
		info.rect = rect
		info.material = material
	add_child(viewport)
	_outermost = viewport
	return info


# 前の段 input の絵を読む段を作る（読む絵は input、つまり1つ内側の子画面）。
func _step(input: SubViewport, shader: Shader, filter: int, apply: Callable) -> SubViewport:
	var info := _new_pass(input, shader)
	info.rect.texture = input.get_texture()
	info.filter = filter
	info.apply = func(values: Dictionary) -> void: apply.call(info.material, values)
	_passes.append(info)
	return info.viewport


func _build_filter(index: int, input: SubViewport) -> SubViewport:
	match String(_filters[index].type):
		"blur":
			var horizontal := _step(input, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("direction", Vector2(1, 0))
				m.set_shader_parameter("radius", _blur_axes(v).x))
			return _step(horizontal, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("direction", Vector2(0, 1))
				m.set_shader_parameter("radius", _blur_axes(v).y))
		"color_correct":
			return _step(input, COLOR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 0)
				for key: String in ["brightness", "contrast", "hue", "luminance", "saturation"]:
					m.set_shader_parameter(key, float(v[key])))
		"monochrome":
			return _step(input, COLOR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 1)
				m.set_shader_parameter("mono_color", v.color)
				m.set_shader_parameter("strength", float(v.strength))
				m.set_shader_parameter("keep_luminance", bool(v.keep_luminance)))
		"glow":
			var bright := _step(input, SILHOUETTE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 2)
				m.set_shader_parameter("threshold", float(v.threshold) / 100.0))
			var spread := _blur_pair(bright, index, func(v: Dictionary) -> float: return float(v.range))
			return _composite(spread, input, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 2)
				m.set_shader_parameter("amount", float(v.strength) / 100.0 * 2.0)
				m.set_shader_parameter("use_color", v.color is Color)
				if v.color is Color:
					m.set_shader_parameter("tint", v.color))
		"border":
			var outline := _step(input, SILHOUETTE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 0)
				m.set_shader_parameter("size", float(v.size))
				m.set_shader_parameter("fill", v.color))
			var soft := _blur_pair(outline, index, func(v: Dictionary) -> float: return float(v.size) * float(v.blur) / 100.0)
			return _composite(soft, input, index, func(m: ShaderMaterial, _v: Dictionary) -> void:
				m.set_shader_parameter("mode", 0)
				m.set_shader_parameter("amount", 1.0))
		"shadow":
			var cast := _step(input, SILHOUETTE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 1)
				m.set_shader_parameter("offset", Vector2(float(v.x), float(v.y)))
				var fill: Color = v.color
				fill.a *= float(v.density) / 100.0
				m.set_shader_parameter("fill", fill))
			var soft := _blur_pair(cast, index, func(v: Dictionary) -> float: return float(v.diffusion))
			return _composite(soft, input, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 1 if bool(v.shadow_only) else 0)
				m.set_shader_parameter("amount", 1.0))
	return input


func _blur_pair(input: SubViewport, index: int, radius: Callable) -> SubViewport:
	var horizontal := _step(input, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
		m.set_shader_parameter("direction", Vector2(1, 0))
		m.set_shader_parameter("radius", float(radius.call(v))))
	return _step(horizontal, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
		m.set_shader_parameter("direction", Vector2(0, 1))
		m.set_shader_parameter("radius", float(radius.call(v))))


# 作った絵（top）と、フィルタをかける前の絵（base）を重ねる段。
func _composite(top: SubViewport, base: SubViewport, index: int, apply: Callable) -> SubViewport:
	var result := _step(top, COMPOSITE, index, apply)
	_passes.back().material.set_shader_parameter("base", base.get_texture())
	return result


# 縦横比：正で縦に長く（横のぼかしを弱く）、負で横に長く。
static func _blur_axes(values: Dictionary) -> Vector2:
	var r := float(values.range)
	var aspect := float(values.aspect) / 100.0
	return Vector2(r * (1.0 - maxf(aspect, 0.0)), r * (1.0 + minf(aspect, 0.0)))


# 時刻 time の値（既定値＋properties＋キー）。色は Color にする（空の文字は「元の色」のまま空）。
static func values_at(filter: Dictionary, time: float) -> Dictionary:
	var values: Dictionary = TYPES.get(filter.get("type", ""), {}).duplicate()
	values.merge(filter.get("properties", {}), true)
	var keys: Dictionary = filter.get("keys", {})
	for key: String in keys:
		if values.has(key) and keys[key] is Array and not keys[key].is_empty():
			values[key] = Motion.sample(keys[key], time)
	for key: String in values:
		if key == "color" and values[key] is String:
			values[key] = Color(values[key]) if not String(values[key]).is_empty() else ""
	return values


# 絵の外へ広がる分の余白（ぼかし・グロー・縁取り・シャドー）。キーで一番大きくなる時も含める。
static func padding_for(filters: Array) -> int:
	var total := 0.0
	for filter: Dictionary in filters:
		if not filter.get("enabled", true):
			continue
		var most := func(key: String) -> float:
			var value := absf(float(TYPES.get(filter.type, {}).get(key, 0.0)))
			if filter.get("properties", {}).has(key):
				value = absf(float(filter.properties[key]))
			for key_entry: Array in filter.get("keys", {}).get(key, []):
				value = maxf(value, absf(float(key_entry[1])))
			return value
		match String(filter.get("type", "")):
			"blur":
				total += most.call("range") * 1.5
			"glow":
				total += most.call("range") * 1.5
			"border":
				total += most.call("size") * (1.0 + most.call("blur") / 100.0) + 1.0
			"shadow":
				total += maxf(most.call("x"), most.call("y")) + most.call("diffusion") * 1.5
	return mini(int(ceil(total)) + 2, MAX_PADDING)


# 保存の形の検査。問題が無ければ空の文字。
static func validate(filters: Variant) -> String:
	if not filters is Array:
		return "フィルタの一覧が配列ではありません。"
	if filters.size() > MAX_FILTERS:
		return "1つの物にフィルタは %d 個までです。" % MAX_FILTERS
	for filter: Variant in filters:
		if not filter is Dictionary or not TYPES.has(filter.get("type")):
			return "知らない種類のフィルタがあります：%s" % str(filter.get("type") if filter is Dictionary else filter)
		var known: Dictionary = TYPES[filter.type]
		for key: String in filter.get("properties", {}):
			if not known.has(key):
				return "%s に %s という項目はありません。" % [filter.type, key]
			var value: Variant = filter.properties[key]
			if RANGES.has(key) and (not (value is float or value is int) or float(value) < RANGES[key][0] or float(value) > RANGES[key][1]):
				return "%s の %s が範囲（%s〜%s）の外です。" % [filter.type, key, RANGES[key][0], RANGES[key][1]]
		for key: String in filter.get("keys", {}):
			if not known.has(key) or not RANGES.has(key):
				return "%s の %s にはキーを打てません。" % [filter.type, key]
	return ""
