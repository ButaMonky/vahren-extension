# 作業中の下見と戦略画面で共通の演出表示。
extends Control

const Cuts := preload("cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")
const FRAME := Cuts.STAGE_SIZE
const PORTRAIT_TRIANGLES := [0, 1, 2, 0, 2, 3]
const MID := FRAME / 2.0
const SOURCE_BASE := "res://data/strategy/scenario.json"

var shot := {}
var seconds := 0.0
var _pose := {}
var _textures := {}
var _rigs := {}
var _sounds := {}
var _playing := {}


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func present(document: Dictionary) -> void:
	shot = document
	_textures.clear()
	_rigs.clear()
	_sounds.clear()
	seek(0.0)


func seek(time: float, playing := false) -> void:
	seconds = clampf(time, 0.0, float(shot.get("duration", 0)))
	_pose = Cuts.sample(shot, seconds)
	_sync_audio(_pose.audio if playing else [])
	queue_redraw()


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
	var fitted := minf(size.x / FRAME.x, size.y / FRAME.y)
	var view := Transform2D(Vector2.RIGHT * fitted, Vector2.DOWN * fitted, (size - FRAME * fitted) * 0.5)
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
	for frame: Dictionary in _pose.effects:
		var color: Color = frame.pose.color
		color.a *= clampf(frame.pose.opacity, 0, 1)
		draw_rect(Rect2(view.origin, FRAME * fitted), color)
	draw_set_transform_matrix(view)
	var font := get_theme_default_font()
	for frame: Dictionary in _pose.captions:
		var p: Dictionary = frame.pose
		var lines := String(p.text).split("\n")
		for i in lines.size():
			var line := lines[i]
			var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
			var pos := Vector2(p.x - width / 2.0, p.y + i * 50.0)
			var a := clampf(p.opacity, 0, 1)
			draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, 7, Color(0, 0, 0, a))
			draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(1, 1, 1, a))
	draw_set_transform_matrix(Transform2D.IDENTITY)


# 台本の選択欄と再生で同じ動きの文書を参照する。
func expression_options(source: String) -> Dictionary:
	var options := {"": "基本"}
	if source.ends_with(".json"):
		for id: String in _rig(source).get("expressions", {}):
			options[id] = id
	return options

# 枠は画面に固定する。立ち絵とカメラの動きは枠の中の絵にだけかける。
func _draw_portrait(frame: Dictionary, view: Transform2D, camera: Transform2D) -> void:
	var p: Dictionary = frame.pose
	var pose_transform := camera * Transform2D(deg_to_rad(p.rotation), Vector2.ONE * p.scale, 0, Vector2(p.x, p.y))
	var ink := Color(1, 1, 1, clampf(p.opacity, 0, 1))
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
			_draw_clipped_image(image, Rig.corner_positions({"transform": pose_transform, "pivot": pivot}, image.get_size()), limits, ink)
		else:
			draw_set_transform_matrix(fitted_pose)
			draw_texture(image, -pivot, ink)
		return
	var rig := _rig(frame.source)
	if rig.is_empty():
		return
	var callback := Rig.sample(rig, p.clip, p.get("clip_offset", frame.offset), p.facing, null, p.expression)
	var rig_path := Rig.image_path(SOURCE_BASE, frame.source)
	for part: Dictionary in callback.parts:
		var image := _texture(Rig.image_path(rig_path, part.image))
		if image == null:
			continue
		if has_frame:
			var corners := Rig.corner_positions(part, image.get_size())
			for i in corners.size():
				corners[i] = pose_transform * corners[i]
			_draw_clipped_image(image, corners, limits, ink)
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
func _draw_clipped_image(image: Texture2D, corners: PackedVector2Array, limits: Rect2, tint: Color) -> void:
	var bounds := Rect2(corners[0], Vector2.ZERO)
	for corner in corners:
		bounds = bounds.expand(corner)
	if not limits.intersects(bounds):
		return
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	if limits.encloses(bounds):
		points = corners
		uvs = PackedVector2Array(Rig.CORNER_UVS)
		colors = PackedColorArray([tint, tint, tint, tint])
		indices = PackedInt32Array(PORTRAIT_TRIANGLES)
	else:
		for i in range(0, PORTRAIT_TRIANGLES.size(), 3):
			var triangle: Array[Vector4] = []
			for index in range(i, i + 3):
				var corner: int = PORTRAIT_TRIANGLES[index]
				var point := corners[corner]
				var uv: Vector2 = Rig.CORNER_UVS[corner]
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
