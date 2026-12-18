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
const CLIP := preload("res://shaders/cutscene_object_filter_clip.gdshader")
const BORDER := preload("res://shaders/cutscene_object_filter_border.gdshader")
const STREAK := preload("res://shaders/cutscene_object_filter_streak.gdshader")
const LENS := preload("res://shaders/cutscene_object_filter_lens.gdshader")
const BRIGHT := preload("res://shaders/cutscene_object_filter_bright.gdshader")
const LIGHT := preload("res://shaders/cutscene_object_filter_light.gdshader")
const GLOW := preload("res://shaders/cutscene_object_filter_glow.gdshader")
const LAMP := preload("res://shaders/cutscene_object_filter_lamp.gdshader")
const SHARP := preload("res://shaders/cutscene_object_filter_sharp.gdshader")
const STROKE_X := preload("res://shaders/cutscene_object_filter_stroke_x.gdshader")
const STROKE := preload("res://shaders/cutscene_object_filter_stroke.gdshader")
# 1段で済む、形や画素の並びを変える効果。値は _shape で決める。
const SHAPED := {
	"反転": preload("res://shaders/cutscene_object_filter_flip.gdshader"),
	"クリッピング": preload("res://shaders/cutscene_object_filter_cut.gdshader"),
	"斜めクリッピング": preload("res://shaders/cutscene_object_filter_cut.gdshader"),
	"扇クリッピング": preload("res://shaders/cutscene_object_filter_cut.gdshader"),
	"モザイク": preload("res://shaders/cutscene_object_filter_mosaic.gdshader"),
	"ノイズ除去": preload("res://shaders/cutscene_object_filter_denoise.gdshader"),
	"エッジ抽出": preload("res://shaders/cutscene_object_filter_edge.gdshader"),
	"色ずれ": preload("res://shaders/cutscene_object_filter_shift.gdshader"),
	"凸エッジ": preload("res://shaders/cutscene_object_filter_bevel.gdshader"),
}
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
	"カラーキー", "ルミナンスキー", "グラデーションマップ", "グラデーション",
	"ぼかし", "境界ぼかし", "方向ブラー", "放射ブラー", "レンズブラー", "拡散光", "発光", "グロー", "閃光", "ライト",
	"反転", "クリッピング", "斜めクリッピング", "扇クリッピング", "モザイク", "シャープ", "ノイズ除去", "エッジ抽出", "色ずれ",
	"凸エッジ", "縁取り"]
const SHIFT_KINDS := ["赤緑A", "赤青A", "緑青A", "赤緑B", "赤青B", "緑青B", "スペクトル"]
const COLOR_SPACES := ["YUV", "OKLAB"]
const INTERPOLATIONS := ["RGB", "OKLAB", "OKLCH", "OKLCH(+)", "OKLCH(-)"]
const GRADIENT_SHAPES := ["線形", "円形", "円錐形", "矩形", "凸形"]
const GRADIENT_BLENDS := ["通常", "加算", "減算", "乗算", "スクリーン", "オーバーレイ", "比較(明)", "比較(暗)", "陰影", "明暗",
	"差分", "輝度"]
const LENS_SHAPES := ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート", "背景"]
const GLOW_SHAPES := ["クロス(4本)", "クロス(6本)", "クロス(8本)", "クロス(10本)", "クロス(12本)", "ライン"]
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
# 物の元の範囲（物の画素、元の絵の中心が原点）。分からなければ大きさ 0。
var _rect := Rect2()
# 今の段の効果をかける前の物の範囲。_apply が段ごとに入れ替える。
var _rect_now := Rect2()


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
			and item.enabled and str(item.get("filter_name")) in SUPPORTED)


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
	if text is Color:
		return text
	var hex := str(text).trim_prefix("#")
	if hex.is_empty():
		return Color(1, 1, 1, 0)
	return color_of(hex, Color(1, 1, 1, 0))


static func _choice(item: Dictionary, key: String, choices: Array) -> int:
	return maxi(choices.find(String(option(item, key))), 0)


# 段の並び（種類と「別オブジェクトで描画」だけ）。値だけが変わったときは作り直さない。
static func layout_of(items: Array) -> Array:
	var layout := []
	for item: Dictionary in items:
		var title := String(item.filter_name)
		var shape: Variant = false
		match title:
			"ドロップシャドウ":
				shape = bool(option(item, "影を別オブジェクトで描画"))
			"境界ぼかし":
				shape = bool(option(item, "透明度の境界をぼかす"))
		var fixed: Variant = option(item, "サイズ固定")
		layout.append([title, shape, fixed is bool and fixed])
	return layout


# source（描画面か、その外側の縁取りの子画面）を入れ子にし、効果をかけた絵を output に出す。
# 作り直したときは真。parent は一番外の子画面を置く所、home は外すときに source を戻す所。
# outline は縁取り {"surface", "alpha", "radius", "color"}。あれば先に縁取りを付けた絵へ効果をかける。
func sync(parent: Node, source: SubViewport, home: Node, items: Array, basis: Transform2D, outline := {},
		loader := Callable(), half_size := Vector2.ZERO) -> bool:
	_loader = loader
	_rect = Rect2(-half_size, half_size * 2.0)
	var layout := layout_of(items)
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
		if SHAPED.has(title):
			var shaped: Dictionary = _nest(SHAPED[title], current)
			_passes.append({"index": i, "role": "shape", "material": shaped.material})
			current = shaped.viewport.get_texture()
			continue
		if title in ["ぼかし", "境界ぼかし", "方向ブラー", "放射ブラー", "レンズブラー", "拡散光", "発光", "グロー", "閃光", "ライト",
				"シャープ", "縁取り"]:
			current = _build_spread(i, title, current, layout[i])
			continue
		match title:
			"色調補正":
				var step: Dictionary = _nest(COLOR, current)
				_passes.append({"index": i, "role": "color", "material": step.material})
				current = step.viewport.get_texture()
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
	var rects := _rects(items)
	for pass_info: Dictionary in _passes:
		var material: ShaderMaterial = pass_info.material
		_rect_now = rects[maxi(int(pass_info.index), 0)]
		var row := []
		if pass_info.role == "outline":
			row = [outline.radius, outline.color]
			material.set_shader_parameter("outline_radius_y", outline.radius)
			material.set_shader_parameter("outline_color", outline.color)
			values.append(row)
			continue
		var item: Dictionary = items[pass_info.index]
		if pass_info.role != "color" and pass_info.role != "shadow" and not String(pass_info.role).begins_with("spread"):
			var parameters := {}
			match String(pass_info.role):
				"simple":
					parameters = _simple(item, basis)
				"shape":
					parameters = _shape(item, basis)
				_:
					parameters = _spread(pass_info.role, item, basis)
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


# ぼかしと光の効果の段を作る。最後の絵を返す。
func _build_spread(i: int, title: String, current: Texture2D, shape: Array) -> Texture2D:
	var add := func(shader: Shader, read: Texture2D, role: String, extra := {}) -> Dictionary:
		var step: Dictionary = _nest(shader, read)
		for key: String in extra:
			step.material.set_shader_parameter(key, extra[key])
		_passes.append({"index": i, "role": role, "material": step.material})
		return step
	var base := current
	match title:
		"ぼかし":
			current = add.call(BLUR, current, "blur_x").viewport.get_texture()
			current = add.call(BLUR, current, "blur_y").viewport.get_texture()
		"境界ぼかし":
			var blurred: Texture2D = null
			if bool(shape[1]):
				blurred = add.call(BLUR, current, "blur_x").viewport.get_texture()
				blurred = add.call(BLUR, blurred, "blur_y").viewport.get_texture()
			current = add.call(BORDER, current, "border", {"blurred": blurred}).viewport.get_texture()
		"方向ブラー", "放射ブラー":
			current = add.call(STREAK, current, "streak").viewport.get_texture()
		"レンズブラー":
			current = add.call(LENS, current, "lens").viewport.get_texture()
		"シャープ":
			var smooth: Texture2D = add.call(BLUR, current, "blur_x").viewport.get_texture()
			smooth = add.call(BLUR, smooth, "blur_y").viewport.get_texture()
			current = add.call(SHARP, base, "sharp", {"blurred": smooth}).viewport.get_texture()
		"縁取り":
			var reach: Texture2D = add.call(STROKE_X, current, "stroke_x").viewport.get_texture()
			current = add.call(STROKE, base, "stroke", {"distance": reach}).viewport.get_texture()
		"拡散光", "ライト":
			var soft: Texture2D = add.call(BLUR, current, "blur_x").viewport.get_texture()
			soft = add.call(BLUR, soft, "blur_y").viewport.get_texture()
			if title == "ライト":
				current = add.call(LAMP, base, "lamp", {"blurred": soft}).viewport.get_texture()
			else:
				current = add.call(LIGHT, base, "light", {"glow": soft}).viewport.get_texture()
		"発光", "グロー", "閃光":
			var glow: Texture2D = add.call(BRIGHT, current, "bright").viewport.get_texture()
			if title == "グロー":
				glow = add.call(GLOW, glow, "glow").viewport.get_texture()
			if title == "閃光":
				glow = add.call(STREAK, glow, "streak").viewport.get_texture()
			else:
				glow = add.call(BLUR, glow, "blur_x").viewport.get_texture()
				glow = add.call(BLUR, glow, "blur_y").viewport.get_texture()
			current = add.call(LIGHT, base, "light", {"glow": glow}).viewport.get_texture()
	if bool(shape[2]):
		current = add.call(CLIP, current, "clip").viewport.get_texture()
	return current


# 描画面と物の画素の行き来（object_space の include の値）。
func _space(basis: Transform2D) -> Dictionary:
	var inverse := basis.affine_inverse()
	return {"to_object_x": inverse.x, "to_object_y": inverse.y, "to_object_origin": inverse.origin,
		"from_object_x": basis.x, "from_object_y": basis.y, "from_object_origin": basis.origin,
		"rect_min": _rect_now.position, "rect_max": _rect_now.end}


# ぼかしと光の効果の段ごとの値。
func _spread(role: String, item: Dictionary, basis: Transform2D) -> Dictionary:
	var title := String(item.filter_name)
	var n := func(key: String) -> float: return number(item, key)
	var flat := Transform2D(basis.x, basis.y, Vector2.ZERO)
	var scale := sqrt(absf(basis.determinant()))
	# 縦横比（−100〜100）：正で縦を、負で横を短くする。
	var aspect_reach := func(r: float, aspect: float) -> Vector2:
		return Vector2(r * (1.0 + minf(aspect, 0.0) / 100.0), r * (1.0 - maxf(aspect, 0.0) / 100.0))
	var spread := 0.0
	var reach := Vector2.ZERO
	match title:
		"ぼかし":
			reach = aspect_reach.call(n.call("filter_11_01"), n.call("filter_11_02"))
		"境界ぼかし":
			reach = aspect_reach.call(n.call("effect_16_01"), n.call("effect_16_02"))
		"拡散光":
			spread = n.call("filter_19_02")
		"発光":
			spread = n.call("filter_17_02")
		"グロー":
			spread = n.call("filter_16_06")
		"ライト":
			spread = n.call("effect_21_02")
		"シャープ":
			spread = n.call("filter_27_02")
	if reach == Vector2.ZERO:
		reach = Vector2(spread, spread)
	var light_color := color_or_clear(option(item, "光色"))
	match role:
		"blur_x", "blur_y":
			var axis: Vector2 = flat.x if role == "blur_x" else flat.y
			var r: float = reach.x if role == "blur_x" else reach.y
			return {"direction": axis.normalized() if axis.length() > 0.0 else Vector2.RIGHT, "radius": r * axis.length(),
				"light": n.call("filter_11_03") if title == "ぼかし" else 0.0}
		"border":
			var parameters := _space(basis)
			parameters.merge({"mode": 1 if bool(option(item, "透明度の境界をぼかす")) else 0, "reach": reach})
			return parameters
		"streak":
			var parameters := _space(basis)
			if title == "方向ブラー":
				var a := deg_to_rad(n.call("filter_14_02"))
				parameters.merge({"mode": 0, "reach": flat * (Vector2(sin(a), -cos(a)) * n.call("filter_14_01")),
					"one_side": bool(option(item, "片方向のみ")), "bound": bool(option(item, "画像の領域外を境界色とする"))})
			elif title == "放射ブラー":
				parameters.merge({"mode": 1, "center": basis * Vector2(n.call("filter_13_02"), n.call("filter_13_03")),
					"amount": n.call("filter_13_01") / 100.0, "bound": false})
			else:
				parameters.merge({"mode": 1, "center": basis * Vector2(n.call("filter_18_02"), n.call("filter_18_03")),
					"amount": 1.0, "bound": false})
			return parameters
		"lens":
			return {"radius": n.call("filter_12_01") * scale, "light": n.call("filter_12_02"),
				"shape": _choice(item, "形状", LENS_SHAPES)}
		"bright":
			var threshold := 0.0
			if title == "発光":
				threshold = n.call("filter_17_03") / 100.0
			elif title == "グロー":
				threshold = n.call("filter_16_04") / 100.0
			return {"threshold": threshold, "tint": light_color}
		"glow":
			var lines: int = [2, 3, 4, 5, 6, 1][_choice(item, "形状", GLOW_SHAPES)]
			return {"lines": lines, "angle": n.call("filter_16_03"), "length_px": n.call("filter_16_02") * scale,
				"ratio": n.call("filter_16_05"), "turn": rad_to_deg(flat.get_rotation())}
		"light":
			var strength := 1.0
			var mode := 0
			match title:
				"拡散光":
					strength = n.call("filter_19_01") / 100.0
					mode = 1
				"発光":
					strength = n.call("filter_17_01") / 100.0
				"グロー":
					strength = n.call("filter_16_01") / 100.0
					mode = 2 if bool(option(item, "光成分のみ")) else 0
				"閃光":
					strength = n.call("filter_18_01") / 100.0 * 2.0
					mode = 3 if String(option(item, "合成モード")) == "後方に合成" else 0
			return {"strength": strength, "mode": mode}
		"lamp":
			var lamp := color_of(option(item, "色"), Color.WHITE)
			return {"strength": n.call("effect_21_01") / 100.0, "ratio": n.call("effect_21_03"),
				"backlight": bool(option(item, "逆光")), "lamp": Vector3(lamp.r, lamp.g, lamp.b)}
		"clip":
			return _space(basis)
		"sharp":
			return {"strength": n.call("filter_27_01") / 100.0}
		"stroke_x":
			return {"radius": n.call("effect_23_01") * scale}
		"stroke":
			var parameters := _space(basis)
			var rim := color_of(option(item, "縁色"))
			var pattern := _image(option(item, "パターン画像"))
			parameters.merge({"radius": n.call("effect_23_01") * scale,
				"soft": n.call("effect_23_01") * n.call("effect_23_02") / 100.0 * scale,
				"tint": Vector3(rim.r, rim.g, rim.b), "use_pattern": pattern != null, "pattern": pattern,
				"pattern_size": pattern.get_size() if pattern != null else Vector2.ONE})
			return parameters
	return {}


# 形や画素の並びを変える1段の効果の値。
func _shape(item: Dictionary, basis: Transform2D) -> Dictionary:
	var n := func(key: String) -> float: return number(item, key)
	var flat := Transform2D(basis.x, basis.y, Vector2.ZERO)
	var scale := sqrt(absf(basis.determinant()))
	var parameters := _space(basis)
	match String(item.filter_name):
		"反転":
			parameters.merge({"flip_x": bool(option(item, "左右反転")), "flip_y": bool(option(item, "上下反転")),
				"invert_luma": bool(option(item, "輝度反転")), "invert_hue": bool(option(item, "色相反転")),
				"invert_alpha": bool(option(item, "透明度反転"))})
		"クリッピング":
			var cut := _clip_edges(item)
			var kept := Rect2(_rect_now.position + Vector2(cut.z, cut.x), _rect_now.size - Vector2(cut.z + cut.w, cut.x + cut.y))
			parameters.merge({"mode": 0, "keep_min": kept.position, "keep_max": kept.end, "shift": _clip_shift(item)})
		"斜めクリッピング":
			parameters.merge({"mode": 1, "center": Vector2(n.call("filter_08_01"), n.call("filter_08_02")) + _rect_now.get_center(),
				"angle": n.call("filter_08_04"), "soft": n.call("filter_08_05"), "width": n.call("filter_08_06")})
		"扇クリッピング":
			var span: float = n.call("filter_09_05")
			var start: float = n.call("filter_09_04")
			if bool(option(item, "基準角を中央にする")):
				start -= span / 2.0
			parameters.merge({"mode": 2, "center": Vector2(n.call("filter_09_01"), n.call("filter_09_02")) + _rect_now.get_center(),
				"start": start, "span": span, "soft": n.call("filter_09_06")})
		"モザイク":
			parameters.merge({"size": n.call("filter_31_01"), "tile": bool(option(item, "タイル風"))})
		"ノイズ除去":
			return {"strength": n.call("filter_28_01") / 100.0, "range": n.call("filter_28_02") * scale,
				"threshold": n.call("filter_28_03") / 255.0 * 4.0}
		"エッジ抽出":
			var ink := color_of(option(item, "色"), Color.WHITE)
			return {"strength": n.call("filter_21_01") / 100.0 * 4.0, "threshold": n.call("filter_21_02") / 100.0,
				"tint": Vector3(ink.r, ink.g, ink.b), "luma_edge": bool(option(item, "輝度エッジを抽出")),
				"alpha_edge": bool(option(item, "透明度エッジを抽出")), "stride": maxf(scale, 1.0)}
		"色ずれ":
			var a := deg_to_rad(n.call("filter_20_02"))
			return {"offset": flat * (Vector2(sin(a), -cos(a)) * n.call("filter_20_01") * 0.5),
				"kind": _choice(item, "色ずれの種類", SHIFT_KINDS), "strength": n.call("filter_20_03") / 100.0}
		"凸エッジ":
			var a := deg_to_rad(n.call("effect_26_03"))
			var toward := flat * Vector2(sin(a), -cos(a))
			return {"width": n.call("effect_26_01") * scale, "height": n.call("effect_26_02"),
				"light": toward.normalized() if toward.length() > 0.0 else Vector2.UP}
	return parameters


# クリッピングの上・下・左・右（物の画素）。
static func _clip_edges(item: Dictionary) -> Vector4:
	return Vector4(maxf(number(item, "filter_07_01"), 0.0), maxf(number(item, "filter_07_02"), 0.0),
		maxf(number(item, "filter_07_03"), 0.0), maxf(number(item, "filter_07_04"), 0.0))


# 「中心の位置を変更」なら、残った部分の中心が元の中心へ来るように絵が動く。外していれば絵はその場に残る。
static func _clip_shift(item: Dictionary) -> Vector2:
	if not bool(option(item, "中心の位置を変更")):
		return Vector2.ZERO
	var cut := _clip_edges(item)
	return Vector2(cut.w - cut.z, cut.y - cut.x) * 0.5


# 効果ごとに、その効果をかける前の物の範囲。最後にすべてをかけた後の範囲も足す。
# ぼかしや光は広がった分だけ範囲が大きくなり（サイズ固定なら元のまま）、クリッピングは小さくなる。
func _rects(items: Array) -> Array:
	var rects := []
	var rect := _rect
	for item: Dictionary in items:
		rects.append(rect)
		if not rect.has_area():
			continue
		var n := func(key: String) -> float: return number(item, key)
		var fixed: Variant = option(item, "サイズ固定")
		var grow := Vector2.ZERO
		match String(item.filter_name):
			"ぼかし":
				var r: float = n.call("filter_11_01")
				var aspect: float = n.call("filter_11_02")
				grow = Vector2(r * (1.0 + minf(aspect, 0.0) / 100.0), r * (1.0 - maxf(aspect, 0.0) / 100.0))
			"方向ブラー":
				var a := deg_to_rad(n.call("filter_14_02"))
				grow = (Vector2(sin(a), -cos(a)) * n.call("filter_14_01")).abs()
			"レンズブラー":
				grow = Vector2.ONE * n.call("filter_12_01")
			"拡散光":
				grow = Vector2.ONE * n.call("filter_19_02")
			"発光":
				grow = Vector2.ONE * n.call("filter_17_02")
			"グロー":
				grow = Vector2.ONE * maxf(n.call("filter_16_02"), n.call("filter_16_06"))
			"縁取り":
				grow = Vector2.ONE * n.call("effect_23_01")
			"ドロップシャドウ":
				if not bool(option(item, "影を別オブジェクトで描画")):
					var shadow := rect.grow(n.call("effect_25_04"))
					shadow.position += Vector2(n.call("effect_25_01"), n.call("effect_25_02"))
					rect = rect.merge(shadow)
			"クリッピング":
				var cut := _clip_edges(item)
				rect = Rect2(rect.position + Vector2(cut.z, cut.x), rect.size - Vector2(cut.z + cut.w, cut.x + cut.y))
				if rect.size.x <= 0.0 or rect.size.y <= 0.0:
					rect = Rect2(rect.position, Vector2.ZERO)
				rect.position += _clip_shift(item)
		if not (fixed is bool and fixed):
			rect = rect.grow_individual(grow.x, grow.y, grow.x, grow.y)
	rects.append(rect)
	return rects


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
