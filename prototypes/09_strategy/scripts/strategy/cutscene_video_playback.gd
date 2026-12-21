# 動画ファイルの物の絵を、取り込み時に作った Ogg Theora（.ogv）から Godot 標準の動画再生で取り出す。
# 連番画像に展開しないので、長い動画もそのまま置ける。帯の時刻から求めた動画内の時刻に合わせ、
# 止まっている間はその時刻のコマへシークし、再生中は動画を走らせて、ずれたときだけ合わせ直す。
# 将来、元の MP4 などを直接読む部品に替えるときは、この部品と取り込み（cutscene_media_import.gd）だけを差し替える。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const SOURCE_BASE := "res://data/strategy/scenario.json"

# 透過つき動画は横に2倍の大きさで、左に色、右に透明度（明るさ）を並べて保存している。
const ALPHA_SHADER := """
shader_type canvas_item;
uniform float rows = 1.0;
void fragment() {
	vec2 uv = vec2(UV.x * 0.5, UV.y * rows);
	vec3 color = texture(TEXTURE, uv).rgb;
	float alpha = texture(TEXTURE, uv + vec2(0.5, 0.0)).g;
	COLOR = vec4(color, clamp(alpha, 0.0, 1.0));
}
"""
# 絵の下に足した、描かない帯の高さ（cutscene_media_import.gd の変換を参照）。
const STRIP_ROWS := 16
# そのうち上の黒い余白の高さ。絵の縁がにじんでも、点が見えないようにする。
const STRIP_GAP := 8
# 再生中に許すずれ（秒）。これより大きくずれたらシークで合わせ直す。
const PLAYING_DRIFT := 0.2
# 描かれないまま、この時間（ミリ秒）がたった動画は止める。
const IDLE_MSEC := 600
# 使われなくなった再生器を残しておく上限。
const MAX_PLAYERS := 8

var _host: Node
var _players := {}
var _shader: Shader


func _init(host: Node) -> void:
	_host = host


# 帯の設定（frame.video）と、帯の時計から求めた位置（frame.offset）から、描く絵を返す。
# 戻り値は _frame_clip_art と同じ形（texture・region・foot・index）。
func art(frame: Dictionary, playing: bool) -> Dictionary:
	var video: Dictionary = frame.get("video_stream", {})
	var source := String(video.get("stream", ""))
	var size := Vector2(float(video.get("width", 0)), float(video.get("height", 0)))
	if source.is_empty() or size.x < 1.0 or size.y < 1.0:
		return {}
	var entry := _player(String(frame.get("id", source)), source, bool(video.get("alpha", false)), size)
	if entry.is_empty():
		return {}
	var player: VideoStreamPlayer = entry.player
	var fps := maxf(float(video.get("fps", 30.0)), 0.001)
	var at := time_in_video(float(frame.get("offset", 0.0)), float(video.get("duration", 0.0)), fps, bool(video.get("loop", false)))
	var index := int(floorf(at * fps + 0.000001))
	entry.used = Time.get_ticks_msec()
	# 帯の絵はコマが変わるときだけ描き直されるので、遅い動画では次に呼ばれるまで間が空く。
	entry.idle_msec = maxi(IDLE_MSEC, ceili(3000.0 / fps))
	if not player.is_inside_tree():
		return {}
	if not player.is_playing():
		player.play()
	player.loop = bool(video.get("loop", false))
	var rate := float(video.get("rate", 1.0))
	if playing and rate > 0.0:
		player.speed_scale = rate
		player.paused = false
		var drift := absf(player.stream_position - at)
		if entry.get("index", -1) < 0 or drift > maxf(PLAYING_DRIFT, 2.0 / fps):
			_seek(entry, (index + 0.5) / fps)
	else:
		player.paused = true
		if entry.get("index", -1) != index:
			_seek(entry, (index + 0.5) / fps)
	entry.index = index
	var texture: Texture2D = player.get_video_texture()
	if entry.composed != null:
		var plate: TextureRect = entry.composed.get_child(0)
		if plate.texture != texture:
			plate.texture = texture
		texture = entry.composed.get_texture()
	if texture == null:
		return {}
	var foot := Vector2(size.x * 0.5, size.y * 0.5)
	return {"index": index, "texture": texture, "region": Rect2(Vector2.ZERO, size), "foot": foot}


# 帯の位置（秒）を、動画の中の時刻へ直す。ループしないときは最後のコマで止める。
static func time_in_video(offset: float, duration: float, fps: float, loop: bool) -> float:
	if duration <= 0.0:
		return maxf(offset, 0.0)
	if loop:
		return fposmod(offset, duration)
	return clampf(offset, 0.0, maxf(duration - 0.5 / fps, 0.0))


# 描かれなくなった動画は止めておく。再生中に別の帯へ移っても、裏で回り続けない。
func idle() -> void:
	var now := Time.get_ticks_msec()
	for key: String in _players:
		var entry: Dictionary = _players[key]
		if now - int(entry.used) > int(entry.get("idle_msec", IDLE_MSEC)) and is_instance_valid(entry.player) \
				and not entry.player.paused:
			entry.player.paused = true


# 場面に無くなった帯の再生器を片付ける。
func keep_only(ids: Dictionary) -> void:
	for key: String in _players.keys():
		if not ids.has(key):
			_free(key)


func clear() -> void:
	for key: String in _players.keys():
		_free(key)


func player_count() -> int:
	return _players.size()


# 試験用：帯の再生器の今の位置（秒）。無ければ -1。
func position_of(id: String) -> float:
	var entry: Dictionary = _players.get(id, {})
	if entry.is_empty() or not is_instance_valid(entry.player):
		return -1.0
	return entry.player.stream_position


func is_running(id: String) -> bool:
	var entry: Dictionary = _players.get(id, {})
	return not entry.is_empty() and is_instance_valid(entry.player) and entry.player.is_playing() and not entry.player.paused


func _seek(entry: Dictionary, seconds: float) -> void:
	var player: VideoStreamPlayer = entry.player
	player.stream_position = seconds


func _player(id: String, source: String, alpha: bool, size: Vector2) -> Dictionary:
	var entry: Dictionary = _players.get(id, {})
	if not entry.is_empty() and entry.source == source and entry.alpha == alpha and entry.size == size \
			and is_instance_valid(entry.player):
		return entry
	if not entry.is_empty():
		_free(id)
	# 作品の素材と同じく、相対の場所はシナリオのデータの場所から数える。
	var path := source if source.is_absolute_path() else Rig.image_path(SOURCE_BASE, source)
	if not path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path):
		return {}
	if _players.size() >= MAX_PLAYERS:
		_free_oldest()
	var stream := VideoStreamTheora.new()
	stream.file = path
	var player := VideoStreamPlayer.new()
	player.name = &"CutsceneVideo"
	player.visible = false
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.stream = stream
	# 音は取り込み時に別の WAV にして、ほかの音声帯と同じ仕組みで鳴らす（.ogv には音を入れていない）。
	player.volume = 0.0
	entry = {"id": id, "source": source, "alpha": alpha, "size": size, "player": player,
		"composed": null, "used": Time.get_ticks_msec(), "index": -1}
	_host.add_child(player, false, Node.INTERNAL_MODE_BACK)
	if alpha:
		entry.composed = _compose(player, size)
	_players[id] = entry
	return entry


# 色と透明度を並べた絵を、透過つきの1枚へ合成する小さな画面を作る。
func _compose(player: VideoStreamPlayer, size: Vector2) -> SubViewport:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ALPHA_SHADER
	var surface := SubViewport.new()
	surface.name = &"CutsceneVideoAlpha"
	surface.size = Vector2i(size)
	surface.transparent_bg = true
	surface.disable_3d = true
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var plate := TextureRect.new()
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.size = size
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("rows", size.y / (size.y + STRIP_ROWS))
	plate.material = material
	surface.add_child(plate)
	_host.add_child(surface, false, Node.INTERNAL_MODE_BACK)
	return surface


func _free_oldest() -> void:
	var oldest := ""
	var used := 0
	for key: String in _players:
		if oldest.is_empty() or int(_players[key].used) < used:
			oldest = key
			used = int(_players[key].used)
	if not oldest.is_empty():
		_free(oldest)


func _free(id: String) -> void:
	var entry: Dictionary = _players.get(id, {})
	_players.erase(id)
	if not entry.is_empty() and is_instance_valid(entry.player):
		entry.player.stop()
		entry.player.queue_free()
	if not entry.is_empty() and entry.composed != null and is_instance_valid(entry.composed):
		entry.composed.queue_free()
