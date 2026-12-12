# 演出のドロップ経路に透過GIFと音声つきMP4を渡し、保存と移設まで確かめる。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Media := preload("res://scripts/strategy/cutscene_media_import.gd")
const GIF_FIXTURE := "R0lGODlhCAAIAIEAAAAAAP8AAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQJCgAAACwAAAAACAAIAAAIGAABCBxIsODAAAgDEEyo8GDChQ8NSiQYEAAh+QQJHgAAACwCAAIABAAEAIEAAAAA/wAAAAAAAAAICQADCBxIsGCAgAA7"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _tools_available():
		print("GIF・動画の取り込み試験には FFmpeg と ffprobe が必要です。")
		quit(int(OS.get_environment("VAHREN_REQUIRE_MEDIA_IMPORT") == "1"))
		return
	var folder := ProjectSettings.globalize_path("user://media-drop-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var gif := folder.path_join("透過する絵.gif")
	var video := folder.path_join("音のある動画.mp4")
	var png := folder.path_join("いつもの画像.png")
	var bad := folder.path_join("壊れた.gif")
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK and _make_inputs(gif, video, png, bad),
			"透過GIF、音声つきMP4、PNG、壊れたファイルを用意"):
		_finish()
		return
	root.size = Vector2i(1920, 1080)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.edit_shot({"duration": 0.25, "tracks": []})
	await _point_at_editor(editor)
	root.files_dropped.emit(PackedStringArray([png, gif, video]))
	root.canvas_transform = Transform2D.IDENTITY
	if not await _wait_import(editor):
		_finish()
		return
	var shot: Dictionary = editor.shot
	if not _check(Cuts.validate(shot).is_empty() and shot.tracks.size() == 4,
			"1回で映像と音を追加 %s / %s / %d" % [Cuts.validate(shot), editor._track_status.text, shot.tracks.size()]):
		_finish()
		return
	var gif_track: Dictionary = shot.tracks[1]
	var video_track: Dictionary = shot.tracks[2]
	var audio_track: Dictionary = shot.tracks[3]
	_check(shot.tracks[0].kind == "portrait" and is_equal_approx(shot.tracks[0].end, 0.25)
		and gif_track.kind == Cuts.FRAME_CLIP and video_track.kind == Cuts.FRAME_CLIP and audio_track.kind == "audio",
		"PNGの動作を保ち、動く画像と音に既存の帯を使う")
	_check(gif_track.frame_clip.durations_ms == [100.0, 300.0] and is_equal_approx(gif_track.end, 0.4),
		"GIFの100ms、300msと帯の長さを保つ %s / %s" % [gif_track.frame_clip.durations_ms, gif_track.end])
	_check(is_equal_approx(video_track.end, 0.5) and is_equal_approx(video_track.start, audio_track.start)
		and video_track.end >= audio_track.end - 0.05 and shot.duration >= video_track.end,
		"動画の元の時間を収め、映像と音が同じ位置から始まる")
	var first := Image.load_from_file(gif_track.frame_clip.images[0].source)
	var second := Image.load_from_file(gif_track.frame_clip.images[1].source)
	_check(first != null and second != null and first.get_pixel(0, 0).a < 0.01 and second.get_pixel(0, 0).a < 0.01
		and first.get_pixel(3, 3).r > 0.9 and second.get_pixel(3, 3).g > 0.9,
		"透過と赤・緑のコマを維持する")
	_check(_gif_frame(editor, 0.07) == 0 and _gif_frame(editor, 0.13) == 1 and _gif_frame(editor, 0.07) == 0,
		"下見のシークと逆シークで指定時刻のコマに戻る")
	var audio := AudioStreamWAV.load_from_file(audio_track.source)
	_check(audio != null and audio.mix_rate == 48000 and audio.get_length() >= 0.45, "動画の音声を既存プレーヤーで開ける")
	_check(audio != null and _peak(audio, 0.02, 0.08) < 0.002 and _peak(audio, 0.22, 0.29) > 0.06,
		"元動画の音が遅れて始まる位置をPCMで保つ")
	_check(editor.undo_edit() and editor.shot.tracks.is_empty() and editor.redo_edit()
		and editor.shot.tracks.size() == 4, "1回の取り消しとやり直しでドロップ全体を復元する")
	var before: Dictionary = editor.shot.duplicate(true)
	editor._import_dropped_media(PackedStringArray([png, bad]))
	if await _wait_import(editor):
		_check(editor.shot == before, "壊れたGIFを混ぜたドロップでは帯を部分追加しない")
	var import_folders := DirAccess.get_directories_at("user://cutscene_imports")
	editor._import_dropped_media(PackedStringArray([gif]))
	editor.edit_shot({"duration": 1.0, "tracks": []})
	if await _wait_import(editor):
		_check(editor.shot.tracks.is_empty(), "変換中に別の場面へ移動しても入れ先を取り違えない")
		_check(DirAccess.get_directories_at("user://cutscene_imports") == import_folders,
			"場面を切り替えると採用しなかった素材を回収する")
	editor.edit_shot(before.duplicate(true))
	_trim_media(editor)
	_verify_portable(folder, editor.shot, gif, video)
	editor.queue_free()
	await create_timer(0.20).timeout
	_finish()


# 既存の切り詰めボタンで素材の両端を編集し、コマと編集履歴を確かめる。
func _trim_media(editor: Control) -> void:
	var gif_id: String = editor.shot.tracks[1].id
	var video_id: String = editor.shot.tracks[2].id
	editor.select_track(1)
	editor.seek(0.12)
	if not _check(not editor._trim_start.disabled, "GIFの開始を再生位置まで切り詰められる"):
		return
	editor._trim_start.pressed.emit()
	_check(editor.shot.tracks[1].id == gif_id and is_equal_approx(editor.shot.tracks[1].start, 0.12)
		and _gif_frame(editor, 0.07) == -1 and _gif_frame(editor, 0.13) == 1,
		"GIFの前を落としても、残した部分は元の2コマ目から表示する")
	_check(editor.undo_edit() and _gif_frame(editor, 0.07) == 0
		and editor.redo_edit() and _gif_frame(editor, 0.07) == -1
		and _gif_frame(editor, 0.13) == 1, "GIFの開始位置と再生コマをUndo/Redoで戻せる")
	editor.select_track(2)
	editor.seek(0.32)
	if not _check(not editor._trim_end.disabled, "動画の終了を再生位置まで切り詰められる"):
		return
	editor._trim_end.pressed.emit()
	_check(editor.shot.tracks[2].id == video_id and is_equal_approx(editor.shot.tracks[2].end, 0.32)
		and float(editor.shot.tracks[3].end) > 0.32, "動画の帯だけの終了を切り詰める")


# OS ドロップと同じ窓のシグナルを送れるよう内部ポインターを合わせる。
func _point_at_editor(editor: Control) -> void:
	await process_frame
	var point := editor.get_global_rect().get_center()
	if DisplayServer.get_name() == "headless":
		root.canvas_transform = Transform2D(0.0, -point)
		point = Vector2.ZERO
	else:
		root.warp_mouse(point)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await process_frame


func _tools_available() -> bool:
	for tool: String in ["ffmpeg", "ffprobe"]:
		if OS.execute(tool, ["-version"], [], true) != 0:
			return false
	return true


func _make_inputs(gif: String, video: String, png: String, bad: String) -> bool:
	var file := FileAccess.open(gif, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(Marshalls.base64_to_raw(GIF_FIXTURE))
	file.close()
	file = FileAccess.open(bad, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string("invalid GIF")
	file.close()
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	return image.save_png(png) == OK and OS.execute("ffmpeg", ["-hide_banner", "-loglevel", "error", "-nostdin",
		"-f", "lavfi", "-i", "color=c=red:s=32x24:r=10:d=0.5",
		"-itsoffset", "0.15", "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=0.35",
		"-c:v", "mpeg4", "-c:a", "aac", "-shortest", video], [], true) == 0


func _wait_import(editor: Control) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while editor.get("_media_import_thread") != null and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(editor.get("_media_import_thread") == null, "取り込みを画面の更新を止めずに完了する")


func _gif_frame(editor: Control, seconds: float) -> int:
	editor.seek(seconds)
	for frame: Dictionary in editor._canvas._pose.get("portraits", []):
		if frame.get("frame_clip", {}).get("name") in ["透過する絵", "透過する絵.gif"]:
			return int(editor._canvas._frame_clip_art(frame).get("index", -1))
	return -1


func _verify_portable(folder: String, shot: Dictionary, gif: String, video: String) -> bool:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "media", "name": "素材取り込みの試験", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "done"},
		{"id": "done", "kind": "end", "text": "終わり"},
	]}]
	data.intro_events = {"blue": "media"}
	var doc := Document.new()
	doc.begin_trial_edit(data, {})
	var path := folder.path_join("作品.json")
	var exported := folder.path_join("書き出し")
	var package := folder.path_join("移した作品")
	var readback := Document.new()
	if not _check(doc.save(path) == OK and readback.open(path) == OK
			and readback.export_portable(exported) == OK,
			"通常保存、再読込、素材を同梱した書き出し " + str(readback.problem)):
		return false
	var tracks_before: Array = shot.tracks
	var gif_cache: String = String(tracks_before[1].frame_clip.images[0].source).get_base_dir()
	var video_cache: String = String(tracks_before[2].frame_clip.images[0].source).get_base_dir()
	Media.discard(gif_cache)
	Media.discard(video_cache)
	if not _check(DirAccess.rename_absolute(gif, gif + ".offline") == OK
		and DirAccess.rename_absolute(video, video + ".offline") == OK
		and DirAccess.rename_absolute(exported, package) == OK
		and not DirAccess.dir_exists_absolute(gif_cache) and not DirAccess.dir_exists_absolute(video_cache),
		"元ファイル・制作側の変換データを外し、配布フォルダーを移す"):
		return false
	if not _check(readback.open(package.path_join("シナリオ.json")) == OK,
			"書き出した作品を元のGIF・動画なしで開く " + str(readback.problem)):
		return false
	var tracks: Array = readback.data.events[0].nodes[0].shot.tracks
	_check(is_equal_approx(tracks[1].start, 0.12) and is_equal_approx(tracks[2].end, 0.32),
		"移設後もGIFの開始位置と動画の終了位置を保つ")
	var png: String = tracks[1].frame_clip.images[0].source
	var wav: String = tracks[3].source
	if not _check(png.begins_with(package) and wav.begins_with(package)
			and Image.load_from_file(png) != null and AudioStreamWAV.load_from_file(wav) != null,
			"移設版の既存画像と音声の読み込みで素材を開く"):
		return false
	var player := Player.new()
	player.project = readback.data
	root.add_child(player)
	var played := player.begin(readback.data.events[0], {}) and player._shot_active
	if played:
		player.set_process(false)
		player._canvas.seek(0.25, true)
		played = _has_gif_frame(player._canvas, 1) and player._canvas._playing.has(tracks[3].id)
	player.queue_free()
	return _check(played, "移設した章の通常再生でGIF、動画の帯、音声を再生する")


# 移設した章のキャンバスから同じ時刻のGIF・動画を得られることを確認する。
func _has_gif_frame(canvas: Control, expected: int) -> bool:
	var clips: int = 0
	var found := false
	for frame: Dictionary in canvas._pose.get("portraits", []):
		if frame.has("frame_clip"):
			clips += 1
			if String(frame.frame_clip.name).begins_with("透過する絵"):
				found = int(canvas._frame_clip_art(frame).get("index", -1)) == expected
	return clips == 2 and found


# 16ビットPCMを短い区間だけ調べ、動画の音の開始位置を照合する。
func _peak(wave: AudioStreamWAV, from: float, to: float) -> float:
	if wave.format != AudioStreamWAV.FORMAT_16_BITS or not wave.stereo:
		return -1.0
	var data := wave.data
	var peak := 0.0
	for i in range(roundi(from * wave.mix_rate), roundi(to * wave.mix_rate)):
		if i * 4 + 1 < data.size():
			peak = maxf(peak, absf(float(data.decode_s16(i * 4)) / 32768.0))
	return peak


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok


func _finish() -> void:
	print("editor_cutscene_media_drop: 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
