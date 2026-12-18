# 物（立ち絵・画像・図形）に付けた「フィルタ効果」（AviUtl2）を、描画面の絵に上から順にかける。
# 編集画面の下見とゲーム内の再生は同じ Canvas（cutscene_canvas.gd）を使うので、どちらでも同じに効く。
# 作り：子画面（SubViewport）を1段ずつつなぎ、前の段を次の段の中へ入れ子にする（内側から先に描かれる）。
# 値は AviUtl2 では物の画素で決まるので、物の拡大・回転（basis）を掛けて描画面の画素に直す。
extends RefCounted

const Fields := preload("cutscene_filter_fields.gd")
const Filters := preload("cutscene_filter_objects.gd")
const COLOR := preload("res://shaders/cutscene_object_filter_color.gdshader")
const SHADOW := preload("res://shaders/cutscene_object_filter_shadow.gdshader")
const BLUR := preload("res://shaders/cutscene_object_filter_blur.gdshader")
const UNDER := preload("res://shaders/cutscene_object_filter_under.gdshader")
const OUTLINE := preload("res://shaders/cutscene_object_filter_outline.gdshader")
const OUTLINE_MASK := preload("res://shaders/cutscene_outline_horizontal.gdshader")

# 描画できるフィルタ効果の名前。ここに無いものは今は絵を変えない（順番は保つ）。
const SUPPORTED := ["色調補正", "ドロップシャドウ", "縁取り"]
const COLOR_SPACES := ["YUV", "OKLAB"]

var root: SubViewport
var output: Texture2D
var _source: Node
var _source_home: Node
var _layout: Array = []
var _passes: Array[Dictionary] = []
var _viewports: Array[SubViewport] = []
var _values: Array = []
var _outer: SubViewport


# 物の帯に付いた、有効で描画できるフィルタ効果（上から順）。
static func effects(frame: Dictionary) -> Array:
	var track: Variant = frame.get("track", {})
	if not track is Dictionary:
		return []
	var items: Variant = track.get("attached_effects", [])
	if not items is Array:
		return []
	return items.filter(func(item: Variant) -> bool:
		return item is Dictionary and str(item.get("kind")) == Filters.EFFECT and typeof(item.get("enabled")) == TYPE_BOOL \
			and item.enabled and str(item.get("filter_name")) in SUPPORTED and _draws(item))


# パターン画像で描く縁は未対応。無効・幅ゼロは元の帯と他の効果をそのまま残す。
static func _draws(item: Dictionary) -> bool:
	return item.filter_name != "縁取り" or (String(option(item, "パターン画像")).is_empty() and number(item, "effect_23_01") > 0.0)


static func active(frame: Dictionary) -> bool:
	return not effects(frame).is_empty()


# 項目の値。保存に無いときは AviUtl2 の既定値。
static func number(item: Dictionary, key: String) -> float:
	var value: Variant = item.get("properties", {}).get(key)
	if value is float or value is int:
		return float(value)
	return float(Fields.NUMBERS[key][4])


static func option(item: Dictionary, key: String) -> Variant:
	var options: Variant = item.get("filter_options", {})
	var fallback: Variant = Fields.OPTIONS.get(String(item.get("filter_name", "")), {}).get(key)
	if options is Dictionary and options.has(key) and typeof(options[key]) == typeof(fallback):
		return options[key]
	return fallback


# 「000000」の形の色。空や不正なら fallback。
static func color_of(text: Variant, fallback := Color.BLACK) -> Color:
	var hex := String(text).trim_prefix("#")
	if hex.length() != 6 or not hex.is_valid_hex_number():
		return fallback
	return Color.html("#" + hex)


# 段の種類と分岐だけを記録。「半画素未満のぼかし」は既存BLURで素通しなので面を作らない。
static func layout_of(items: Array, scale := 1.0) -> Array:
	var layout := []
	for item: Dictionary in items:
		var title := String(item.filter_name)
		var branch := false
		if title == "ドロップシャドウ":
			branch = bool(option(item, "影を別オブジェクトで描画"))
		elif title == "縁取り":
			branch = number(item, "effect_23_01") * scale * number(item, "effect_23_02") / 100.0 >= 0.5
		layout.append([title, branch])
	return layout


# source（描画面か、その外側の縁取りの子画面）を入れ子にし、効果をかけた絵を output に出す。
# 段の作り直し・値の変更時は真。parent は一番外の子画面を置く所、home は source を戻す所。
# outline は縁取り {"surface", "alpha", "radius", "color"}。あれば先に縁取りを付けた絵へ効果をかける。
func sync(parent: Node, source: SubViewport, home: Node, items: Array, basis: Transform2D, outline := {}) -> bool:
	var layout := layout_of(items, sqrt(absf(basis.determinant())))
	layout.append(not outline.is_empty())
	var rebuilt := false
	if root == null or layout != _layout or not is_same(source, _source) or source.size != root.size:
		release()
		_build(parent, source, home, items, layout, outline)
		rebuilt = true
	if root.get_parent() != parent:
		root.get_parent().remove_child(root)
		parent.add_child(root)
	var values := _apply(items, basis, outline)
	var changed := rebuilt or values != _values
	if changed:
		_values = values
		arm()
	return changed


# 外す。source を元の場所へ戻し、子画面を捨てる。
func release() -> void:
	# 外の処理（縁取り）が先に source を持ち出していたら、そのままにする。
	if _source != null and is_instance_valid(_source) and _source_home != null and is_instance_valid(_source_home) \
			and root != null and is_instance_valid(root) and root.is_ancestor_of(_source):
		_source.get_parent().remove_child(_source)
		_source_home.add_child(_source)
	if root != null and is_instance_valid(root):
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		root.queue_free()
	root = null
	output = null
	_source = null
	_source_home = null
	_layout = []
	_passes.clear()
	_viewports.clear()
	_values = []


# 次のコマで全段を一回描く。
func arm() -> void:
	for viewport: SubViewport in _viewports:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build(parent: Node, source: SubViewport, home: Node, items: Array, layout: Array, outline: Dictionary) -> void:
	_source = source
	_source_home = home
	_layout = layout
	_outer = null
	var current: Texture2D = source.get_texture()
	if not outline.is_empty():
		# 縁取りの子画面（source）は透過を横に広げただけなので、色は描画面から読む。
		var stroke: Dictionary = _nest(OUTLINE, outline.surface)
		stroke.material.set_shader_parameter("outline_enabled", true)
		stroke.material.set_shader_parameter("outline_alpha", outline.alpha)
		_passes.append({"index": -1, "role": "outline", "material": stroke.material})
		current = stroke.viewport.get_texture()
	var deferred: Array[Texture2D] = []
	for i in items.size():
		var item: Dictionary = items[i]
		match String(item.filter_name):
			"色調補正":
				var step: Dictionary = _nest(COLOR, current)
				_passes.append({"index": i, "role": "color", "material": step.material})
				current = step.viewport.get_texture()
			"縁取り":
				var horizontal: Dictionary = _nest(OUTLINE_MASK, current)
				_passes.append({"index": i, "role": "edge_x", "material": horizontal.material})
				var vertical: Dictionary = _nest(OUTLINE_MASK, horizontal.viewport.get_texture())
				_passes.append({"index": i, "role": "edge_y", "material": vertical.material})
				var mask: Texture2D = vertical.viewport.get_texture()
				if bool(layout[i][1]):
					var soft_x: Dictionary = _nest(BLUR, mask)
					_passes.append({"index": i, "role": "edge_soft_x", "material": soft_x.material})
					var soft_y: Dictionary = _nest(BLUR, soft_x.viewport.get_texture())
					_passes.append({"index": i, "role": "edge_soft_y", "material": soft_y.material})
					mask = soft_y.viewport.get_texture()
				var edge: Dictionary = _nest(OUTLINE, current)
				edge.material.set_shader_parameter("outline_enabled", true)
				edge.material.set_shader_parameter("outline_alpha", mask)
				_passes.append({"index": i, "role": "edge_ink", "material": edge.material})
				current = edge.viewport.get_texture()
			"ドロップシャドウ":
				var cast: Dictionary = _nest(SHADOW, current)
				_passes.append({"index": i, "role": "shadow", "material": cast.material})
				var across: Dictionary = _nest(BLUR, cast.viewport.get_texture())
				_passes.append({"index": i, "role": "spread_x", "material": across.material})
				var down: Dictionary = _nest(BLUR, across.viewport.get_texture())
				_passes.append({"index": i, "role": "spread_y", "material": down.material})
				if bool(layout[i][1]):
					# 影を別オブジェクトとして、後の効果をかけずに最後に下へ敷く。
					deferred.append(down.viewport.get_texture())
				else:
					var under: Dictionary = _nest(UNDER, current)
					under.material.set_shader_parameter("under", down.viewport.get_texture())
					current = under.viewport.get_texture()
	for shadow: Texture2D in deferred:
		var under: Dictionary = _nest(UNDER, current)
		under.material.set_shader_parameter("under", shadow)
		current = under.viewport.get_texture()
	root = _outer
	_outer = null
	parent.add_child(root)
	output = current


func _apply(items: Array, basis: Transform2D, outline: Dictionary) -> Array:
	var values := []
	var scale := sqrt(absf(basis.determinant()))
	var flat := Transform2D(basis.x, basis.y, Vector2.ZERO)
	for pass_info: Dictionary in _passes:
		var material: ShaderMaterial = pass_info.material
		var row := []
		if pass_info.role == "outline":
			row = [outline.radius, outline.color]
			material.set_shader_parameter("outline_radius_y", outline.radius)
			material.set_shader_parameter("outline_color", outline.color)
			values.append(row)
			continue
		var item: Dictionary = items[pass_info.index]
		match String(pass_info.role):
			"color":
				row = [number(item, "filter_00_01"), number(item, "filter_00_02"), number(item, "filter_00_03"),
					number(item, "filter_00_04"), number(item, "filter_00_05"), number(item, "filter_00_06"),
					bool(option(item, "飽和する")), maxi(COLOR_SPACES.find(String(option(item, "色空間"))), 0)]
				for k in 6:
					material.set_shader_parameter(["brightness", "contrast", "gamma", "hue", "luminance", "saturation"][k], row[k])
				material.set_shader_parameter("clamp_steps", row[6])
				material.set_shader_parameter("space", row[7])
			"edge_x", "edge_y", "edge_soft_x", "edge_soft_y":
				var radius := number(item, "effect_23_01") * scale
				if String(pass_info.role).begins_with("edge_soft_"):
					radius *= number(item, "effect_23_02") / 100.0
				row = [radius]
				material.set_shader_parameter("direction", Vector2.RIGHT if String(pass_info.role).ends_with("_x") else Vector2.DOWN)
				material.set_shader_parameter("radius", radius)
			"edge_ink":
				var ink := color_of(option(item, "縁色"), Color.WHITE)
				row = [ink]
				material.set_shader_parameter("outline_color", ink)
			"shadow":
				var offset := flat * Vector2(number(item, "effect_25_01"), number(item, "effect_25_02"))
				var shade := color_of(option(item, "影色"))
				row = [offset, shade, number(item, "effect_25_03") / 100.0]
				material.set_shader_parameter("offset", offset)
				material.set_shader_parameter("shadow_color", Vector3(shade.r, shade.g, shade.b))
				material.set_shader_parameter("density", row[2])
			"spread_x", "spread_y":
				var radius := number(item, "effect_25_04") * scale
				row = [radius]
				material.set_shader_parameter("direction", Vector2.RIGHT if pass_info.role == "spread_x" else Vector2.DOWN)
				material.set_shader_parameter("radius", radius)
		values.append(row)
	return values


# 新しい段を作り、いまの一番外（無ければ元の面）を中へ入れる。読む絵は read。
func _nest(shader: Shader, read: Texture2D) -> Dictionary:
	var size := _source.size as Vector2i
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var inner: Node = _outer if _outer != null else _source
	if inner.get_parent() != null:
		inner.get_parent().remove_child(inner)
	viewport.add_child(inner)
	var rect := TextureRect.new()
	rect.texture = read
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.size = Vector2(size)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = shader
	rect.material = material
	viewport.add_child(rect)
	_viewports.append(viewport)
	_outer = viewport
	return {"viewport": viewport, "material": material}
