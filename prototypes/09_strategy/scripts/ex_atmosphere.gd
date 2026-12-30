# 戦場の天候だけを管理。地図本来の照明と物の演出は BattleView に残す。
extends Node2D
const ClimateTypes := preload("res://scripts/weather_catalog.gd")
var view
var time := 0.0
var tint: ColorRect
var sky: ColorRect
var air_view: SubViewport
var air_image: TextureRect
var _air_key := []

# 雲や光の帯だけを縮小。奥行き・視界境界・粒子は元の画素で処理する。
func _air_pass(reduce: bool, area: Rect2, key: Array) -> void:
	sky.visible = not reduce
	if not reduce:
		if air_image!=null:
			air_image.hide()
			air_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_air_key.clear()
		sky.material.set_shader_parameter("reduced_area",Vector4.ZERO)
		return
	if air_view==null:
		air_view = SubViewport.new()
		air_view.disable_3d = true
		air_view.transparent_bg = true
		air_view.world_2d = World2D.new()
		add_child(air_view)
		var paint := ColorRect.new()
		paint.material = sky.material
		air_view.add_child(paint)
		paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		air_image = TextureRect.new()
		air_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		air_image.texture = air_view.get_texture()
		air_image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		air_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		air_image.z_index = 2
		air_image.material = CanvasItemMaterial.new()
		air_image.material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		add_child(air_image)
	air_image.show()
	air_image.position = area.position
	air_image.size = area.size
	var dims := Vector2i((view.get_viewport_rect().size/3.0).ceil())
	if air_view.size!=dims:
		air_view.size = dims
		_air_key.clear()
	if key!=_air_key:
		_air_key = key
		sky.material.set_shader_parameter("reduced_area",Vector4(area.position.x,area.position.y,area.size.x,area.size.y))
		air_view.render_target_update_mode = SubViewport.UPDATE_ONCE

var climate := preload("res://scripts/weather_scene.gd").new()
var _hour := -1
var _dusk := ColorRect.new()
var _copy := BackBufferCopy.new()
var _gold := 0.0
var _clock_tint := Color.WHITE

# 戦闘構築時に一度だけ作る。
func setup(v) -> void:
	view = v
	tint = ColorRect.new()
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.z_index = 1
	tint.material = CanvasItemMaterial.new()
	tint.material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	add_child(tint)
	_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_copy.z_index = 1
	_copy.visible = false
	add_child(_copy)
	_dusk.z_index = 1
	_dusk.visible = false
	_dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dusk.material = ShaderMaterial.new()
	_dusk.material.shader = preload("res://shaders/ex_dusk.gdshader")
	add_child(_dusk)
	sky = ColorRect.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.z_index = 2
	sky.material = ShaderMaterial.new()
	sky.material.shader = preload("res://shaders/ex_sky.gdshader")
	add_child(sky)
	climate.z_index = 3
	add_child(climate)
	climate.setup(view)
	_dusk.material.set_shader_parameter("clouds",climate.noise_tex)
	sky.material.set_shader_parameter("clouds",climate.noise_tex)

# 表示範囲が変わっても粒子の時刻と位置を保つ。
func sync(delta: float) -> void:
	# 入力で移動した直後は Camera2D の描画変換が前のコマのまま。
	if view.is_inside_tree():
		var camera: Camera2D = view.get_viewport().get_camera_2d()
		if camera != null and not camera.position_smoothing_enabled:
			camera.force_update_scroll()
	time += delta
	var w = view.sim.weather
	var k := maxi(0,ClimateTypes.IDS.find(w.kind))
	var crimson: bool = w.kind=="crimson_fog"
	var is_fog := ClimateTypes.FOG.has(w.kind)
	var fog: float = view.sim.fog_density*w.strength*float(ClimateTypes.FOG.get(w.kind,0.0))
	var strength: float = fog if is_fog else w.strength
	var hour := maxi(0,["day","morning","evening","night"].find(view.sim.field_light))
	var target: Color = [Color.WHITE,Color("fff4e6"),Color.WHITE,Color("788bc8")][hour]
	if _hour<0: _clock_tint = target
	var goal := 1.0 if hour==2 else 0.0
	_gold = goal if _hour<0 else lerpf(_gold,goal,1.0-exp(-delta*4.5))
	_hour = hour
	_clock_tint = _clock_tint.lerp(target,1.0-exp(-delta*4.5))
	if _clock_tint.is_equal_approx(target): _clock_tint = target
	tint.color = _clock_tint
	tint.visible = tint.color!=Color.WHITE
	var area: Rect2 = view.get_global_transform_with_canvas().affine_inverse()*view.get_viewport_rect()
	if tint.visible:
		tint.position = area.position
		tint.size = area.size
	_dusk.visible = _gold>0.002
	_copy.visible = _dusk.visible
	if _dusk.visible:
		_dusk.position = area.position
		_dusk.size = area.size
		_dusk.material.set_shader_parameter("state",Vector3(time,minf(strength,1.0),_gold))
	sky.material.set_shader_parameter("coverage",ClimateTypes.cloud(view.sim))
	sky.position = area.position
	sky.size = area.size
	var sunny: bool = view.sim.sunny_sky and w.kind=="clear" and hour!=3
	sky.material.set_shader_parameter("sunny",sunny)
	sky.material.set_shader_parameter("params",Vector4(time,k,strength,hour))
	sky.material.set_shader_parameter("breeze",view._effect_wind)
	var limit := 0.0
	sky.material.set_shader_parameter("sight",Vector4(limit,float(crimson),view.off.x,view.ts.tile_w*0.5))
	if is_fog:
		sky.material.set_shader_parameter("origin",view._terrain_window.position)
		sky.material.set_shader_parameter("surface",view.depth_tex)
		sky.material.set_shader_parameter("metric",Vector4(view.renderer.DEPTH_BIAS,view.ts.tile_h*0.5,view.off.y,view._weather_floor*view.ts.step_px))
	# 夜空の帯は移動・ズームに依存しない。朝の靄は戦場基準。
	var air_key := [k,strength,hour,time] if w.kind=="aurora" and hour!=1 else [area,k,strength,hour,time,view._effect_wind,sunny]
	_air_pass(not is_fog and (k>0 or hour==1),area,air_key)
	if k==0 and hour==0 and not sunny: sky.hide()
	climate.update_field(area,time,k,minf(1.0,strength),tint.color,null)
