# 動画ファイルを連番画像に展開せず、動画のまま取り込んで再生できることを、2つの読み方で確かめる。
# - そのまま：GDE GoZen で元の MP4 を読む（変換しない）。
# - 変換：GoZen が無い環境と透過つき動画の .ogv（Ogg Theora）。
# 取り込み：MP4（音声つき）・30秒を超える動画・透過 WebM・奇数の大きさ。描画：止めた位置のコマ、再生位置・再生速度・
# ループ、終わりの後は最後のコマ、透過、再生中に動画が進むこと、書き出し、場面から消えた帯の片付け。
# 試験で使う動画は、すべて試験の中で FFmpeg の合成映像から作る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Media := preload("res://scripts/strategy/cutscene_media_import.gd")
const VideoObject := preload("res://scripts/strategy/cutscene_video_object.gd")
const Playback := preload("res://scripts/strategy/cutscene_video_playback.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")

const TOLERANCE := 40
const CENTER := Vector2(960, 540)
# コマ番号を4で割った余りごとの色（0:赤 1:緑 2:青 3:白）。
const COLORS := [Color8(230, 20, 20), Color8(20, 230, 20), Color8(20, 20, 230), Color8(230, 230, 230)]

var passed := 0
var failed := 0
var canvas: Control
var folder := ""
var imported: Array[String] = []
var mode := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var tools := OS.execute("ffmpeg", ["-version"], [], true) == 0 and OS.execute("ffprobe", ["-version"], [], true) == 0
	if not tools:
		print("ffmpeg・ffprobe がないため動画の試験を省略")
		_check(OS.get_environment("VAHREN_REQUIRE_MEDIA_IMPORT") != "1", "動画の取り込みに必要なツール")
		_finish()
		return
	folder = ProjectSettings.globalize_path("user://video-stream-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var colorful := "geq=r='if(eq(mod(N\\,4)\\,0)+eq(mod(N\\,4)\\,3)\\,230\\,20)':g='if(eq(mod(N\\,4)\\,1)+eq(mod(N\\,4)\\,3)\\,230\\,20)':b='if(eq(mod(N\\,4)\\,2)+eq(mod(N\\,4)\\,3)\\,230\\,20)'"
	var made := _ffmpeg(["-f", "lavfi", "-i", "color=c=black:s=64x48:r=10:d=4," + colorful,
		"-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=4",
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", folder.path_join("色が変わる.mp4")])
	made = _ffmpeg(["-f", "lavfi", "-i", "color=c=black:s=160x90:r=5:d=35," + colorful,
		"-c:v", "libx264", "-pix_fmt", "yuv420p", folder.path_join("長い.mp4")]) and made
	made = _ffmpeg(["-f", "lavfi", "-i", "color=c=red:s=64x48:r=10:d=1,format=yuva420p,geq=r='255':g='0':b='0':a='if(lt(X\\,32)\\,0\\,255)'",
		"-c:v", "libvpx-vp9", "-auto-alt-ref", "0", folder.path_join("透過.webm")]) and made
	made = _ffmpeg(["-f", "lavfi", "-i", "color=c=0x14e614:s=64x48:r=10:d=3", "-c:v", "libx264", "-pix_fmt", "yuv420p",
		folder.path_join("止まった絵.mp4")]) and made
	made = _ffmpeg(["-f", "lavfi", "-i", "color=c=blue:s=33x25:r=10:d=1", "-c:v", "libx264", "-pix_fmt", "yuv444p",
		folder.path_join("奇数.mp4")]) and made
	_check(made, "試験用の動画を作る")
	if not made:
		_finish()
		return
	_check(Playback.direct_available(), "GoZen（元の動画をそのまま読む部品）を読み込める")
	for direct in ([true, false] if Playback.direct_available() else [false]):
		Media.prefer_direct = direct
		mode = "そのまま" if direct else "変換"
		await _exercise(direct)
	Media.prefer_direct = true
	for path in imported:
		Media.discard(path)
		_check(not DirAccess.dir_exists_absolute(path), "取り込んだ動画を片付ける")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	_finish()


func _exercise(direct: bool) -> void:
	var colored := _import("色が変わる.mp4", direct)
	var long := _import("長い.mp4", direct)
	var alpha := _import("透過.webm", false)
	var odd := _import("奇数.mp4", direct)
	var still := _import("止まった絵.mp4", direct)
	if colored.is_empty() or long.is_empty() or alpha.is_empty() or odd.is_empty() or still.is_empty():
		return
	_check(colored.video.width == 64 and colored.video.height == 48 and is_equal_approx(colored.video.fps, 10.0)
		and absf(colored.duration - 4.0) < 0.15 and not colored.video.alpha and not String(colored.audio).is_empty(),
		"MP4 を動画のまま取り込む %s" % [colored.video])
	_check(absf(long.duration - 35.0) < 0.5, "30秒を超える動画も取り込める（%.2f 秒）" % long.duration)
	_check(alpha.video.alpha, "透過つき WebM は透過として取り込む")
	if not direct:
		_check(odd.video.width % 2 == 0 and odd.video.height % 2 == 0, "奇数の大きさは偶数にそろえる %s" % [odd.video])
	_sample(colored)
	_export(colored)
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _paused_frames(colored)
	# 同じ絵が続く動画でも、開いてすぐ途中へシークして絵が出る。
	_show(_track(still), 2.05)
	var unchanged: Color = (await _read([CENTER]))[0]
	_check(_near(unchanged, COLORS[1]), "同じ絵が続く動画の途中 %s" % unchanged.to_html(false))
	await _alpha(alpha)
	await _playing(long, direct)
	var videos: RefCounted = canvas.video_playback()
	canvas.present({"duration": 2.0, "tracks": []})
	_check(videos.player_count() == 0, "場面から消えた動画の再生器を片付ける")
	canvas.queue_free()
	await process_frame


func _ffmpeg(args: Array) -> bool:
	var line := PackedStringArray(["-hide_banner", "-loglevel", "error", "-nostdin", "-y"])
	line.append_array(PackedStringArray(args))
	return OS.execute("ffmpeg", line, [], true) == 0


func _import(name: String, direct: bool) -> Dictionary:
	var source := folder.path_join(name)
	var entry := Media.read(source)
	if not _check(entry.problem.is_empty() and entry.has("video"), "%s を取り込む %s" % [name, entry.problem]):
		return {}
	var files := PackedStringArray()
	if not String(entry.folder).is_empty():
		imported.append(entry.folder)
		files = DirAccess.get_files_at(entry.folder)
	_check(Array(files).all(func(file: String) -> bool: return not file.begins_with("frame_")), "%s は連番画像を作らない %s" % [name, files])
	if direct:
		_check(entry.video.stream == source and not files.has(Media.VIDEO_FILE), "%s は変換せず元の動画を使う %s" % [name, entry.video.stream])
	else:
		_check(files.has(Media.VIDEO_FILE) and entry.video.stream.get_extension() == "ogv" and FileAccess.file_exists(entry.video.stream),
			"%s は .ogv 1本にする %s" % [name, files])
	entry.source = folder.path_join(name)
	return entry


func _track(entry: Dictionary, settings := {}) -> Dictionary:
	var track := {"id": "movie", "kind": Cuts.FRAME_CLIP, "layer": 1, "start": 0.0, "end": 10.0}
	VideoObject.initialize(track, CENTER)
	VideoObject.attach(track, entry)
	track.video.merge(settings, true)
	return track


func _sample(entry: Dictionary) -> void:
	var track := _track(entry, {"audio": true, "position": 1.0, "speed": 200.0})
	var shot := {"duration": 10.0, "tracks": [track]}
	_check(Cuts.validate(shot).is_empty(), "動画の帯を検証 " + Cuts.validate(shot))
	_check(not track.has("frame_clip") and track.video.file.ends_with("色が変わる.mp4"), "元の動画ファイルの場所を残す")
	var frame := Cuts.sample(shot, 0.5)
	var portraits: Array = frame.portraits
	var ok: bool = portraits.size() == 1 and portraits[0].has("video_stream") and not portraits[0].has("frame_clip")
	_check(ok and is_equal_approx(portraits[0].offset, 2.0) and is_equal_approx(portraits[0].video_stream.rate, 2.0),
		"再生位置1秒・速度200%%で0.5秒目は動画の2秒目")
	var audio: Array = frame.get("audio", [])
	_check(audio.size() == 1 and is_equal_approx(audio[0].offset, 2.0) and is_equal_approx(audio[0].video_rate, 2.0),
		"音声付きは同じ位置・速度で音を鳴らす")
	var broken := track.duplicate(true)
	broken.video.stream = "x.png"
	_check(not Cuts.validate({"duration": 10.0, "tracks": [broken]}).is_empty(), ".ogv 以外の動画は検証で断る")


# 作品の書き出しで、取り込んだ .ogv と音声の WAV も作品のフォルダーへ運び、読み込むと元どおり開ける。
func _export(entry: Dictionary) -> void:
	var track := _track(entry, {"audio": true})
	var data := {"events": [{"id": "e", "name": "e", "nodes": [{"id": "n", "kind": "shot", "title": "n",
		"shot": {"duration": 10.0, "tracks": [track]}}]}]}
	var target := folder.path_join("書き出し")
	var written := {}
	var exporter := Assets.new()
	var result: Error = exporter.export_folder(target, data, func(path: String, payload: Dictionary) -> Error:
		written[path] = payload.duplicate(true)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return FileAccess.get_open_error()
		file.store_string(JSON.stringify(payload))
		file.close()
		return OK)
	var payload: Dictionary = written.get(target.path_join(Assets.FILE_NAME), {})
	if not _check(result == OK and not payload.is_empty(), "動画のある作品を書き出す " + exporter.problem):
		return
	var video: Dictionary = payload.events[0].nodes[0].shot.tracks[0].video
	_check(String(video.stream).begins_with(Assets.PREFIX) and String(video.stream).get_extension() == String(entry.video.stream).get_extension()
		and FileAccess.file_exists(target.path_join(String(video.stream).trim_prefix("./"))), "書き出しに動画が入る %s" % video.stream)
	_check(String(video.sound).begins_with(Assets.PREFIX) and FileAccess.file_exists(target.path_join(String(video.sound).trim_prefix("./"))),
		"書き出しに動画の音声が入る %s" % video.sound)
	var reader := Assets.new()
	reader.resolve(payload, target)
	_check(reader.problem.is_empty() and FileAccess.file_exists(payload.events[0].nodes[0].shot.tracks[0].video.stream),
		"書き出した作品を読むと動画を開ける " + reader.problem)
	for file in DirAccess.get_files_at(target.path_join("assets")):
		DirAccess.remove_absolute(target.path_join("assets").path_join(file))
	DirAccess.remove_absolute(target.path_join("assets"))
	for file in DirAccess.get_files_at(target):
		DirAccess.remove_absolute(target.path_join(file))
	DirAccess.remove_absolute(target)


func _show(track: Dictionary, at: float, playing := false) -> void:
	var shot := {"duration": 10.0, "tracks": [track]}
	if canvas.shot != shot:
		canvas.present(shot)
	canvas.seek(at, playing)


func _read(points: Array) -> Array:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _near(got: Color, expected: Color) -> bool:
	return absi(got.r8 - expected.r8) <= TOLERANCE and absi(got.g8 - expected.g8) <= TOLERANCE \
		and absi(got.b8 - expected.b8) <= TOLERANCE


func _paused_frames(entry: Dictionary) -> void:
	# [帯の時刻, 追加の設定, 期待するコマ番号, 説明]
	var cases := [
		[0.05, {}, 0, "先頭"], [1.25, {}, 12, "1.25秒"], [2.35, {}, 23, "2.35秒"], [0.15, {}, 1, "戻ってシーク"],
		[3.95, {}, 39, "最後のコマ"], [0.25, {"position": 1.0}, 12, "再生位置1秒"],
		[0.55, {"speed": 200.0, "position": 1.0}, 21, "再生速度200%"], [5.05, {"loop": true}, 10, "ループ再生"],
		[5.05, {}, 39, "終わりの後は最後のコマのまま"],
	]
	for item: Array in cases:
		_show(_track(entry, item[1]), item[0])
		var got: Color = (await _read([CENTER]))[0]
		var expected: Color = COLORS[int(item[2]) % 4]
		_check(_near(got, expected), "%s：コマ%d の色 %s（実際 %s）" % [item[3], item[2], expected.to_html(false), got.to_html(false)])


func _alpha(entry: Dictionary) -> void:
	canvas.present({"duration": 2.0, "tracks": []})
	canvas.seek(0.0)
	var background: Color = (await _read([CENTER]))[0]
	_show(_track(entry), 0.2)
	var points: Array = await _read([CENTER + Vector2(-20, 0), CENTER + Vector2(20, 0)])
	_check(_near(points[0], background), "透明な所は後ろが見える %s / %s" % [points[0].to_html(false), background.to_html(false)])
	_check(_near(points[1], Color8(255, 0, 0)), "不透明な所は動画の色 %s" % points[1].to_html(false))


func _playing(entry: Dictionary, direct: bool) -> void:
	var track := _track(entry, {"position": 20.0})
	var start := Time.get_ticks_msec()
	var at := 0.0
	while at < 0.8:
		at = (Time.get_ticks_msec() - start) / 1000.0
		_show(track, at, true)
		await process_frame
	var videos: RefCounted = canvas.video_playback()
	if direct:
		# そのまま読む動画は帯の時刻のコマを順に読み進める（5fps なので 20.8 秒目は 104 コマ目の前後）。
		var frame: int = videos.direct_frame("movie")
		_check(absi(frame - floori((20.0 + at) * 5.0)) <= 1, "再生中に帯の時刻のコマへ進む（%d）" % frame)
		_show(track, 0.1)
		await _read([])
		_check(videos.direct_frame("movie") == 100, "止めるとその位置のコマ（%d）" % videos.direct_frame("movie"))
		return
	_check(videos.is_running("movie"), "再生中は動画が自分で進む")
	var position: float = videos.position_of("movie")
	_check(absf(position - (20.0 + at)) < 0.5, "再生中の位置が帯の時刻に合う（%.2f / %.2f）" % [position, 20.0 + at])
	_show(track, 0.1)
	await process_frame
	_check(not videos.is_running("movie") and absf(videos.position_of("movie") - 20.1) < 0.25, "止めるとその位置で止まる")
	_check(is_equal_approx(Playback.time_in_video(40.0, 35.0, 5.0, true), 5.0)
		and is_equal_approx(Playback.time_in_video(40.0, 35.0, 5.0, false), 34.9), "動画の中の時刻の計算")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", "［%s］" % mode if not mode.is_empty() else "", label)
	return ok


func _finish() -> void:
	print("動画をそのまま再生 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))
