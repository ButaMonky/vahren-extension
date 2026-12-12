# 演出に画像・動画・音声を取り込み、編集、保存と移設まで確かめる。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const ProjectEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Media := preload("res://scripts/strategy/cutscene_media_import.gd")
const GIF_FIXTURE := "R0lGODlhCAAIAIEAAAAAAP8AAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQJCgAAACwAAAAACAAIAAAIGAABCBxIsODAAAgDEEyo8GDChQ8NSiQYEAAh+QQJHgAAACwCAAIABAAEAIEAAAAA/wAAAAAAAAAICQADCBxIsGCAgAA7"
const CONVERTED_AUDIO := [["flac", "flac"], ["aac", "aac"], ["m4a", "aac"], ["opus", "libopus"], ["aiff", "pcm_s16be"]]
const DIRECT_AUDIO := [["wav", "pcm_s16le"], ["ogg", "libvorbis"], ["mp3", "libmp3lame"]]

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
	var chooser_audio := folder.path_join("選び直した音.flac")
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK and _make_inputs(gif, video, png, bad),
			"透過GIF、音声つきMP4、PNG、壊れたファイルを用意"):
		_finish()
		return
	var audio_paths := _make_audio_inputs(folder)
	var audio_count := CONVERTED_AUDIO.size() + DIRECT_AUDIO.size()
	if not _check(audio_paths.size() == audio_count and _make_audio_file(chooser_audio, "flac", 940),
			"追加形式とWAV・Ogg Vorbis・MP3の音声ファイルを用意"):
		_finish()
		return
	root.size = Vector2i(1920, 1080)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.edit_shot({"duration": 0.25, "tracks": []})
	await _point_at_editor(editor)
	var dropped := PackedStringArray([png, gif, video])
	dropped.append_array(audio_paths)
	root.files_dropped.emit(dropped)
	root.canvas_transform = Transform2D.IDENTITY
	if not await _wait_import(editor):
		_finish()
		return
	var shot: Dictionary = editor.shot
	if not _check(Cuts.validate(shot).is_empty() and shot.tracks.size() == 4 + audio_count,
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
	var audio_folders := _check_dropped_audio(shot.tracks.slice(4), audio_paths)
	var imported: Dictionary = editor.shot.duplicate(true)
	_check(editor.undo_edit() and editor.shot.tracks.is_empty() and editor.redo_edit()
		and editor.shot == imported, "1回の取り消しとやり直しで混在したドロップ全体を復元する")
	var before: Dictionary = editor.shot.duplicate(true)
	editor._import_dropped_media(PackedStringArray([png, bad]))
	if await _wait_import(editor):
		_check(editor.shot == before, "壊れたGIFを混ぜたドロップでは帯を部分追加しない")
	await _reject_long_audio(editor, folder.path_join("長すぎる音.flac"), audio_paths[0])
	var import_folders := DirAccess.get_directories_at("user://cutscene_imports")
	editor._import_dropped_media(PackedStringArray([gif]))
	editor.edit_shot({"duration": 1.0, "tracks": []})
	if await _wait_import(editor):
		_check(editor.shot.tracks.is_empty(), "変換中に別の場面へ移動しても入れ先を取り違えない")
		_check(DirAccess.get_directories_at("user://cutscene_imports") == import_folders,
			"場面を切り替えると採用しなかった素材を回収する")
	editor.edit_shot(before.duplicate(true))
	_trim_media(editor)
	var chosen_folder := await _choose_converted_audio(editor, chooser_audio, 4)
	if not chosen_folder.is_empty():
		audio_folders.append(chosen_folder)
	audio_paths.append(chooser_audio)
	var edited_shot: Dictionary = editor.shot.duplicate(true)
	editor.queue_free()
	await process_frame
	await _verify_portable(folder, edited_shot, gif, video, audio_paths, audio_folders)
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


# 拡張子だけでなく、形式に対応するエンコーダーで短い実音源を作る。
func _make_audio_inputs(folder: String) -> PackedStringArray:
	var paths := PackedStringArray()
	for format: Array in CONVERTED_AUDIO + DIRECT_AUDIO:
		var path := folder.path_join("単体の音_%s.%s" % [format[0], format[0]])
		if not _make_audio_file(path, format[1], 280 + 70 * paths.size()):
			return PackedStringArray()
		paths.append(path)
	return paths


# 別の周波数を与え、音声がすべて同じ内容に置き換わる誤りを見つけられるようにする。
func _make_audio_file(path: String, codec: String, frequency: int) -> bool:
	var source := "sine=frequency=%d:sample_rate=48000:duration=0.44" % frequency
	return OS.execute("ffmpeg", ["-hide_banner", "-loglevel", "error", "-nostdin",
		"-f", "lavfi", "-i", source, "-c:a", codec, path], [], true) == 0


# 合成音の長さと中身を、変換したPCMと既存の直読みの両方で確認する。
func _check_dropped_audio(tracks: Array, inputs: PackedStringArray) -> PackedStringArray:
	var folders := PackedStringArray()
	var waveform_hashes := {}
	for index in inputs.size():
		var original := inputs[index]
		var track: Dictionary = tracks[index]
		var path := ProjectSettings.globalize_path(String(track.source))
		var ext := original.get_extension()
		_check(track.kind == "audio" and track.start == 0.0 and track.name == original.get_file().get_basename(),
			"指定順に単独の音声帯を置く　" + ext)
		if index < CONVERTED_AUDIO.size():
			var wave := _converted_wave(path)
			if _check(wave != null and is_equal_approx(float(track.end), wave.get_length()),
					"音源をPCM WAVに変換し、元の長さで置く　" + ext):
				folders.append(path.get_base_dir())
				var digest := FileAccess.get_sha256(path)
				_check(not waveform_hashes.has(digest), "変換先にも音源ごとの波形が残る　" + ext)
				waveform_hashes[digest] = true
		else:
			var stream := Canvas.load_audio(path)
			_check(path == original and stream != null and stream.get_length() >= 0.4
				and is_equal_approx(float(track.end), stream.get_length()), "元形式を直接参照し、長さを保つ　" + ext)
	return folders


# 変換物は持ち運べる形式で、実際に音のあるWAVとする。
func _converted_wave(path: String) -> AudioStreamWAV:
	var cache_root := ProjectSettings.globalize_path(Media.IMPORT_ROOT) + "/"
	if not path.begins_with(cache_root) or path.get_extension().to_lower() != "wav":
		return null
	var wave := AudioStreamWAV.load_from_file(path)
	return wave if wave != null and wave.mix_rate == 48000 and wave.get_length() >= 0.4 \
		and wave.get_length() < 0.6 and _peak(wave, 0.1, 0.2) > 0.02 else null


# ファイル選択で追加形式を差し替え、指定した帯の参照だけをUndo/Redoする。
func _choose_converted_audio(editor: Control, source: String, index: int) -> String:
	editor.select_track(index)
	var before: Dictionary = editor.shot.duplicate(true)
	editor._choose_asset(editor.shot.tracks[index])
	var dialogs := editor.find_children("*", "FileDialog", false, false)
	if not _check(dialogs.size() == 1 and (dialogs[0] as FileDialog).visible, "音声帯のファイル選択を開く"):
		return ""
	var chooser := dialogs[0] as FileDialog
	_check(", ".join(chooser.filters).contains("*.flac"), "音声帯のファイル選択に追加形式がある")
	chooser.file_selected.emit(source)
	if not await _wait_import(editor):
		return ""
	var path: String = editor.shot.tracks[index].source
	var absolute := ProjectSettings.globalize_path(path)
	var expected := before.duplicate(true)
	expected.tracks[index].source = path
	var after: Dictionary = editor.shot.duplicate(true)
	if not _check(path != before.tracks[index].source and _converted_wave(absolute) != null
			and after == expected, "選んだ帯の音源だけを変換して置き換える"):
		return ""
	_check(editor.undo_edit() and editor.shot == before and editor.redo_edit()
		and editor.shot == after, "差し替えも1回で取り消し・やり直しできる")
	return absolute.get_base_dir()


# 入力が短い音源と混ざっていても、上限を超える長さは切り詰めず、一括で拒否する。
func _reject_long_audio(editor: Control, oversized: String, valid: String) -> void:
	if not _check(OS.execute("ffmpeg", ["-hide_banner", "-loglevel", "error", "-nostdin",
			"-f", "lavfi", "-i", "anullsrc=r=8000:cl=mono", "-t", "601", "-c:a", "flac",
			oversized], [], true) == 0, "小さいファイルで10分を超える音源を用意"):
		return
	var before: Dictionary = editor.shot.duplicate(true)
	var history: int = editor.get_edit_history().position
	var folders := DirAccess.get_directories_at(Media.IMPORT_ROOT)
	editor._import_dropped_media(PackedStringArray([valid, oversized]))
	if await _wait_import(editor):
		_check(editor.shot == before and editor.get_edit_history().position == history
			and DirAccess.get_directories_at(Media.IMPORT_ROOT) == folders
			and not String(editor._track_status.text).is_empty(),
			"上限を超えた音は一括で拒否し、前の変換物と履歴を残さない")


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


func _verify_portable(folder: String, shot: Dictionary, gif: String, video: String,
		audio_paths: PackedStringArray, audio_folders: PackedStringArray) -> bool:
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
	var audio_hashes := {}
	for track: Dictionary in tracks_before:
		if track.kind == "audio":
			audio_hashes[track.id] = FileAccess.get_sha256(track.source)
	var gif_cache: String = String(tracks_before[1].frame_clip.images[0].source).get_base_dir()
	var video_cache: String = String(tracks_before[2].frame_clip.images[0].source).get_base_dir()
	Media.discard(gif_cache)
	Media.discard(video_cache)
	for audio_folder in audio_folders:
		Media.discard(audio_folder)
	if not _check(DirAccess.rename_absolute(gif, gif + ".offline") == OK
		and DirAccess.rename_absolute(video, video + ".offline") == OK
		and DirAccess.rename_absolute(exported, package) == OK
		and not DirAccess.dir_exists_absolute(gif_cache) and not DirAccess.dir_exists_absolute(video_cache),
		"元ファイル・制作側の変換データを外し、配布フォルダーを移す"):
		return false
	var audio_sources_removed := true
	for audio_path in audio_paths:
		audio_sources_removed = (DirAccess.rename_absolute(audio_path, audio_path + ".offline") == OK) and audio_sources_removed
	if not _check(audio_sources_removed and Array(audio_folders).all(
			func(audio_folder: String) -> bool: return not DirAccess.dir_exists_absolute(audio_folder)),
			"直接参照の音源も変換前の音源も、制作側の変換フォルダーも外す"):
		return false
	if not _check(readback.open(package.path_join("シナリオ.json")) == OK,
			"書き出した作品を元のGIF・動画なしで開く " + str(readback.problem)):
		return false
	var tracks: Array = readback.data.events[0].nodes[0].shot.tracks
	var packaged_audio := 0
	for track: Dictionary in tracks:
		if track.kind != "audio":
			continue
		var packaged_path := String(track.source)
		if packaged_path.begins_with(package + "/") and FileAccess.get_sha256(packaged_path) == audio_hashes.get(track.id, ""):
			packaged_audio += 1
	_check(packaged_audio == audio_hashes.size(), "すべての音声帯に元の音声データを同梱する")
	_check(is_equal_approx(tracks[1].start, 0.12) and is_equal_approx(tracks[2].end, 0.32),
		"移設後もGIFの開始位置と動画の終了位置を保つ")
	var png: String = tracks[1].frame_clip.images[0].source
	var wav: String = tracks[3].source
	if not _check(png.begins_with(package) and wav.begins_with(package)
			and Image.load_from_file(png) != null and AudioStreamWAV.load_from_file(wav) != null,
			"移設版の既存画像と音声の読み込みで素材を開く"):
		return false
	if not _check(_play_packaged(readback.data), "移設した章でGIF、動画の帯、全音声帯を再生する"):
		return false
	return await _repair_packaged_gif(folder, package, tracks)


# 配布先でGIFの2コマ目だけを壊し、作者画面から直して別の配布先で再生する。
func _repair_packaged_gif(folder: String, package: String, old_tracks: Array) -> bool:
	var manifest := package.path_join("シナリオ.json")
	var broken: String = String(old_tracks[1].frame_clip.images[1].source).simplify_path()
	if not _check(broken.begins_with(package.path_join("assets") + "/") and FileAccess.file_exists(broken)
			and broken != String(old_tracks[1].frame_clip.images[0].source).simplify_path(),
			"試験用の配布フォルダーにある別々のコマだけを対象にする"):
		return false
	var file := FileAccess.open(broken, FileAccess.WRITE)
	if not _check(file != null, "配布したGIFの2コマ目だけを破損させる"):
		return false
	file.store_string("invalid PNG")
	file.close()
	var broken_hash := FileAccess.get_sha256(broken)
	var strict := Document.new()
	if not _check(strict.open(manifest) != OK and "画像を開けません" in strict.problem,
			"配布先の通常読込で破損したコマを拒む"):
		return false
	var replacement := folder.path_join("修復用のコマ.png")
	var repaired_size := Vector2i(11, 9)
	var image := Image.create_empty(repaired_size.x, repaired_size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.CYAN)
	if not _check(image.save_png(replacement) == OK, "元のコマと異なる修復用PNGを保存する"):
		return false
	var project := ProjectEditor.new()
	root.add_child(project)
	await process_frame
	project._load(manifest)
	await process_frame
	await process_frame
	var repaired := false
	if _check(project.doc.repairing_assets, "作者画面で配布版を修復用に開く"):
		var track_id: String = old_tracks[1].id
		var issues := Inspector.inspect(project.doc.data, project.doc._portable_root)
		_check(issues.any(func(issue: Dictionary) -> bool: return _is_second_frame(issue, track_id)),
			"通常の作品検査にも同じコマが出る")
		if await _replace_second_frame(project, track_id, replacement):
			var tracks: Array = project.doc.data.events[0].nodes[0].shot.tracks
			var expected: Array = old_tracks.duplicate(true)
			expected[1].frame_clip.images[1].source = replacement
			_check(tracks == expected and FileAccess.get_sha256(broken) == broken_hash,
				"2コマ目の参照だけを差し替え、切り詰めと隣の帯を保つ")
			repaired = await _verify_repaired_package(project, folder, package, replacement, repaired_size)
	if is_instance_valid(project):
		project.queue_free()
		await process_frame
	return repaired


# 検査一覧から対象の帯・コマを選び、既存の素材選択窓へ進む。
func _replace_second_frame(project: Control, track_id: String, replacement: String) -> bool:
	var list: ItemList
	var row := -1
	for candidate: ItemList in project.find_children("StrategyProjectIssues", "ItemList", true, false):
		if not candidate.get_window().visible:
			continue
		for index: int in candidate.item_count:
			if _is_second_frame(candidate.get_item_metadata(index), track_id):
				list = candidate
				row = index
				break
		if list != null:
			break
	if not _check(list != null, "配布版の素材修復一覧で該当GIFの2コマ目を特定する"):
		return false
	list.select(row)
	for button: Button in list.get_window().find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			break
	await process_frame
	var replace := project.find_child("RepairAssetReplace", true, false) as Button
	if not _check(replace != null, "作品検査の行から既存の素材修復窓を開く"):
		return false
	var window := replace.get_window()
	replace.pressed.emit()
	for picker: FileDialog in window.find_children("*", "FileDialog", true, false):
		picker.file_selected.emit(replacement)
		await process_frame
		await process_frame
		return _check(not is_instance_valid(window) or not window.visible, "ファイル選択から新しいコマを適用する")
	return _check(false, "差し替えるコマのファイル選択を開く")


# 帯名の表示だけではなく、対象の帯と画像番号で修復行を見分ける。
func _is_second_frame(issue: Dictionary, track_id: String) -> bool:
	return issue.get("track_path") == [track_id] and issue.get("field") == "frame/1" \
		and "画像2" in issue.get("message", "")


# 再保存して配布し直し、参照元を読めなくしてから再生する。
func _verify_repaired_package(project: Control, folder: String, old_package: String, replacement: String, size: Vector2i) -> bool:
	var doc: Document = project.doc
	var saved := folder.path_join("修復済み.json")
	var exported := folder.path_join("再配布")
	var moved := folder.path_join("再配布の移設先")
	var strict := Document.new()
	var issues := Inspector.inspect(doc.data, doc._portable_root)
	var target: String = doc.data.events[0].nodes[0].shot.tracks[1].id
	if not _check(doc.asset_issues().is_empty()
			and not issues.any(func(issue: Dictionary) -> bool: return _is_second_frame(issue, target))
			and doc.save(saved) == OK and strict.open(saved) == OK,
			"再検査で指摘が消え、別名保存して通常読込できる"):
		return false
	if not _check(strict.export_portable(exported) == OK, "修復版を再配布する " + strict.problem):
		return false
	# 作者画面を閉じてから、Windowsのファイル選択窓が開いていた移設元を外す。
	project.queue_free()
	await process_frame
	var moved_error := DirAccess.rename_absolute(exported, moved)
	var old_error := DirAccess.rename_absolute(old_package, old_package + ".offline")
	var replacement_error := DirAccess.rename_absolute(replacement, replacement + ".offline")
	if not _check(moved_error == OK and old_error == OK and replacement_error == OK,
			"再配布版を移設して旧配布版と差し替え元を外す %s" % [[moved_error, old_error, replacement_error]]):
		return false
	if not _check(strict.open(moved.path_join("シナリオ.json")) == OK, "再配布した作品を移設先で通常読込する"):
		return false
	var frame_path: String = strict.data.events[0].nodes[0].shot.tracks[1].frame_clip.images[1].source
	_check(frame_path.begins_with(moved + "/") and FileAccess.get_sha256(frame_path) == FileAccess.get_sha256(replacement + ".offline"),
		"再配布版に修復したPNGが同梱される")
	return _check(_play_packaged(strict.data, size), "章再生で修復したコマの寸法と動画の音声を読む")


# 章の再生画面が対象時刻に使うコマと音声を調べる。
func _play_packaged(data: Dictionary, repaired_size := Vector2i.ZERO) -> bool:
	var player := Player.new()
	player.project = data
	root.add_child(player)
	var chapter: Dictionary = data.events[0]
	var played := player.begin(chapter, {}) and player._shot_active
	if played:
		player.set_process(false)
		player._canvas.seek(0.25, true)
		var clips := 0
		var found := false
		for frame: Dictionary in player._canvas._pose.get("portraits", []):
			if not frame.has("frame_clip"):
				continue
			clips += 1
			if String(frame.frame_clip.name).begins_with("透過する絵"):
				var art: Dictionary = player._canvas._frame_clip_art(frame)
				found = art.get("index", -1) == 1 and (repaired_size == Vector2i.ZERO
					or (art.get("region", Rect2()).size == Vector2(repaired_size)))
		var playing: Dictionary = player._canvas._playing
		played = clips == 2 and found
		for track: Dictionary in chapter.nodes[0].shot.tracks:
			if track.kind == "audio":
				var sound: AudioStreamPlayer = playing.get(track.id)
				played = played and sound != null and sound.playing
	player.free()
	return played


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
