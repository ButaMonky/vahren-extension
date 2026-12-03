# 作業中の下見と戦略画面で共通の演出表示。
extends Control

const Cuts := preload("cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")
const Grayscale := preload("res://shaders/cutscene_region_grayscale.gdshader")
const FRAME := Cuts.STAGE_SIZE
const MID := FRAME / 2.0
const SOURCE_BASE := "res://data/strategy/scenario.json"

var shot := {}
var seconds := 0.0
var _pose := {}
var _textures := {}
var _rigs := {}
var _sounds := {}
var _playing := {}
var _grayscale_buffer: BackBufferCopy
var _grayscale_rect: ColorRect
var _grayscale_material: ShaderMaterial
var _captions: Control
var _particle_texture: GradientTexture2D


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 親で描いた背景と立ち絵を読み、その後に字幕を描く順番にする。
	_grayscale_buffer = BackBufferCopy.new()
	_grayscale_buffer.name = "GrayscaleBuffer"
	_grayscale_buffer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	add_child(_grayscale_buffer)
	_grayscale_material = ShaderMaterial.new()
	_grayscale_material.shader = Grayscale
	_grayscale_rect = ColorRect.new()
	_grayscale_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grayscale_rect.material = _grayscale_material
	_grayscale_rect.hide()
	add_child(_grayscale_rect)
	_captions = Control.new()
	_captions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_captions.draw.connect(_draw_captions)
	add_child(_captions)
	resized.connect(_refresh_frame)
	get_viewport().size_changed.connect(_sync_grayscale)
	set_notify_transform(true)
	_refresh_frame()


# 分割した編集パネルが移動しても、白黒にする範囲とコピー元を合わせる。
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _grayscale_rect != null and _grayscale_rect.visible:
		_sync_grayscale()


func present(document: Dictionary) -> void:
	shot = document
	_textures.clear()
	_rigs.clear()
	_sounds.clear()
	seek(0.0)


func seek(time: float, playing := false) -> void:
	seconds = clampf(time, 0.0, float(shot.get("duration", 0)))
	_pose = Cuts.sample(shot, seconds)
	if _particle_texture == null and not _pose.particles.is_empty():
		_particle_texture = _make_particle_texture()
	_sync_audio(_pose.audio if playing else [])
	_refresh_frame()


# 場面を描く順に、画面を読む範囲と字幕も今の時刻にそろえる。
func _refresh_frame() -> void:
	queue_redraw()
	if _captions != null:
		_captions.queue_redraw()
		_sync_grayscale()


# 演出座標を余白のある下見と全画面の両方に当てはめる。
func _stage_view() -> Transform2D:
	var fitted := minf(size.x / FRAME.x, size.y / FRAME.y)
	return Transform2D(Vector2.RIGHT * fitted, Vector2.DOWN * fitted, (size - FRAME * fitted) * 0.5)


# 描く範囲の少し外までコピーし、端のピクセルもコピーされた色を読む。
func _sync_grayscale() -> void:
	var frames: Array = _pose.get("grayscale_regions", [])
	if frames.is_empty() or float(frames[0].pose.strength) <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		if _grayscale_rect.visible:
			_grayscale_buffer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
			_grayscale_rect.hide()
		return
	var frame: Dictionary = frames[0]
	var region: Dictionary = frame.track.region
	var stage_box := Rect2(Vector2.ZERO, FRAME)
	var inside := stage_box.intersection(Rect2(region.x, region.y, region.width, region.height))
	var view := _stage_view()
	var rect := Rect2(view * inside.position, inside.size * view.x.x)
	# Godot 4.7 の描画側は、コピー範囲をビューポートの描画ピクセルで受け取る。
	var to_pixels := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var copied := (to_pixels * rect).grow(2.0)
	if _grayscale_buffer.rect != copied:
		_grayscale_buffer.rect = copied
	if _grayscale_buffer.copy_mode != BackBufferCopy.COPY_MODE_RECT:
		_grayscale_buffer.copy_mode = BackBufferCopy.COPY_MODE_RECT
	_grayscale_rect.position = rect.position
	_grayscale_rect.size = rect.size
	_grayscale_material.set_shader_parameter("strength", clampf(float(frame.pose.strength) * 0.01, 0.0, 1.0))
	_grayscale_rect.show()


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = Rig.read_image("res://data/strategy/scenario.json", path)
	return _textures[path]


func _rig(path: String) -> Dictionary:
	if not _rigs.has(path):
		_rigs[path] = Rig.load_file(Rig.image_path("res://data/strategy/scenario.json", path))
	return _rigs[path]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#10171f"))
	if _pose.is_empty():
		return
	var view := _stage_view()
	var camera: Dictionary = _pose.camera
	var v := clampf(float(camera.zoom), 0.1, 12)
	var camera_pose := Transform2D(Vector2.RIGHT * v, Vector2.DOWN * v, MID - Vector2(camera.x, camera.y) * v)
	var world := view * camera_pose
	for frame: Dictionary in _pose.backgrounds:
		var image := _texture(frame.source)
		if image == null:
			continue
		var p: Dictionary = frame.pose
		draw_set_transform_matrix(world)
		draw_texture_rect(image, Rect2(Vector2(p.x, p.y), FRAME * maxf(0, p.scale)),
			false, Color(1, 1, 1, clampf(p.opacity, 0, 1)))
	for frame: Dictionary in _pose.portraits:
		_draw_portrait(frame, view, camera_pose)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var stage := Rect2(view.origin, FRAME * view.x.x)
	for frame: Dictionary in _pose.particles:
		_draw_particles(frame, world, stage)
	for frame: Dictionary in _pose.effects:
		var color: Color = frame.pose.color
		color.a *= clampf(frame.pose.opacity, 0, 1)
		draw_rect(Rect2(view.origin, FRAME * view.x.x), color)


# 柔らかい縁のテクスチャを、最初に粒が見える時だけ作る。
func _make_particle_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.65), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = gradient
	return texture


# 描画は演出の枠で切り、黒い余白には出さない。
func _draw_particles(frame: Dictionary, world: Transform2D, stage: Rect2) -> void:
	var tint: Color = frame.pose.color
	var alpha := tint.a
	var diameter := float(frame.pose.size) * world.x.x
	if alpha <= 0.0 or diameter <= 0.0:
		return
	var dimensions := Vector2.ONE * diameter
	var source_scale := _particle_texture.get_width() / diameter
	for particle: Vector3 in Cuts.particle_points(frame):
		if particle.z <= 0.0:
			continue
		var center := world * Vector2(particle.x, particle.y)
		var area := Rect2(center - dimensions * 0.5, dimensions)
		var clipped := stage.intersection(area)
		if not clipped.has_area():
			continue
		tint.a = alpha * particle.z
		if clipped == area:
			draw_texture_rect(_particle_texture, area, false, tint)
		else:
			var source := Rect2((clipped.position - area.position) * source_scale, clipped.size * source_scale)
			draw_texture_rect_region(_particle_texture, clipped, source, tint)


# 字幕は白黒の処理より後に描き、ゲームと編集のどちらでも上に出す。
func _draw_captions() -> void:
	if _pose.is_empty():
		return
	_captions.draw_set_transform_matrix(_stage_view())
	var font := get_theme_default_font()
	for frame: Dictionary in _pose.captions:
		var p: Dictionary = frame.pose
		var lines := String(p.text).split("\n")
		for i in lines.size():
			var line := lines[i]
			var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
			var pos := Vector2(p.x - width / 2.0, p.y + i * 50.0)
			var a := clampf(p.opacity, 0, 1)
			_captions.draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, 7, Color(0, 0, 0, a))
			_captions.draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(1, 1, 1, a))


# 表情は動きの文書の見本から選ぶ。
func expression_options(source: String) -> Dictionary:
	return _variant_options(source, "expressions", "基本")


# 口の指定を解除すると元の表情へ戻る。
func mouth_options(source: String) -> Dictionary:
	return _variant_options(source, "mouths", "基本／解除")


# 台本の選択欄と再生で同じ動きの文書を参照する。
func _variant_options(source: String, field: String, default_label: String) -> Dictionary:
	var options := {"": default_label}
	if source.ends_with(".json"):
		for id: String in _rig(source).get(field, {}):
			options[id] = id
	return options

# 枠は画面に固定する。立ち絵とカメラの動きは枠の中の絵にだけかける。
func _draw_portrait(frame: Dictionary, view: Transform2D, camera: Transform2D) -> void:
	var p: Dictionary = frame.pose
	var pose_transform := camera * Transform2D(deg_to_rad(p.rotation), Vector2.ONE * p.scale, 0, Vector2(p.x, p.y))
	var light := 1.0 - clampf(float(p.silhouette) / 100.0, 0.0, 1.0)
	# RGBだけを暗くする。絵の透明さや穴は描画元のまま残す。
	var ink := Color(light, light, light, clampf(p.opacity, 0, 1))
	var fitted_pose := view * pose_transform
	var settings: Dictionary = frame.track.get("frame", {})
	var has_frame: bool = settings.get("mode", "none") != "none"
	var limits := Rect2()
	if has_frame:
		limits = _draw_portrait_frame(settings, view, ink.a)
	if not frame.source.ends_with(".json"):
		var image := _texture(frame.source)
		if image == null:
			return
		var pivot := image.get_size() * Vector2(0.5, 1)
		if has_frame:
			var art := RigArt.part_geometry({"transform": pose_transform, "pivot": pivot}, image.get_size())
			_draw_clipped_image(image, art, limits, ink)
		else:
			draw_set_transform_matrix(fitted_pose)
			draw_texture(image, -pivot, ink)
		return
	var rig := _rig(frame.source)
	if rig.is_empty():
		return
	var callback := Rig.sample(rig, p.clip, p.get("clip_offset", frame.offset), p.facing, null, p.expression, p.mouth)
	var rig_path := Rig.image_path(SOURCE_BASE, frame.source)
	for part: Dictionary in callback.parts:
		var image := _texture(Rig.image_path(rig_path, part.image))
		if image == null and part.has("mouth_fallback") and not part.mouth_fallback.is_empty():
			image = _texture(Rig.image_path(rig_path, part.mouth_fallback))
		if image == null:
			continue
		if has_frame:
			var art := RigArt.part_geometry(part, image.get_size())
			var points: PackedVector2Array = art.points
			for i in points.size():
				points[i] = pose_transform * points[i]
			art.points = points
			_draw_clipped_image(image, art, limits, ink)
		else:
			RigArt.draw_part(self, part, image, fitted_pose, ink)


# 枠を絵より先に描くので、上にはみ出す絵は枠の上辺にも重なる。
func _draw_portrait_frame(settings: Dictionary, view: Transform2D, opacity: float) -> Rect2:
	var stage := Rect2(Vector2.ZERO, FRAME)
	var box := stage.intersection(Rect2(settings.x, settings.y, settings.width, settings.height))
	draw_set_transform_matrix(view)
	draw_rect(box, Color(0.83, 0.88, 0.92, opacity * 0.85), false, 4.0)
	if settings.mode == "open_top":
		box.size.y += box.position.y
		box.position.y = 0
	return box


# 元の三角形を個別に切り、切り口まで画像内の位置を補間して絵を歪めない。
func _draw_clipped_image(image: Texture2D, art: Dictionary, limits: Rect2, tint: Color) -> void:
	var original_points: PackedVector2Array = art.points
	var original_uvs: PackedVector2Array = art.uvs
	var original_indices: PackedInt32Array = art.indices
	var bounds := Rect2(original_points[0], Vector2.ZERO)
	for point in original_points:
		bounds = bounds.expand(point)
	if not limits.intersects(bounds):
		return
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	if limits.encloses(bounds):
		points = original_points
		uvs = original_uvs
		colors.resize(points.size())
		colors.fill(tint)
		indices = original_indices
	else:
		for i in range(0, original_indices.size(), 3):
			var triangle: Array[Vector4] = []
			for index in range(i, i + 3):
				var vertex := original_indices[index]
				var point := original_points[vertex]
				var uv := original_uvs[vertex]
				triangle.append(Vector4(point.x, point.y, uv.x, uv.y))
			triangle = _clip_edge(triangle, 0, limits.position.x, true)
			triangle = _clip_edge(triangle, 0, limits.end.x, false)
			triangle = _clip_edge(triangle, 1, limits.position.y, true)
			triangle = _clip_edge(triangle, 1, limits.end.y, false)
			if triangle.size() < 3:
				continue
			var first := points.size()
			for point in triangle:
				points.append(Vector2(point.x, point.y))
				uvs.append(Vector2(point.z, point.w))
				colors.append(tint)
			for offset in range(1, triangle.size() - 1):
				indices.append(first)
				indices.append(first + offset)
				indices.append(first + offset + 1)
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors, uvs,
			PackedInt32Array(), PackedFloat32Array(), image.get_rid())


# 凸多角形を軸に沿った一辺で切る。xyは画面の点、zwは元の画像の位置。
func _clip_edge(polygon: Array[Vector4], axis: int, edge: float, keep_after: bool) -> Array[Vector4]:
	if polygon.is_empty():
		return polygon
	var result: Array[Vector4] = []
	var previous: Vector4 = polygon.back()
	var was_inside: bool = previous[axis] >= edge if keep_after else previous[axis] <= edge
	for point in polygon:
		var inside: bool = point[axis] >= edge if keep_after else point[axis] <= edge
		if inside != was_inside:
			var weight: float = (edge - previous[axis]) / (point[axis] - previous[axis])
			result.append(previous.lerp(point, weight))
		if inside:
			result.append(point)
		previous = point
		was_inside = inside
	return result


static func load_audio(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if ResourceLoader.exists(path, "AudioStream"):
		return ResourceLoader.load(path, "AudioStream") as AudioStream
	if not FileAccess.file_exists(path):
		return null
	match path.get_extension().to_lower():
		"wav": return AudioStreamWAV.load_from_file(path)
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
	return null


func _sync_audio(frames: Array) -> void:
	var active := {}
	for frame: Dictionary in frames:
		var path := Rig.image_path(SOURCE_BASE, frame.source)
		if not _sounds.has(path):
			_sounds[path] = load_audio(path)
		var stream: AudioStream = _sounds[path]
		if stream == null:
			continue
		var offset: float = frame.offset
		if stream.get_length() > 0.0 and offset >= stream.get_length():
			continue
		active[frame.id] = true
		var player: AudioStreamPlayer
		if _playing.has(frame.id):
			player = _playing[frame.id]
		else:
			player = AudioStreamPlayer.new()
			add_child(player)
			_playing[frame.id] = player
		if player.stream != stream:
			player.stream = stream
		player.volume_db = linear_to_db(maxf(0.0001, frame.pose.volume))
		if not player.playing or absf(player.get_playback_position() - offset) > 0.25:
			player.play(offset)
	for id in _playing.keys():
		if not active.has(id):
			_playing[id].stop()
			_playing[id].queue_free()
			_playing.erase(id)
