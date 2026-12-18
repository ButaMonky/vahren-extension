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
const GENERATE := preload("res://shaders/cutscene_filter_generate.gdshader")
const WARP := preload("res://shaders/cutscene_filter_warp.gdshader")
const LIGHT := preload("res://shaders/cutscene_filter_light.gdshader")
const DISPLACE := preload("res://shaders/cutscene_filter_displace.gdshader")
const SHAPE := preload("res://shaders/cutscene_filter_shape.gdshader")
const KEY := preload("res://shaders/cutscene_filter_key.gdshader")
const LONG_SHADOW := preload("res://shaders/cutscene_filter_long_shadow.gdshader")
const HALFTONE := preload("res://shaders/cutscene_filter_halftone.gdshader")
const PUFFY := preload("res://shaders/cutscene_filter_puffy.gdshader")
const PIXELATE := preload("res://shaders/cutscene_filter_pixelate.gdshader")
const Palette := preload("res://scripts/strategy/pixel_palette.gd")

const MAX_FILTERS := 16
const MAX_PADDING := 512
# ロングシャドウがあるときだけ、余白をここまで広げてよい（長い影が切れないように）。
const MAX_LONG_PADDING := 1200

# 種類ごとの項目と既定値（AviUtl の呼び名は言葉の表で引く。ここは保存の名前）。
const TYPES := {
	"blur": {"range": 10.0, "aspect": 0.0},
	"color_correct": {"brightness": 100.0, "contrast": 100.0, "hue": 0.0, "luminance": 100.0, "saturation": 100.0},
	"monochrome": {"color": "#ffffffff", "strength": 100.0, "keep_luminance": true},
	"glow": {"strength": 40.0, "range": 30.0, "threshold": 40.0, "color": ""},
	"border": {"size": 3.0, "blur": 10.0, "color": "#000000ff"},
	"shadow": {"x": 20.0, "y": 20.0, "density": 60.0, "diffusion": 10.0, "color": "#000000ff", "shadow_only": false},
	# ここから第2段（#898）：手順で作るテクスチャ。
	"fill": {"color": "#ffffffff", "keep_alpha": false, "behind": false},
	"linear_wipe": {"completion": 0.0, "angle": 0.0, "feather": 0.0},
	"noise": {"size": 64.0, "contrast": 100.0, "brightness": 0.0, "seed": 0.0, "evolution": 0.0, "speed": 0.0, "complexity": 4.0, "multiply": false},
	"turbulent_displace": {"amount": 20.0, "size": 32.0, "seed": 0.0, "evolution": 0.0, "speed": 0.0, "complexity": 2.0},
	"wave_warp": {"wave": "sine", "height": 10.0, "width": 40.0, "angle": 90.0, "phase": 0.0, "speed": 0.0, "seed": 0.0},
	"polar": {"mode": "rect_to_polar", "interpolation": 100.0},
	"directional_blur": {"angle": 0.0, "length": 20.0},
	"radial_blur": {"amount": 50.0, "center_x": 50.0, "center_y": 50.0, "fading": true},
	"levels": {"input_black": 0.0, "input_white": 255.0, "gamma": 1.0, "output_black": 0.0, "output_white": 255.0, "alpha": false},
	"luma_key": {"level": 50.0, "softness": 10.0, "invert": false},
	"colorize": {"dark": "#000000ff", "mid": "#808080ff", "bright": "#ffffffff", "use_alpha": false},
	"matte": {"mode": "luma", "invert": false, "filters": []},
	# ここから第3段（#901）：生成する光。位置・長さ・太さは「短い辺の半分」に対する %。
	"radial_streaks": {"count": 120.0, "center_x": 50.0, "center_y": 50.0, "inner": 10.0, "length_min": 30.0, "length_max": 100.0,
		"width": 50.0, "speed": 0.0, "variance": 60.0, "color_a": "#ffffffff", "color_b": "#ffffffff", "intensity": 100.0, "seed": 0.0, "light_only": false},
	"light_rays": {"rays": 8.0, "center_x": 50.0, "center_y": 50.0, "length": 60.0, "width": 1.0, "jitter": 30.0, "rotation": 0.0,
		"core": 6.0, "color": "#ffffffff", "core_color": "#ffffffff", "intensity": 100.0, "seed": 0.0, "light_only": false},
	"lens_flare": {"center_x": 30.0, "center_y": 30.0, "rays": 12.0, "ray_length": 40.0, "ray_width": 0.6, "jitter": 40.0, "rotation": 0.0,
		"core": 5.0, "streak": 80.0, "ghosts": 6.0, "ghost_size": 8.0, "halo_radius": 35.0, "halo_width": 4.0, "sparkles": 16.0,
		"color": "#ffd9a0ff", "streak_color": "#9fc8ffff", "intensity": 100.0, "seed": 0.0, "light_only": false},
	# ここから #868：ずらし。半径・太さ・強さは元の絵の px。
	"shockwave": {"center_x": 50.0, "center_y": 50.0, "radius": 120.0, "width": 40.0, "strength": 20.0, "blur": 50.0,
		"chroma": 0.0, "brightness": 0.0, "falloff": 0.0},
	"displacement_map": {"mode": "gradient", "amount_x": 20.0, "amount_y": 20.0, "filters": []},
	# ここから第4段（#905）：図形・模様・ざらざらの陰影。図形の大きさは px、位置は %。
	"shape": {"kind": "circle", "center_x": 50.0, "center_y": 50.0, "size": 50.0, "aspect": 100.0, "thickness": 10.0,
		"stroke": false, "line_width": 4.0, "sides": 5.0, "inner_ratio": 50.0, "start_angle": 0.0, "end_angle": 90.0,
		"trim_start": 0.0, "trim_end": 100.0, "rotation": 0.0, "corner": 0.0, "color": "#ffffffff", "opacity": 100.0,
		"copies": 1.0, "copy_rotation": 0.0, "copy_scale": 100.0, "copy_offset_x": 0.0, "copy_offset_y": 0.0, "copy_opacity": 100.0,
		"anchor_x": 50.0, "anchor_y": 50.0},
	"pattern": {"pattern": "stripes", "spacing": 16.0, "width": 50.0, "angle": 45.0, "color": "#000000ff", "opacity": 100.0, "inside_only": true},
	"grain_shade": {"angle": 135.0, "depth": 40.0, "strength": 60.0, "grain": 1.0, "shadow": "#000000ff", "highlight": "#ffffffff",
		"highlight_strength": 0.0, "seed": 0.0},
	# ここから #795 の段：抜き・切り替え・その他。
	"chroma_key": {"color": "#00ff00ff", "similarity": 15.0, "softness": 10.0, "spill": 50.0},
	"color_key": {"color": "#000000ff", "similarity": 5.0, "softness": 2.0},
	"clip": {"top": 0.0, "bottom": 0.0, "left": 0.0, "right": 0.0},
	"wipe": {"kind": "circle", "progress": 0.0, "feather": 0.0, "invert": false, "angle": 0.0, "blinds": 8.0, "center_x": 50.0, "center_y": 50.0},
	"mosaic": {"size": 8.0},
	"vibrate": {"x": 10.0, "y": 10.0, "rate": 30.0, "seed": 0.0},
	"rgb_shift": {"distance": 4.0, "angle": 0.0},
	"invert": {"strength": 100.0},
	"sharpen": {"strength": 50.0},
	# ロングシャドウ。angle は影が伸びる向き（0＝上、90＝右、135＝右下）。放射は光の位置（%）から外へ伸びる。
	# color_end を空にすると最後まで color のまま。fade は先へ行くほど薄くなる度合い、softness は遠い所のぼけ。
	"long_shadow": {"mode": "directional", "angle": 135.0, "length": 300.0, "center_x": 50.0, "center_y": -50.0,
		"color": "#000000ff", "color_end": "", "opacity": 60.0, "fade": 100.0, "softness": 0.0, "shadow_only": false},
	# ハーフトーン。升ごとの値で点の大きさを変える。color を空にすると升の元の色で塗る。back_color を空にすると後ろは透明。
	# source：luma（明るい所ほど大きい。invert で逆）・alpha・linear（from→to の直線）・radial（from を中心に to まで）。
	"halftone": {"shape": "circle", "source": "luma", "spacing": 12.0, "angle": 0.0, "stagger": 0.0, "offset_x": 0.0, "offset_y": 0.0,
		"speed_x": 0.0, "speed_y": 0.0, "min_size": 0.0, "max_size": 100.0, "ring_width": 35.0, "contrast": 1.0, "invert": false,
		"from_x": 50.0, "from_y": 0.0, "to_x": 50.0, "to_y": 100.0, "color": "#000000ff", "back_color": "", "inside_only": true, "over_original": false},
	# ぷっくり（平面の形をふくらませたように見せる）。size はふくらみの幅（px）。光は light_angle（0＝上、315＝左上）から、
	# light_height（0＝真横、90＝真上）の高さで当たる。shade_color を空にすると陰は黒っぽく、色を選ぶとその色の陰になる。
	"puffy": {"size": 20.0, "depth": 100.0, "roundness": 0.0, "light_angle": 315.0, "light_height": 45.0, "ambient": 45.0, "diffuse": 75.0,
		"shade_color": "", "highlight": "#ffffffff", "highlight_strength": 80.0, "shininess": 40.0, "sharpness": 0.0, "rim": 40.0, "round_corners": true},
	# ドット絵化。pixel_size の升ごとに1色。palette：auto（元の絵から colors 色を作る）・プリセット名・custom（custom_colors の一覧）・none（色は減らさない）。
	# outline を空にすると縁取りなし。dither は 0〜100（ベイヤー、dither_size は 4 か 8）。
	"pixelate": {"pixel_size": 4.0, "palette": "auto", "colors": 16.0, "custom_colors": [], "dither": 0.0, "dither_size": 4.0,
		"alpha_threshold": 50.0, "outline": "", "match": "color"},
}

# 文字で選ぶ項目の選択肢。
const CHOICES := {
	"wave_warp.wave": ["sine", "semicircle", "noise"],
	"polar.mode": ["rect_to_polar", "polar_to_rect"],
	"matte.mode": ["luma", "alpha"],
	"displacement_map.mode": ["gradient", "luma"],
	"shape.kind": ["circle", "ring", "sector", "rect", "polygon", "star", "line"],
	"pattern.pattern": ["stripes", "dots", "halftone"],
	"wipe.kind": ["circle", "rect", "clock", "horizontal", "diagonal", "blinds"],
	"long_shadow.mode": ["directional", "radial"],
	"halftone.shape": ["circle", "square", "diamond", "ring", "line"],
	"halftone.source": ["luma", "alpha", "linear", "radial"],
	"pixelate.match": ["color", "brightness"],
	"pixelate.palette": ["auto", "none", "custom", "pico8", "gameboy", "mono", "sepia"],
}

# 数値の範囲（検査用）。
# 種類によって意味が違う項目の範囲（「種類.項目」）。無ければ RANGES を使う。
const TYPE_RANGES := {
	"noise.brightness": [-200.0, 200.0],
	"radial_streaks.width": [1.0, 400.0],
	"light_rays.width": [0.0, 100.0],
	"light_rays.length": [0.0, 400.0],
	"shockwave.width": [1.0, 4000.0],
	"shockwave.brightness": [0.0, 100.0],
	"shockwave.strength": [-1000.0, 1000.0],
	"shape.aspect": [1.0, 1000.0],
	"pattern.width": [0.0, 100.0],
	"invert.strength": [0.0, 100.0],
	"long_shadow.length": [0.0, 4000.0],
	"long_shadow.softness": [0.0, 100.0],
	"halftone.spacing": [2.0, 400.0],
	"halftone.contrast": [0.1, 10.0],
	"puffy.size": [1.0, 200.0],
	"puffy.depth": [0.0, 1000.0],
	"pixelate.colors": [2.0, 64.0],
	"pixelate.dither": [0.0, 100.0],
	"pixelate.alpha_threshold": [0.0, 100.0],
}

const RANGES := {
	"range": [0.0, 500.0], "aspect": [-100.0, 100.0],
	"brightness": [0.0, 200.0], "contrast": [0.0, 1000.0], "hue": [-360.0, 360.0], "luminance": [0.0, 200.0], "saturation": [0.0, 200.0],
	"strength": [0.0, 200.0], "threshold": [0.0, 100.0],
	"size": [0.0, 2000.0], "blur": [0.0, 100.0],
	"x": [-2000.0, 2000.0], "y": [-2000.0, 2000.0], "density": [0.0, 100.0], "diffusion": [0.0, 500.0],
	"completion": [0.0, 100.0], "angle": [-3600.0, 3600.0], "feather": [0.0, 1000.0],
	"seed": [0.0, 100000.0], "evolution": [-100000.0, 100000.0], "speed": [-1000.0, 1000.0], "complexity": [1.0, 8.0],
	"amount": [0.0, 1000.0], "height": [-1000.0, 1000.0], "width": [1.0, 4000.0], "phase": [-1000.0, 1000.0],
	"interpolation": [0.0, 100.0], "length": [0.0, 1000.0], "center_x": [-100.0, 200.0], "center_y": [-100.0, 200.0],
	"input_black": [0.0, 255.0], "input_white": [0.0, 255.0], "gamma": [0.1, 10.0], "output_black": [0.0, 255.0], "output_white": [0.0, 255.0],
	"level": [0.0, 100.0], "softness": [0.0, 100.0],
	"count": [1.0, 1000.0], "inner": [0.0, 200.0], "length_min": [0.0, 400.0], "length_max": [0.0, 400.0], "variance": [0.0, 100.0],
	"intensity": [0.0, 1000.0], "rays": [0.0, 32.0], "jitter": [0.0, 100.0], "rotation": [-3600.0, 3600.0], "core": [0.0, 200.0],
	"ray_length": [0.0, 400.0], "ray_width": [0.0, 100.0], "streak": [0.0, 1000.0], "ghosts": [0.0, 12.0], "ghost_size": [0.0, 200.0],
	"halo_radius": [0.0, 400.0], "halo_width": [0.0, 200.0], "sparkles": [0.0, 32.0],
	"radius": [0.0, 8000.0], "chroma": [-200.0, 200.0], "falloff": [0.0, 100.0],
	"amount_x": [-1000.0, 1000.0], "amount_y": [-1000.0, 1000.0],
	"thickness": [0.0, 4000.0], "line_width": [0.0, 4000.0], "sides": [3.0, 64.0], "inner_ratio": [1.0, 100.0],
	"start_angle": [-3600.0, 3600.0], "end_angle": [-3600.0, 3600.0], "trim_start": [0.0, 100.0], "trim_end": [0.0, 100.0],
	"corner": [0.0, 1000.0], "opacity": [0.0, 100.0], "copies": [1.0, 64.0], "copy_rotation": [-3600.0, 3600.0],
	"copy_scale": [1.0, 1000.0], "copy_offset_x": [-4000.0, 4000.0], "copy_offset_y": [-4000.0, 4000.0], "copy_opacity": [0.0, 100.0],
	"anchor_x": [-100.0, 200.0], "anchor_y": [-100.0, 200.0], "spacing": [1.0, 1000.0], "depth": [0.0, 1000.0], "grain": [1.0, 64.0],
	"highlight_strength": [0.0, 100.0],
	"similarity": [0.0, 100.0], "spill": [0.0, 100.0], "top": [0.0, 8000.0], "bottom": [0.0, 8000.0], "left": [0.0, 8000.0], "right": [0.0, 8000.0],
	"progress": [0.0, 100.0], "blinds": [1.0, 200.0], "rate": [0.1, 240.0], "distance": [-500.0, 500.0],
	"fade": [0.0, 100.0],
	"stagger": [0.0, 100.0], "offset_x": [-100000.0, 100000.0], "offset_y": [-100000.0, 100000.0],
	"speed_x": [-10000.0, 10000.0], "speed_y": [-10000.0, 10000.0], "min_size": [0.0, 400.0], "max_size": [0.0, 400.0],
	"ring_width": [1.0, 100.0], "pixel_size": [1.0, 256.0], "dither_size": [4.0, 8.0], "roundness": [0.0, 10.0], "light_angle": [-3600.0, 3600.0], "light_height": [0.0, 90.0],
	"ambient": [0.0, 200.0], "diffuse": [0.0, 400.0], "shininess": [1.0, 1000.0], "sharpness": [0.0, 100.0], "rim": [0.0, 200.0], "from_x": [-100.0, 200.0], "from_y": [-100.0, 200.0], "to_x": [-100.0, 200.0], "to_y": [-100.0, 200.0],
}

var output: Texture2D
var padding := 0
var output_size := Vector2i.ZERO

var _source: Texture2D
var _filters: Array = []
var _passes: Array[Dictionary] = []
var _outermost: SubViewport
var _static_updates: bool = false
var _static_viewports: Array[SubViewport] = []
var _static_source_rect: TextureRect
var _static_stamp: Array = []


# 絵と filters を渡して、子画面のつながりを作り直す。output が仕上がりの絵。
# 絵が無い（null）ときは canvas の大きさの透明な画面から始める（生成のフィルタで素材を作る時）。
func setup(source: Texture2D, filters: Array, canvas := Vector2i(256, 256)) -> void:
	_setup(source, filters, canvas, false)


# 静止素材は呼び手が内容世代を渡す。旧setup/updateと混ぜず、この入口で初回と変更を渡す。
func submit_static(source: Texture2D, filter: Dictionary, source_revision: int) -> StringName:
	if source_revision < 0 or not (source is ImageTexture or source is CompressedTexture2D):
		return &"unsupported"
	if filter.get("type") != "border" or not filter.get("enabled") is bool or not filter.enabled:
		return &"unsupported"
	var keys: Variant = filter.get("keys", {})
	var props: Variant = filter.get("properties")
	if not keys is Dictionary or not keys.is_empty() or not props is Dictionary:
		return &"unsupported"
	var extent: Vector2i = Vector2i(source.get_size())
	if extent.x < 1 or extent.y < 1:
		return &"unsupported"
	var size_value: Variant = props.get("size")
	var blur_value: Variant = props.get("blur")
	var color_value: Variant = props.get("color")
	if not (size_value is float or size_value is int) or not (blur_value is float or blur_value is int):
		return &"unsupported"
	var width: float = float(size_value)
	var blur: float = float(blur_value)
	if not is_finite(width) or width <= 0.0 or width > 2000.0 or not is_finite(blur) or blur < 0.0 or blur > 100.0:
		return &"unsupported"
	if not color_value is String or not color_value.begins_with("#") or color_value.length() not in [7, 9] or not Color.html_is_valid(color_value):
		return &"unsupported"
	# 旧padding_forは末尾で制限する。静止用では必要な領域を切り詰めて採用しない。
	var required: int = int(ceil(width * (1.0 + blur / 100.0) + 1.0)) + 2
	if required > MAX_PADDING:
		return &"unsupported"
	var color: Color = Color(color_value)
	var stamp: Array = [source.get_instance_id(), source_revision, extent, width, blur, color]
	if _static_updates and stamp == _static_stamp:
		return &"same"
	var values: Dictionary = {"size": width, "blur": blur, "color": color}
	var expected_size: Vector2i = extent + Vector2i.ONE * required * 2
	if not _static_updates or padding != required or output_size != expected_size:
		_setup(source, [{"type": "border", "enabled": true, "properties": values}], extent, true)
	else:
		var active: Dictionary = _filters[0]
		active["properties"] = values
		if _source != source:
			_source = source
			_static_source_rect.texture = source
		update(0.0)
	_static_stamp = stamp
	for vp: SubViewport in _static_viewports:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	return &"dirty"


func _setup(source: Texture2D, filters: Array, canvas: Vector2i, static_updates: bool) -> void:
	_clear()
	_static_updates = static_updates
	_source = source
	_filters = _enabled(filters)
	padding = padding_for(_filters) if source != null else 0
	var source_size := Vector2i(source.get_size()) if source != null else canvas
	output_size = source_size + Vector2i(padding, padding) * 2
	# 1段目：元の絵を余白つきで置く。
	var first := _new_pass(null, null)
	var holder := TextureRect.new()
	holder.texture = source
	holder.position = Vector2(padding, padding)
	holder.size = Vector2(source_size)
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	first.viewport.add_child(holder)
	if _static_updates:
		_static_source_rect = holder
	var current: SubViewport = first.viewport
	for filter: Dictionary in _filters:
		current = _build_filter(filter, current)
	output = current.get_texture()
	update(0.0)


static func _enabled(filters: Array) -> Array:
	return filters.filter(func(f: Variant) -> bool: return f is Dictionary and f.get("enabled", true) and TYPES.has(f.get("type")))


# 帯の中の時刻 time の値で、各段のシェーダーの値を入れる。
func update(time: float) -> void:
	for pass_info: Dictionary in _passes:
		var callback: Callable = pass_info.get("apply", Callable())
		if callback.is_valid():
			var values := values_at(pass_info.filter, time)
			values["_time"] = time
			callback.call(values)


func _clear() -> void:
	for vp: SubViewport in _static_viewports:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_static_viewports.clear()
	_static_source_rect = null
	_static_stamp.clear()
	_static_updates = false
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
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if _static_updates else SubViewport.UPDATE_ALWAYS
	if _static_updates:
		# _passesはshader段だけ。元絵の面も同じ世代でアームする。
		_static_viewports.append(viewport)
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
func _step(input: SubViewport, shader: Shader, filter: Dictionary, apply: Callable) -> SubViewport:
	var info := _new_pass(input, shader)
	info.rect.texture = input.get_texture()
	info.filter = filter
	var material: ShaderMaterial = info.material
	info.apply = func(values: Dictionary) -> void: apply.call(material, values)
	_passes.append(info)
	return info.viewport


func _build_filter(index: Dictionary, input: SubViewport) -> SubViewport:
	match String(index.type):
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
		"fill":
			return _step(input, GENERATE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 0)
				m.set_shader_parameter("fill", v.color)
				m.set_shader_parameter("keep_alpha", bool(v.keep_alpha))
				m.set_shader_parameter("behind", bool(v.behind)))
		"linear_wipe":
			return _step(input, GENERATE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 1)
				m.set_shader_parameter("completion", float(v.completion) / 100.0)
				m.set_shader_parameter("angle", float(v.angle))
				m.set_shader_parameter("feather", float(v.feather)))
		"noise":
			return _step(input, GENERATE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 2)
				m.set_shader_parameter("noise_size", float(v.size))
				m.set_shader_parameter("contrast", float(v.contrast))
				m.set_shader_parameter("brightness", float(v.brightness))
				m.set_shader_parameter("seed", float(v.seed))
				m.set_shader_parameter("evolution", float(v.evolution) + float(v.speed) * float(v._time))
				m.set_shader_parameter("complexity", int(v.complexity))
				m.set_shader_parameter("multiply", bool(v.multiply)))
		"turbulent_displace":
			return _step(input, WARP, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 0)
				m.set_shader_parameter("amount", float(v.amount))
				m.set_shader_parameter("noise_size", float(v.size))
				m.set_shader_parameter("seed", float(v.seed))
				m.set_shader_parameter("evolution", float(v.evolution) + float(v.speed) * float(v._time))
				m.set_shader_parameter("complexity", int(v.complexity)))
		"wave_warp":
			return _step(input, WARP, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 1)
				m.set_shader_parameter("wave", maxi(CHOICES["wave_warp.wave"].find(v.wave), 0))
				m.set_shader_parameter("height", float(v.height))
				m.set_shader_parameter("width", float(v.width))
				m.set_shader_parameter("angle", float(v.angle))
				m.set_shader_parameter("phase", float(v.phase) + float(v.speed) * float(v._time))
				m.set_shader_parameter("seed", float(v.seed)))
		"polar":
			return _step(input, WARP, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 2)
				m.set_shader_parameter("polar_mode", 1 if v.mode == "polar_to_rect" else 0)
				m.set_shader_parameter("interpolation", float(v.interpolation) / 100.0))
		"directional_blur":
			return _step(input, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var a := deg_to_rad(float(v.angle))
				m.set_shader_parameter("mode", 0)
				m.set_shader_parameter("direction", Vector2(sin(a), -cos(a)))
				m.set_shader_parameter("radius", float(v.length) * 0.5))
		"radial_blur":
			return _step(input, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var inner_size := Vector2(output_size - Vector2i(padding, padding) * 2)
				var center := (Vector2(padding, padding) + inner_size * Vector2(float(v.center_x), float(v.center_y)) / 100.0) / Vector2(output_size)
				m.set_shader_parameter("mode", 1)
				m.set_shader_parameter("center_uv", center)
				m.set_shader_parameter("amount", clampf(float(v.amount) / 100.0, 0.0, 1.0))
				m.set_shader_parameter("fading", bool(v.fading)))
		"levels":
			return _step(input, COLOR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 2)
				for key: String in ["input_black", "input_white", "output_black", "output_white"]:
					m.set_shader_parameter(key, float(v[key]) / 255.0)
				m.set_shader_parameter("gamma", float(v.gamma))
				m.set_shader_parameter("levels_alpha", bool(v.alpha)))
		"luma_key":
			return _step(input, COLOR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 3)
				m.set_shader_parameter("key_level", float(v.level) / 100.0)
				m.set_shader_parameter("key_softness", float(v.softness) / 100.0)
				m.set_shader_parameter("key_invert", bool(v.invert)))
		"colorize":
			return _step(input, COLOR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 4)
				m.set_shader_parameter("color_dark", v.dark)
				m.set_shader_parameter("color_mid", v.mid)
				m.set_shader_parameter("color_bright", v.bright)
				m.set_shader_parameter("map_alpha", bool(v.use_alpha)))
		"matte":
			# 別の手順（filters）で、透明な画面からマットの絵を作り、その明るさか透明度で元の絵を切り抜く。
			var blank := _new_pass(input, null)
			var cut: SubViewport = blank.viewport
			for child: Dictionary in _enabled(index.get("properties", {}).get("filters", [])):
				cut = _build_filter(child, cut)
			return _composite(cut, input, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var luma: bool = v.mode != "alpha"
				m.set_shader_parameter("mode", (3 if luma else 5) + int(bool(v.invert)))
				m.set_shader_parameter("amount", 1.0))
		"radial_streaks":
			return _step(input, LIGHT, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_light_common(m, v, 0)
				m.set_shader_parameter("color_a", v.color_a)
				m.set_shader_parameter("color_b", v.color_b)
				m.set_shader_parameter("count", int(v.count))
				m.set_shader_parameter("inner", float(v.inner) / 100.0)
				m.set_shader_parameter("length_min", float(v.length_min) / 100.0)
				m.set_shader_parameter("length_max", float(v.length_max) / 100.0)
				m.set_shader_parameter("width", float(v.width) / 100.0)
				m.set_shader_parameter("speed", float(v.speed))
				m.set_shader_parameter("variance", float(v.variance) / 100.0))
		"light_rays":
			return _step(input, LIGHT, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_light_common(m, v, 1)
				m.set_shader_parameter("color_a", v.color)
				m.set_shader_parameter("color_b", v.core_color)
				m.set_shader_parameter("rays", int(v.rays))
				m.set_shader_parameter("ray_length", float(v.length) / 100.0)
				m.set_shader_parameter("ray_width", float(v.width) / 100.0)
				m.set_shader_parameter("ray_jitter", float(v.jitter) / 100.0)
				m.set_shader_parameter("rotation", deg_to_rad(float(v.rotation)))
				m.set_shader_parameter("core", float(v.core) / 100.0))
		"lens_flare":
			return _step(input, LIGHT, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_light_common(m, v, 2)
				m.set_shader_parameter("color_a", v.color)
				m.set_shader_parameter("color_b", v.streak_color)
				m.set_shader_parameter("rays", int(v.rays))
				m.set_shader_parameter("ray_length", float(v.ray_length) / 100.0)
				m.set_shader_parameter("ray_width", float(v.ray_width) / 100.0)
				m.set_shader_parameter("ray_jitter", float(v.jitter) / 100.0)
				m.set_shader_parameter("rotation", deg_to_rad(float(v.rotation)))
				m.set_shader_parameter("core", float(v.core) / 100.0)
				m.set_shader_parameter("streak", float(v.streak) / 100.0)
				m.set_shader_parameter("ghosts", int(v.ghosts))
				m.set_shader_parameter("ghost_size", float(v.ghost_size) / 100.0)
				m.set_shader_parameter("halo_radius", float(v.halo_radius) / 100.0)
				m.set_shader_parameter("halo_width", float(v.halo_width) / 100.0)
				m.set_shader_parameter("sparkles", int(v.sparkles)))
		"shockwave":
			return _step(input, DISPLACE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var out := Vector2(output_size)
				var pad := Vector2(padding, padding)
				var inner_size := out - pad * 2.0
				m.set_shader_parameter("mode", 0)
				m.set_shader_parameter("area", Vector4(pad.x / out.x, pad.y / out.y, inner_size.x / out.x, inner_size.y / out.y))
				m.set_shader_parameter("center", Vector2(float(v.center_x), float(v.center_y)) / 100.0)
				m.set_shader_parameter("radius", float(v.radius))
				m.set_shader_parameter("ring_width", float(v.width))
				m.set_shader_parameter("strength", float(v.strength))
				m.set_shader_parameter("softness", float(v.blur) / 100.0)
				m.set_shader_parameter("chroma", float(v.chroma))
				m.set_shader_parameter("brightness", float(v.brightness) / 100.0)
				m.set_shader_parameter("falloff", float(v.falloff) / 100.0)
				m.set_shader_parameter("max_radius", inner_size.length() * 0.5))
		"displacement_map":
			# matte と同じく、中の手順で透明な画面からずらしの元の絵を作る。
			var blank := _new_pass(input, null)
			var source_map: SubViewport = blank.viewport
			for child: Dictionary in _enabled(index.get("properties", {}).get("filters", [])):
				source_map = _build_filter(child, source_map)
			var result := _step(source_map, DISPLACE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 1)
				m.set_shader_parameter("map_mode", 1 if v.mode == "luma" else 0)
				m.set_shader_parameter("amount", Vector2(float(v.amount_x), float(v.amount_y))))
			# 読む絵は元の絵（input）、ずらしの元は中の手順の絵。
			_passes.back().rect.texture = input.get_texture()
			_passes.back().material.set_shader_parameter("map", source_map.get_texture())
			return result
		"shape":
			return _step(input, SHAPE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("mode", 0)
				m.set_shader_parameter("fill", v.color)
				m.set_shader_parameter("opacity", float(v.opacity) / 100.0)
				m.set_shader_parameter("kind", maxi(CHOICES["shape.kind"].find(v.kind), 0))
				m.set_shader_parameter("center", Vector2(float(v.center_x), float(v.center_y)) / 100.0)
				m.set_shader_parameter("size", float(v.size))
				m.set_shader_parameter("aspect", float(v.aspect) / 100.0)
				m.set_shader_parameter("thickness", float(v.thickness))
				m.set_shader_parameter("stroke", bool(v.stroke))
				m.set_shader_parameter("line_width", float(v.line_width))
				m.set_shader_parameter("sides", int(v.sides))
				m.set_shader_parameter("inner_ratio", float(v.inner_ratio) / 100.0)
				m.set_shader_parameter("start_angle", float(v.start_angle))
				m.set_shader_parameter("end_angle", float(v.end_angle))
				m.set_shader_parameter("trim_start", float(v.trim_start) / 100.0)
				m.set_shader_parameter("trim_end", float(v.trim_end) / 100.0)
				m.set_shader_parameter("rotation", float(v.rotation))
				m.set_shader_parameter("corner", float(v.corner))
				m.set_shader_parameter("copies", int(v.copies))
				m.set_shader_parameter("copy_rotation", float(v.copy_rotation))
				m.set_shader_parameter("copy_scale", float(v.copy_scale) / 100.0)
				m.set_shader_parameter("copy_offset", Vector2(float(v.copy_offset_x), float(v.copy_offset_y)))
				m.set_shader_parameter("copy_opacity", float(v.copy_opacity) / 100.0)
				m.set_shader_parameter("copy_anchor", Vector2(float(v.anchor_x), float(v.anchor_y)) / 100.0))
		"pattern":
			return _step(input, SHAPE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("mode", 1)
				m.set_shader_parameter("fill", v.color)
				m.set_shader_parameter("opacity", float(v.opacity) / 100.0)
				m.set_shader_parameter("pattern", maxi(CHOICES["pattern.pattern"].find(v.pattern), 0))
				m.set_shader_parameter("spacing", float(v.spacing))
				m.set_shader_parameter("pattern_width", float(v.width) / 100.0)
				m.set_shader_parameter("pattern_angle", float(v.angle))
				m.set_shader_parameter("inside_only", bool(v.inside_only)))
		"grain_shade":
			return _step(input, SHAPE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("mode", 2)
				m.set_shader_parameter("shade_angle", float(v.angle))
				m.set_shader_parameter("depth", float(v.depth))
				m.set_shader_parameter("strength", float(v.strength) / 100.0)
				m.set_shader_parameter("grain", float(v.grain))
				m.set_shader_parameter("shadow", v.shadow)
				m.set_shader_parameter("highlight", v.highlight)
				m.set_shader_parameter("highlight_strength", float(v.highlight_strength) / 100.0)
				m.set_shader_parameter("seed", float(v.seed)))
		"chroma_key", "color_key":
			var chroma: bool = index.type == "chroma_key"
			return _step(input, KEY, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("mode", 0 if chroma else 1)
				m.set_shader_parameter("key_color", v.color)
				# クロマキーの色の距離は CbCr で最大およそ 0.7、カラーキーは RGB で最大およそ 1.7。
				var scale := 0.7 if chroma else 1.73
				m.set_shader_parameter("similarity", float(v.similarity) / 100.0 * scale)
				m.set_shader_parameter("softness", float(v.softness) / 100.0 * scale)
				m.set_shader_parameter("spill", float(v.get("spill", 0.0)) / 100.0))
		"clip":
			return _step(input, KEY, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("mode", 2)
				m.set_shader_parameter("clip_px", Vector4(float(v.top), float(v.bottom), float(v.left), float(v.right))))
		"wipe":
			return _step(input, KEY, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("mode", 3)
				m.set_shader_parameter("wipe", maxi(CHOICES["wipe.kind"].find(v.kind), 0))
				m.set_shader_parameter("progress", float(v.progress) / 100.0)
				m.set_shader_parameter("feather", float(v.feather))
				m.set_shader_parameter("invert_wipe", bool(v.invert))
				m.set_shader_parameter("angle", float(v.angle))
				m.set_shader_parameter("blinds", float(v.blinds))
				m.set_shader_parameter("center", Vector2(float(v.center_x), float(v.center_y)) / 100.0))
		"mosaic":
			return _step(input, KEY, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("mode", 4)
				m.set_shader_parameter("cell", float(v.size)))
		"vibrate":
			return _step(input, KEY, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 5)
				m.set_shader_parameter("amount", Vector2(float(v.x), float(v.y)))
				m.set_shader_parameter("rate", float(v.rate))
				m.set_shader_parameter("seed", float(v.seed))
				m.set_shader_parameter("time", float(v._time)))
		"rgb_shift":
			return _step(input, KEY, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var a := deg_to_rad(float(v.angle))
				m.set_shader_parameter("mode", 6)
				m.set_shader_parameter("amount", Vector2(cos(a), sin(a)) * float(v.distance)))
		"invert", "sharpen":
			var flip: bool = index.type == "invert"
			return _step(input, KEY, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				m.set_shader_parameter("mode", 7 if flip else 8)
				m.set_shader_parameter("strength", float(v.strength) / 100.0))
		"long_shadow":
			return _step(input, LONG_SHADOW, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var a := deg_to_rad(float(v.angle))
				var inner_size := Vector2(output_size - Vector2i(padding, padding) * 2)
				m.set_shader_parameter("mode", 1 if v.mode == "radial" else 0)
				m.set_shader_parameter("direction", Vector2(sin(a), -cos(a)))
				m.set_shader_parameter("center_px", Vector2(padding, padding) + inner_size * Vector2(float(v.center_x), float(v.center_y)) / 100.0)
				m.set_shader_parameter("shadow_length", float(v.length))
				m.set_shader_parameter("color_start", v.color)
				m.set_shader_parameter("color_end", v.color_end if v.color_end is Color else v.color)
				m.set_shader_parameter("opacity", float(v.opacity) / 100.0)
				m.set_shader_parameter("fade", float(v.fade) / 100.0)
				m.set_shader_parameter("softness", float(v.softness) / 100.0 * 0.5)
				m.set_shader_parameter("shadow_only", bool(v.shadow_only)))
		"halftone":
			return _step(input, HALFTONE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				_area(m)
				m.set_shader_parameter("shape", maxi(CHOICES["halftone.shape"].find(v.shape), 0))
				m.set_shader_parameter("source", maxi(CHOICES["halftone.source"].find(v.source), 0))
				m.set_shader_parameter("spacing", maxf(float(v.spacing), 2.0))
				m.set_shader_parameter("angle", float(v.angle))
				m.set_shader_parameter("stagger", float(v.stagger) / 100.0)
				m.set_shader_parameter("offset", Vector2(float(v.offset_x) + float(v.speed_x) * float(v._time), float(v.offset_y) + float(v.speed_y) * float(v._time)))
				m.set_shader_parameter("min_size", float(v.min_size) / 100.0)
				m.set_shader_parameter("max_size", float(v.max_size) / 100.0)
				m.set_shader_parameter("ring_width", float(v.ring_width) / 100.0)
				m.set_shader_parameter("contrast", float(v.contrast))
				m.set_shader_parameter("invert", bool(v.invert))
				m.set_shader_parameter("grad_from", Vector2(float(v.from_x), float(v.from_y)) / 100.0)
				m.set_shader_parameter("grad_to", Vector2(float(v.to_x), float(v.to_y)) / 100.0)
				m.set_shader_parameter("use_color", v.color is Color)
				if v.color is Color:
					m.set_shader_parameter("dot_color", v.color)
				m.set_shader_parameter("back_color", v.back_color if v.back_color is Color else Color(0, 0, 0, 0))
				m.set_shader_parameter("inside_only", bool(v.inside_only))
				m.set_shader_parameter("over_original", bool(v.over_original)))
		"puffy":
			var soft := _blur_pair(input, index, func(v: Dictionary) -> float: return float(v.size))
			# 高さの元になるぼかしは細かい段（16bit の小数）で持つ。8bit だと傾きが階段になってざらつく。
			soft.use_hdr_2d = true
			for child in soft.get_children():
				if child is SubViewport and child != input:
					child.use_hdr_2d = true
			return _composite(soft, input, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var az := deg_to_rad(float(v.light_angle))
				var el := deg_to_rad(float(v.light_height))
				m.set_shader_parameter("size", float(v.size))
				m.set_shader_parameter("depth", float(v.depth) / 100.0)
				m.set_shader_parameter("roundness", float(v.roundness))
				m.set_shader_parameter("light_dir", Vector3(sin(az) * cos(el), -cos(az) * cos(el), sin(el)))
				m.set_shader_parameter("ambient", float(v.ambient) / 100.0)
				m.set_shader_parameter("diffuse", float(v.diffuse) / 100.0)
				m.set_shader_parameter("use_shade_color", v.shade_color is Color)
				if v.shade_color is Color:
					m.set_shader_parameter("shade_color", v.shade_color)
				m.set_shader_parameter("highlight", v.highlight)
				m.set_shader_parameter("highlight_strength", float(v.highlight_strength) / 100.0)
				m.set_shader_parameter("shininess", float(v.shininess))
				m.set_shader_parameter("sharpness", float(v.sharpness) / 100.0)
				m.set_shader_parameter("rim", float(v.rim) / 100.0)
				m.set_shader_parameter("round_corners", bool(v.round_corners)), PUFFY)
		"pixelate":
			var palette_cache := {}
			return _step(input, PIXELATE, index, func(m: ShaderMaterial, v: Dictionary) -> void:
				var pad := float(padding)
				m.set_shader_parameter("pixel_size", maxf(float(v.pixel_size), 1.0))
				m.set_shader_parameter("origin", Vector2(pad, pad))
				m.set_shader_parameter("dither", float(v.dither) / 100.0)
				m.set_shader_parameter("bayer8", float(v.dither_size) >= 8.0)
				m.set_shader_parameter("alpha_threshold", float(v.alpha_threshold) / 100.0)
				m.set_shader_parameter("by_brightness", v.match == "brightness")
				m.set_shader_parameter("use_outline", v.outline is Color)
				if v.outline is Color:
					m.set_shader_parameter("outline_color", v.outline)
				var key := "%s|%d|%s" % [v.palette, int(v.colors), str(v.custom_colors)]
				if not palette_cache.has(key):
					palette_cache[key] = _pixel_palette(v)
				var colors: Array = palette_cache[key]
				var rgb := PackedVector3Array()
				var lab := PackedVector3Array()
				for c: Color in colors:
					rgb.append(Vector3(c.r, c.g, c.b))
					lab.append(Palette.to_oklab(c))
				rgb.resize(Palette.MAX_COLORS)
				lab.resize(Palette.MAX_COLORS)
				m.set_shader_parameter("palette_size", colors.size())
				m.set_shader_parameter("palette_rgb", rgb)
				m.set_shader_parameter("palette_lab", lab))
	return input


# ドット絵化のパレット。auto は元の絵（フィルタをかける前の絵）の色から作る。
func _pixel_palette(v: Dictionary) -> Array:
	match String(v.palette):
		"none":
			return []
		"custom":
			return Palette.palette_from(v.custom_colors)
		"auto":
			if _source == null:
				return Palette.palette_from("pico8")
			return Palette.make_palette(_source.get_image(), int(v.colors), float(v.alpha_threshold) / 100.0)
	return Palette.palette_from(String(v.palette))


# 元の絵の範囲（余白を除いた所）を uv で渡す。
func _area(m: ShaderMaterial) -> void:
	var out := Vector2(output_size)
	var pad := Vector2(padding, padding)
	m.set_shader_parameter("area", Vector4(pad.x / out.x, pad.y / out.y, (out.x - pad.x * 2.0) / out.x, (out.y - pad.y * 2.0) / out.y))


# 生成する光で共通の値（光の位置・強さ・種・時刻・光だけか）。
func _light_common(m: ShaderMaterial, v: Dictionary, light_mode: int) -> void:
	var out := Vector2(output_size)
	var pad := Vector2(padding, padding)
	m.set_shader_parameter("mode", light_mode)
	m.set_shader_parameter("area", Vector4(pad.x / out.x, pad.y / out.y, (out.x - pad.x * 2.0) / out.x, (out.y - pad.y * 2.0) / out.y))
	m.set_shader_parameter("center", Vector2(float(v.center_x), float(v.center_y)) / 100.0)
	m.set_shader_parameter("intensity", float(v.intensity) / 100.0)
	m.set_shader_parameter("seed", float(v.seed))
	m.set_shader_parameter("time", float(v._time))
	m.set_shader_parameter("light_only", bool(v.light_only))


func _blur_pair(input: SubViewport, index: Dictionary, radius: Callable) -> SubViewport:
	var horizontal := _step(input, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
		m.set_shader_parameter("direction", Vector2(1, 0))
		m.set_shader_parameter("radius", float(radius.call(v))))
	return _step(horizontal, BLUR, index, func(m: ShaderMaterial, v: Dictionary) -> void:
		m.set_shader_parameter("direction", Vector2(0, 1))
		m.set_shader_parameter("radius", float(radius.call(v))))


# 作った絵（top）と、フィルタをかける前の絵（base）を重ねる段。
func _composite(top: SubViewport, base: SubViewport, index: Dictionary, apply: Callable, shader: Shader = COMPOSITE) -> SubViewport:
	var result := _step(top, shader, index, apply)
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
		if values[key] is String and String(values[key]).begins_with("#"):
			values[key] = Color(values[key])
		elif key in ["color", "color_end", "back_color", "shade_color", "outline"] and values[key] is String:
			values[key] = ""
	return values


# 絵の外へ広がる分の余白（ぼかし・グロー・縁取り・シャドー）。キーで一番大きくなる時も含める。
static func padding_for(filters: Array) -> int:
	var total := 0.0
	var long_cap := MAX_PADDING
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
			"turbulent_displace":
				total += most.call("amount")
			"wave_warp":
				total += most.call("height")
			"directional_blur":
				total += most.call("length") * 0.75
			"vibrate":
				total += maxf(most.call("x"), most.call("y"))
			"rgb_shift":
				total += most.call("distance")
			"pixelate":
				if filter.get("properties", {}).get("outline", "") != "":
					total += most.call("pixel_size") + 1.0
			"long_shadow":
				total += most.call("length") * (1.0 + most.call("softness") / 200.0)
				long_cap = MAX_LONG_PADDING
	# 広がる物が無ければ余白は付けない（元の絵と同じ大きさのまま）。
	return 0 if total <= 0.0 else mini(int(ceil(total)) + 2, long_cap)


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
			if key == "custom_colors":
				if not value is Array or value.size() > Palette.MAX_COLORS or not value.all(func(c: Variant) -> bool: return c is String and Color.html_is_valid(c)):
					return "ドット絵化の色の一覧は、#rrggbb の色を %d 個までです。" % Palette.MAX_COLORS
				continue
			if key == "filters":
				var inner := validate(value)
				if not inner.is_empty():
					return ("マットの中：" if filter.type == "matte" else "ずらしの元の中：") + inner
				continue
			var choice_key := "%s.%s" % [filter.type, key]
			if CHOICES.has(choice_key) and not CHOICES[choice_key].has(value):
				return "%s の %s に %s は選べません。" % [filter.type, key, str(value)]
			var limits: Array = TYPE_RANGES.get(choice_key, RANGES.get(key, []))
			if not limits.is_empty() and (not (value is float or value is int) or float(value) < limits[0] or float(value) > limits[1]):
				return "%s の %s が範囲（%s〜%s）の外です。" % [filter.type, key, limits[0], limits[1]]
		for key: String in filter.get("keys", {}):
			if not known.has(key) or not RANGES.has(key):
				return "%s の %s にはキーを打てません。" % [filter.type, key]
	return ""
