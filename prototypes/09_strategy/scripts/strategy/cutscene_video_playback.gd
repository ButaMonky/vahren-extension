# 動画ファイルの物の絵を取り出す。読み方は2つ。
# - 元の動画（MP4 など）をそのまま：GDE GoZen（addons/gde_gozen、FFmpeg を使う GDExtension）で、帯の時刻のコマを読む。
# - 取り込み時に作った Ogg Theora（.ogv）：Godot 標準の VideoStreamPlayer。GoZen が無い環境と透過つき動画はこちら。
# どちらも、帯の時刻から求めた動画内のコマに合わせる。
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
# GoZen のコマ（Y・U・V・透明度の別々の絵）を、色の絵に直す。帯の絵の大きさ以外の詰め物は読まない。
const YUV_SHADER := """
shader_type canvas_item;
uniform sampler2D y_data;
uniform sampler2D u_data;
uniform sampler2D v_data;
uniform sampler2D a_data;
uniform vec2 resolution;
uniform vec4 color_profile;
uniform bool full_color;
uniform bool has_alpha;
void fragment() {
	float luma_width = float(textureSize(y_data, 0).x);
	vec2 luma_uv = vec2(min(UV.x * resolution.x / luma_width, (resolution.x - 0.5) / luma_width), UV.y);
	float chroma_width = float(textureSize(u_data, 0).x);
	float visible = abs(chroma_width - luma_width) < 1.0 ? resolution.x : ceil(resolution.x * 0.5);
	vec2 chroma_uv = vec2(min(UV.x * visible / chroma_width, (visible - 0.5) / chroma_width), UV.y);
	vec3 yuv = vec3(texture(y_data, luma_uv).r, texture(u_data, chroma_uv).r, texture(v_data, chroma_uv).r);
	if (full_color) {
		yuv.yz -= 0.5;
	} else {
		yuv = (yuv - vec3(16.0, 128.0, 128.0) / 255.0) * vec3(255.0 / 219.0, 255.0 / 224.0, 255.0 / 224.0);
	}
	COLOR = vec4(yuv.x + yuv.z * color_profile.x, yuv.x - yuv.y * color_profile.y - yuv.z * color_profile.z,
		yuv.x + yuv.y * color_profile.w, has_alpha ? texture(a_data, luma_uv).r : 1.0);
}
"""
# GoZen の読み取り部品の名前（GDExtension が無いと、この名前のクラスは無い）。
const DIRECT_CLASS := &"GoZenVideo"
# 再生中に、この数までのコマは順に読み進める。より先や後ろへはシークする。
const MAX_STEP_FRAMES := 30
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
var _yuv_shader: Shader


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
	var fps := maxf(float(video.get("fps", 30.0)), 0.001)
	var at := time_in_video(float(frame.get("offset", 0.0)), float(video.get("duration", 0.0)), fps, bool(video.get("loop", false)))
	var index := int(floorf(at * fps + 0.000001))
	var id := String(frame.get("id", source))
	if is_direct(source):
		return _direct_art(id, source, size, index)
	var entry := _player(id, source, bool(video.get("alpha", false)), size)
	if entry.is_empty():
		return {}
	var player: VideoStreamPlayer = entry.player
	entry.used = Time.get_ticks_msec()
	# 帯の絵はコマが変わるときだけ描き直されるので、遅い動画では次に呼ばれるまで間が空く。
	entry.idle_msec = maxi(IDLE_MSEC, ceili(3000.0 / fps))
	if not player.is_inside_tree():
		return {}
	if not player.is_playing():
		player.play()
	player.loop = bool(video.get("loop", false))
	var rate := float(video.get("rate", 1.0))
	# 下見の速度を変えているあいだは、.ogv の再生器もその速さで進める（#1210）。
	var host_speed: Variant = _host.get("preview_speed")
	if host_speed != null:
		rate *= float(host_speed)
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


# .ogv 以外は元の動画として GoZen で読む。
static func is_direct(source: String) -> bool:
	return source.get_extension().to_lower() != "ogv"


# この環境で元の動画をそのまま読めるか（GDE GoZen の GDExtension が読み込まれているか）。
static func direct_available() -> bool:
	return ClassDB.class_exists(DIRECT_CLASS)


# 元の動画を GoZen で開く。開けなければ null。取り込みのワーカースレッドからも呼べる。
static func open_direct(path: String) -> Object:
	if not direct_available() or not FileAccess.file_exists(path):
		return null
	var reader: Object = ClassDB.instantiate(DIRECT_CLASS)
	if reader == null:
		return null
	reader.call("disable_debug")
	if int(reader.call("open", path)) != OK or not bool(reader.call("is_open")):
		return null
	return reader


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


# 試験用：元の動画をそのまま読んでいる帯の、今のコマ番号。無ければ -1。
func direct_frame(id: String) -> int:
	var entry: Dictionary = _players.get(id, {})
	return int(entry.get("frame", -1)) if entry.has("reader") else -1


func is_running(id: String) -> bool:
	var entry: Dictionary = _players.get(id, {})
	return not entry.is_empty() and is_instance_valid(entry.player) and entry.player.is_playing() and not entry.player.paused


# GoZen で目的のコマを読み、Y・U・V の絵を更新して、色に直した絵を返す。
func _direct_art(id: String, source: String, size: Vector2, index: int) -> Dictionary:
	var entry: Dictionary = _players.get(id, {})
	if entry.is_empty() or entry.source != source or not entry.has("reader"):
		if not entry.is_empty():
			_free(id)
		if _players.size() >= MAX_PLAYERS:
			_free_oldest()
		entry = _open_direct_entry(id, source, size)
		if entry.is_empty():
			return {}
		_players[id] = entry
	entry.used = Time.get_ticks_msec()
	var reader: Object = entry.reader
	var last := maxi(int(entry.frames) - 1, 0)
	index = clampi(index, 0, last)
	if index != int(entry.frame):
		_direct_goto(entry, index)
	var texture: Texture2D = entry.composed.get_texture()
	if texture == null or not is_instance_valid(reader):
		return {}
	return {"index": index, "texture": texture, "region": Rect2(Vector2.ZERO, size), "foot": size * 0.5}


func _open_direct_entry(id: String, source: String, size: Vector2) -> Dictionary:
	var path := source if source.is_absolute_path() else Rig.image_path(SOURCE_BASE, source)
	if not path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	var reader := open_direct(path)
	if reader == null:
		return {}
	var textures := {}
	for plane in ["y", "u", "v", "a"]:
		var picture: Image = reader.call("get_%s_data" % plane) if plane != "a" or bool(reader.call("get_has_alpha")) \
			else Image.create_empty(2, 2, false, Image.FORMAT_R8)
		if picture == null or picture.is_empty():
			picture = Image.create_empty(2, 2, false, Image.FORMAT_R8)
		textures[plane] = ImageTexture.create_from_image(picture)
	var material := ShaderMaterial.new()
	if _yuv_shader == null:
		_yuv_shader = Shader.new()
		_yuv_shader.code = YUV_SHADER
	material.shader = _yuv_shader
	for plane: String in textures:
		material.set_shader_parameter("%s_data" % plane, textures[plane])
	material.set_shader_parameter("resolution", Vector2(reader.call("get_actual_resolution")))
	material.set_shader_parameter("full_color", bool(reader.call("is_full_color_range")))
	material.set_shader_parameter("has_alpha", bool(reader.call("get_has_alpha")))
	material.set_shader_parameter("color_profile", _color_profile(String(reader.call("get_color_profile"))))
	var surface := _surface(size, material)
	return {"id": id, "source": source, "reader": reader, "textures": textures, "composed": surface,
		"frames": int(reader.call("get_frame_count")), "frame": -1, "used": Time.get_ticks_msec(),
		"alpha": bool(reader.call("get_has_alpha")), "size": size, "player": null}


# 少し先なら順に読み進め、離れた所や後ろへはシークする。
func _direct_goto(entry: Dictionary, index: int) -> void:
	var reader: Object = entry.reader
	var current := int(entry.frame)
	var read := false
	if current >= 0 and index > current and index - current <= MAX_STEP_FRAMES:
		read = true
		for step in range(current + 1, index + 1):
			if not bool(reader.call("next_frame", step != index)):
				read = false
				break
	if not read:
		read = int(reader.call("seek_frame", index)) == OK
	if not read:
		return
	entry.frame = index
	var textures: Dictionary = entry.textures
	for plane in ["y", "u", "v"] + (["a"] as Array if bool(entry.alpha) else []):
		var picture: Image = reader.call("get_%s_data" % plane)
		var texture: ImageTexture = textures[plane]
		if picture == null or picture.is_empty():
			continue
		if Vector2i(texture.get_size()) == picture.get_size():
			texture.update(picture)
		else:
			texture.set_image(picture)
	entry.composed.render_target_update_mode = SubViewport.UPDATE_ONCE


static func _color_profile(name: String) -> Vector4:
	match name:
		"bt2020":
			return Vector4(1.4746, 0.16455, 0.57135, 1.8814)
		"bt470bg", "smpte170m", "bt470m":
			return Vector4(1.402, 0.344136, 0.714136, 1.772)
	return Vector4(1.5748, 0.1873, 0.4681, 1.8556)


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
func _compose(_player: VideoStreamPlayer, size: Vector2) -> SubViewport:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ALPHA_SHADER
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("rows", size.y / (size.y + STRIP_ROWS))
	var surface := _surface(size, material)
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return surface


# 素材の絵（TextureRect）をシェーダーで描き直して、帯の絵として使う小さな画面。
func _surface(size: Vector2, material: ShaderMaterial) -> SubViewport:
	var surface := SubViewport.new()
	surface.name = &"CutsceneVideoAlpha"
	surface.size = Vector2i(size)
	surface.transparent_bg = true
	surface.disable_3d = true
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	var plate := TextureRect.new()
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.size = size
	# 白い1枚を貼っておき、色はシェーダーが素材から読む（Theora の透過では動画の絵に差し替える）。
	var blank := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	blank.fill(Color.WHITE)
	plate.texture = ImageTexture.create_from_image(blank)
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
