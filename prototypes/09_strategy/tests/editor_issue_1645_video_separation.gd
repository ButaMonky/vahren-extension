# 動画を離した瞬間の音声分離設定を、帯と右欄の両方で確認する。
# 既存の窓通知の試験とは別に、段を指定する素材一覧の経路を通す。
extends "res://tests/editor_issue_1645_cursor_bar.gd"

const OPTION := "動画ファイルのドラッグ＆ドロップ時に音声を分離"
const Media := preload("res://scripts/strategy/cutscene_media_import.gd")
var board: Board
var source: String
var folders: Array[String] = []


# 短い音声付き動画を用意し、通常の素材と区別して試験後に回収する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	_collision()
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var folder := ProjectSettings.globalize_path("user://separate-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(folder) != OK:
		quit(1)
		return
	source = folder.path_join("海辺.mp4")
	var result := OS.execute("ffmpeg", ["-hide_banner", "-loglevel", "error", "-nostdin",
		"-f", "lavfi", "-i", "color=c=teal:s=32x24:r=10:d=2",
		"-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=1.5",
		"-c:v", "mpeg4", "-c:a", "aac", source], [], true)
	_check(result == 0, "映像より音声の短い試験動画")
	if result == 0:
		board = Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
			root.size = extent
			root.content_scale_size = extent
			await _settle()
			await _exercise(extent)
		board.free()
		DirAccess.remove_absolute(source)
		for imported in folders:
			Media.discard(imported)
	DirAccess.remove_absolute(folder)
	print("動画の音声分離 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 取り込み完了前にメニューを切り替えても配置と本数は変えない。
func _drop(at: float, separate: bool, blank: bool) -> void:
	var line := board._timeline
	var point := Vector2(line.pixel(at + 0.005), line.HEADER + line.row_height * 1.5)
	line._drop_data(point, {"cutscene_files": PackedStringArray([source])})
	_check(board._media_import_thread != null, "ドロップを受け付ける")
	await _switch_option(board, OPTION, separate, blank)
	var deadline := Time.get_ticks_msec() + 30000
	while board._media_import_thread != null and Time.get_ticks_msec() < deadline:
		await process_frame
	await _settle()
	_check(board._media_import_thread == null, "取り込み完了")
	var track := board._current()
	_check(track.has("video") and track.layer == 2 and is_equal_approx(track.start, at), "映像を選択して指定位置に追加")
	if not track.has("video"):
		print(board._track_status.text)
		return
	folders.append(ProjectSettings.globalize_path(track.frame_clip.images[0].source).get_base_dir())
	_check(track.video.audio != separate and track.video.file == source, "音声付きの初期状態")
	var audio := board._fields.find_child("StoryVideoAudio", true, false) as CheckBox
	_check(audio != null and audio.is_visible_in_tree() and audio.button_pressed != separate, "右欄の音声付き")
	var sample := Board.Cuts.sample(board.shot, at + 0.1)
	_check(sample.audio.size() == 1, "音声を二重に出さない")
	_check(Board.Cuts.validate(board.shot).is_empty(), "帯の検査")


# 前半は映像内の音声、後半は下段に分離。重なる既存の帯を飛ばす。
func _exercise(extent: Vector2i) -> void:
	board.edit_shot({"duration": 12.0, "layer_order": "free", "tracks": [
		{"kind": "text", "id": "caption", "layer": 3, "start": 5.0, "end": 6.0, "properties": {"text":"字幕"}}]})
	await _settle()
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0.0)
	await _settle()
	_check(not line.separate_video_audio, "分離はオフ")
	await _drop(1.0, false, true)
	_check(board.shot.tracks.size() == 2 and line.separate_video_audio, "既定は1帯、次回は分離")
	var single := board.shot.duplicate(true)
	await _drop(5.0, true, false)
	_check(board.shot.tracks.size() == 4 and not line.separate_video_audio, "空白メニューと目盛りで共有")
	if board.shot.tracks.size() != 4:
		return
	var video := board._current()
	var sound: Dictionary = board.shot.tracks.back()
	_check(sound.kind == "audio" and sound.layer == 4, "字幕の下の空き段")
	_check(sound.start == video.start and sound.end == video.end, "映像と音声の両端が一致")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if extent.x == 1920 and not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "前後の配置を撮影")
	var split := board.shot.duplicate(true)
	_check(board.undo_edit() and board.shot == single, "一度の取消で2帯を除去")
	_check(board.redo_edit() and board.shot == split, "一度で復元")
	await _switch_option(board, OPTION, false, false)
	await _switch_option(board, OPTION, true, true)
	_check(not line.separate_video_audio and board.shot == split, "横倍率と空白で共有、配置済みの帯は維持")


# 映像を後ろへ送った場合も、移動後の時間帯で空き段を判定する。
func _collision() -> void:
	for start in [5.0, 7.0]:
		var picture := {"kind": "frame_clip", "id": "film", "video": {}, "layer": 5, "start": 0.0, "end": 2.0}
		var sound := {"kind": "audio", "id": "voice", "layer": 6, "start": 0.0, "end": 2.0}
		var model := {"duration": 12.0, "layer_order": "free", "tracks": [
			{"kind": "text", "id": "first", "layer": 2, "start": 5.0, "end": 7.0},
			{"kind": "text", "id": "second", "layer": 3, "start": start, "end": start + 2.0}, picture, sound]}
		var additions: Array[Dictionary] = [picture, sound]
		var error := Board.MediaPosition.arrange(model, additions, {"layer": 2, "at": 5.0, "separate_audio": true})
		_check(error.is_empty() and picture.start == 7.0 and sound.start == 7.0, "映像を音声のために送らない")
		_check(sound.layer == (3 if start == 5.0 else 4), "移動後の区間で音声の空き段を決める")
