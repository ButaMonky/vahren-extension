# 作業中の下見と戦略画面で共通の演出表示。
extends Control

const Cuts := preload("cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")
const FRAME := Vector2(1920, 1080)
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
	var world := view * Transform2D(Vector2.RIGHT * v, Vector2.DOWN * v, MID - Vector2(camera.x, camera.y) * v)
	for frame: Dictionary in _pose.backgrounds:
		var image := _texture(frame.source)
		if image == null:
			continue
		var p: Dictionary = frame.pose
		draw_set_transform_matrix(world)
		draw_texture_rect(image, Rect2(Vector2(p.x, p.y), FRAME * maxf(0, p.scale)),
			false, Color(1, 1, 1, clampf(p.opacity, 0, 1)))
	for frame: Dictionary in _pose.portraits:
		_draw_portrait(frame, world)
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

func _draw_portrait(frame: Dictionary, world: Transform2D) -> void:
	var p: Dictionary = frame.pose
	var pose_transform := world * Transform2D(deg_to_rad(p.rotation), Vector2.ONE * p.scale, 0, Vector2(p.x, p.y))
	var ink := Color(1, 1, 1, clampf(p.opacity, 0, 1))
	if not frame.source.ends_with(".json"):
		var image := _texture(frame.source)
		if image != null:
			draw_set_transform_matrix(pose_transform)
			draw_texture(image, -image.get_size() * Vector2(0.5, 1), ink)
		return
	var rig := _rig(frame.source)
	if rig.is_empty():
		return
	var callback := Rig.sample(rig, p.clip, p.get("clip_offset", frame.offset), p.facing, null, p.expression)
	var rig_path := Rig.image_path("res://data/strategy/scenario.json", frame.source)
	for part: Dictionary in callback.parts:
		var image := _texture(Rig.image_path(rig_path, part.image))
		if image == null:
			continue
		RigArt.draw_part(self, part, image, pose_transform, ink)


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
