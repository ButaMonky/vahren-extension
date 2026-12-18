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
# 1段で済む、画素ごとの色の効果。
const SIMPLE := {
	"単色化": preload("res://shaders/cutscene_object_filter_mono.gdshader"),
	"拡張色設定": preload("res://shaders/cutscene_object_filter_fill.gdshader"),
	"拡張色調補正": preload("res://shaders/cutscene_object_filter_grade.gdshader"),
	"特定色域変換": preload("res://shaders/cutscene_object_filter_hue_key.gdshader"),
	"クロマキー": preload("res://shaders/cutscene_object_filter_hue_key.gdshader"),
	"カラーキー": preload("res://shaders/cutscene_object_filter_color_key.gdshader"),
	"ルミナンスキー": preload("res://shaders/cutscene_object_filter_luma_key.gdshader"),
	"グラデーションマップ": preload("res://shaders/cutscene_object_filter_gradient_map.gdshader"),
	"グラデーション": preload("res://shaders/cutscene_object_filter_gradient.gdshader"),
}

# 描画できるフィルタ効果の名前。ここに無いものは今は絵を変えない（順番は保つ）。
const SUPPORTED := ["色調補正", "ドロップシャドウ", "単色化", "拡張色設定", "拡張色調補正", "特定色域変換", "クロマキー",
	"カラーキー", "ルミナンスキー", "グラデーションマップ", "グラデーション", "縁取り"]
# 通常文字には今回確認する2種だけ。画像・図形の空間色効果とは分ける。
const TEXT_SUPPORTED := ["色調補正", "縁取り"]
const COLOR_SPACES := ["YUV", "OKLAB"]
const INTERPOLATIONS := ["RGB", "OKLAB", "OKLCH", "OKLCH(+)", "OKLCH(-)"]
const GRADIENT_SHAPES := ["線形", "円形", "円錐形", "矩形", "凸形"]
const GRADIENT_BLENDS := ["通常", "加算", "減算", "乗算", "スクリーン", "オーバーレイ", "比較(明)", "比較(暗)", "陰影", "明暗",
	"差分", "輝度"]
const LUMA_KEY_MODES := ["暗い部分を透過", "明るい部分を透過", "基準部分を透過", "基準部分を透過(補間無し)", "明暗部分を透過",
	"明暗部分を透過(補間無し)"]

var root: SubViewport
var output: Texture2D
var _source: Node
var _source_home: Node
var _layout: Array = []
var _passes: Array[Dictionary] = []
var _viewports: Array[SubViewport] = []
var _values: Array = []
var _outer: SubViewport
# パターン画像などの絵を読む（Callable(path) -> Texture2D）。
var _loader: Callable


# 物の帯に付いた、有効で描画できるフィルタ効果（上から順）。
static func effects(frame: Dictionary, allowed: Array = SUPPORTED) -> Array:
	var track: Variant = frame.get("track", {})
	if not track is Dictionary:
		return []
	var items: Variant = track.get("attached_effects", [])
	if not items is Array:
		return []
	return items.filter(func(item: Variant) -> bool:
		return item is Dictionary and str(item.get("kind")) == Filters.EFFECT and typeof(item.get("enabled")) == TYPE_BOOL \
			and item.enabled and str(item.get("filter_name")) in allowed and _draws(item))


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


# 空なら透明（AviUtl2 で色を指定しない状態）。
static func color_or_clear(text: Variant) -> Color:
	var hex := String(text).trim_prefix("#")
	if hex.is_empty():
		return Color(1, 1, 1, 0)
	return color_of(hex, Color(1, 1, 1, 0))


static func _choice(item: Dictionary, key: String, choices: Array) -> int:
	return maxi(choices.find(String(option(item, key))), 0)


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
# 作り直したときは真。parent は一番外の子画面を置く所、home は外すときに source を戻す所。
# outline は縁取り {"surface", "alpha", "radius", "color"}。あれば先に縁取りを付けた絵へ効果をかける。
func sync(parent: Node, source: SubViewport, home: Node, items: Array, basis: Transform2D, outline := {},
		loader := Callable()) -> bool:
	_loader = loader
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
	if rebuilt or values != _values:
		_values = values
		arm()
	return rebuilt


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
		var title := String(item.filter_name)
		if SIMPLE.has(title):
			var simple: Dictionary = _nest(SIMPLE[title], current)
			_passes.append({"index": i, "role": "simple", "material": simple.material})
			current = simple.viewport.get_texture()
			continue
		match title:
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
		if pass_info.role == "simple":
			var parameters := _simple(item, basis)
			for key: String in parameters:
				material.set_shader_parameter(key, parameters[key])
			values.append(parameters)
			continue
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


# 1段の色の効果の値。
func _simple(item: Dictionary, basis: Transform2D) -> Dictionary:
	var n := func(key: String) -> float: return number(item, key)
	match String(item.filter_name):
		"単色化":
			var tint := color_of(option(item, "色"), Color.WHITE)
			return {"strength": n.call("filter_03_01"), "tint": Vector3(tint.r, tint.g, tint.b),
				"keep_luma": bool(option(item, "輝度を保持する"))}
		"拡張色設定":
			return {"fill": Vector3(n.call("filter_06_01"), n.call("filter_06_02"), n.call("filter_06_03")) / 255.0}
		"拡張色調補正":
			var four := func(first: int) -> Vector4:
				return Vector4(n.call("filter_04_%02d" % first), n.call("filter_04_%02d" % (first + 1)),
					n.call("filter_04_%02d" % (first + 2)), n.call("filter_04_%02d" % (first + 3)))
			return {"luma_grade": four.call(1), "saturation_grade": four.call(5), "hue_offset": n.call("filter_04_09"),
				"red_grade": four.call(10), "green_grade": four.call(14), "blue_grade": four.call(18),
				"clamp_steps": bool(option(item, "飽和する")), "space": _choice(item, "色空間", COLOR_SPACES)}
		"特定色域変換", "クロマキー":
			var chroma: bool = String(item.filter_name) == "クロマキー"
			var prefix := "effect_27_" if chroma else "filter_05_"
			var key_text: Variant = option(item, "基準色" if chroma else "変換前の色")
			var key := color_of(key_text, Color.BLACK)
			var target := color_of(option(item, "変換後の色"), Color.WHITE) if not chroma else Color.WHITE
			# 基準の色が空のときは何も選ばない。
			var empty := String(key_text).strip_edges().is_empty()
			return {"mode": 1 if chroma else 0, "key_color": Vector3(key.r, key.g, key.b),
				"target_color": Vector3(target.r, target.g, target.b),
				"hue_range": -1.0 if empty else n.call(prefix + "01"), "saturation_range": -1.0 if empty else n.call(prefix + "02"),
				"edge": n.call(prefix + "03"), "color_fix": bool(option(item, "色彩補正")),
				"alpha_fix": chroma and bool(option(item, "透過補正"))}
		"カラーキー":
			var key_text: Variant = option(item, "基準色")
			var key := color_of(key_text, Color.BLACK)
			var empty := String(key_text).strip_edges().is_empty()
			return {"key_color": Vector3(key.r, key.g, key.b), "luma_range": -1.0 if empty else n.call("effect_29_01"),
				"chroma_range": -1.0 if empty else n.call("effect_29_02"), "edge": 0.0 if empty else n.call("effect_29_03")}
		"ルミナンスキー":
			return {"mode": _choice(item, "モード", LUMA_KEY_MODES), "reference": n.call("effect_28_01"),
				"range": n.call("effect_28_02")}
		"グラデーションマップ":
			var pattern := _image(option(item, "パターン画像"))
			return {"strength": n.call("filter_02_01"), "phase": n.call("filter_02_02"), "period": n.call("filter_02_03"),
				"interpolation": _choice(item, "色補間", INTERPOLATIONS),
				"dark_color": color_or_clear(option(item, "暗部色")), "light_color": color_or_clear(option(item, "明部色")),
				"use_pattern": pattern != null, "pattern": pattern, "loop": bool(option(item, "マップのループ"))}
		"グラデーション":
			var pattern := _image(option(item, "パターン画像"))
			var inverse := basis.affine_inverse()
			return {"strength": n.call("filter_01_01"), "center": Vector2(n.call("filter_01_02"), n.call("filter_01_03")),
				"angle": n.call("filter_01_05"), "width": n.call("filter_01_06"),
				"blend_mode": _choice(item, "合成モード", GRADIENT_BLENDS), "shape": _choice(item, "形状", GRADIENT_SHAPES),
				"interpolation": _choice(item, "色補間", INTERPOLATIONS),
				"start_color": color_or_clear(option(item, "開始色")), "end_color": color_or_clear(option(item, "終了色")),
				"use_pattern": pattern != null, "pattern": pattern,
				"to_object_x": inverse.x, "to_object_y": inverse.y, "to_object_origin": inverse.origin}
	return {}


func _image(path: Variant) -> Texture2D:
	var text := String(path).strip_edges() if path is String else ""
	if text.is_empty() or not _loader.is_valid():
		return null
	return _loader.call(text) as Texture2D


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
