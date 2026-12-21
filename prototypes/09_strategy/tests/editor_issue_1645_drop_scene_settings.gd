# 空のシーンへ動画を落とし、既存の設定窓・ステータス・履歴を照合する。
# 元素材と変換先で音声周波数が異なる場合も元の値を使う。
extends "res://tests/editor_issue_1645_cursor_bar.gd"

const OPTION := "空のシーンへのドラッグ＆ドロップ時にシーン設定を合わせる"
const Media := preload("res://scripts/strategy/cutscene_media_import.gd")
const Dialog := preload("res://scripts/strategy/cutscene_scene_dialog.gd")
var board: Board
var folders: Array[String] = []


# 端数のあるフレームレートと、音声なしの動画を作る。
func _movie(file: String, sound: bool, single := false) -> bool:
	var args := PackedStringArray(["-loglevel","error","-nostdin","-f","lavfi","-i","color=c=teal:s=320x240:r=24000/1001:d=" + ("0.04" if single else "0.5")])
	if sound:
		args.append_array(PackedStringArray(["-f","lavfi","-i","anullsrc=r=44100:cl=stereo","-c:a","aac","-shortest"]))
	args.append_array(PackedStringArray(["-c:v","mpeg4",file]))
	return OS.execute("ffmpeg",args,[],true) == 0


# 2種類のウィンドウ寸法を使って同じ動画を比較する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var dir := ProjectSettings.globalize_path("user://scene-drop-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(dir) != OK:
		quit(1)
		return
	var video := dir.path_join("海辺.mp4")
	var silent := dir.path_join("無音.mp4")
	var cover := dir.path_join("表紙.mp4")
	var ready := _movie(video,true) and _movie(silent,false) and _movie(cover,true,true)
	_check(ready, "試験用の動画")
	if ready:
		board = Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
			root.size = extent
			root.content_scale_size = extent
			await _settle()
			await _exercise(extent, video, silent, cover)
		board.free()
	for folder in folders:
		Media.discard(folder)
	for path in [video, silent, cover]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	print("空シーンの設定合わせ 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 素材一覧から受け取った直後に設定を切り替え、開始時点の値を確認する。
func _drop(files: PackedStringArray, toggle := false) -> void:
	var line := board._timeline
	line.set_scale_level(18,0.0)
	line.scroll_to_time(0.0)
	await _settle()
	var point := Vector2(line.pixel(1.005), line.HEADER + line.row_height * 1.5)
	line._drop_data(point, {"cutscene_files": files})
	_check(board._media_import_thread != null, "読込開始")
	if toggle:
		await _switch_option(board, OPTION, line.adjust_scene_by_drop, true)
	var deadline := Time.get_ticks_msec() + 30000
	while board._media_import_thread != null and Time.get_ticks_msec() < deadline:
		await process_frame
	await _settle()
	_check(board._media_import_thread == null and board._current().has("video"), "映像を選択")
	for track: Dictionary in board.shot.tracks:
		if track.has("video") and not String(track.video.get("stream", "")).is_empty():
			folders.append(ProjectSettings.globalize_path(track.video.stream).get_base_dir())


# シーン名・分類を維持し、空でない場合と複数同時の場合は設定を変えない。
func _exercise(extent: Vector2i, video: String, silent: String, cover: String) -> void:
	var original := {"width":"1280","height":"720","rate":"30","audio":"32000","label":"風景","background":"102030"}
	var initial := {"scene_name":"浜辺","scene_settings":original.duplicate(), "duration":8.0, "layer_order":"free", "tracks":[]}
	board.edit_shot(initial.duplicate(true))
	await _settle()
	_check(not board._timeline.adjust_scene_by_drop, "初期値はオフ")
	await _drop([video],true)
	_check(board.shot.scene_settings == original, "オフの時点で離した動画")
	_check(board.undo_edit() and board.shot == initial, "空へ戻す")
	await _drop([video],true)
	var saved := board.shot.duplicate(true)
	var expected := {"width":"320","height":"240","rate":"23.976","audio":"44100","label":"風景","background":"102030"}
	_check(board.shot.scene_settings == expected and board.shot.scene_name == "浜辺", "映像と元音声の値だけを反映")
	print(extent, " ", board._status.right)
	_check(board._status.right.contains("320×240") and board._status.right.contains("23.976fps") and board._status.right.contains("44.1kHz"), "ステータス")
	Dialog.open(board,root,true)
	await _settle()
	var dialog := root.find_child("StorySceneSettings",true,false) as Window
	_check(dialog != null and dialog.visible, "シーンの設定を開く")
	if dialog:
		for key in ["width","height","rate","audio"]:
			_check(dialog.fields[key].text == expected[key], "設定欄 "+key)
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty() and extent.x == 1920:
			_check(root.get_texture().get_image().save_png(path) == OK,"設定窓を撮影")
		dialog.close_requested.emit()
		await _settle()
	_check(board.undo_edit() and board.shot == initial and board._status.right.contains("1280×720"), "帯と設定を一度に戻す")
	_check(board.redo_edit() and board.shot == saved, "帯と設定を一度で復元")
	await _switch_option(board, OPTION, false, false)
	board.edit_shot(initial.duplicate(true))
	await _drop([silent])
	_check(board.shot.scene_settings.audio == "32000" and board.shot.scene_settings.width == "320", "無音なら音声周波数を保持")
	var before: Dictionary = board.shot.scene_settings.duplicate()
	await _drop([video])
	_check(board.shot.scene_settings == before and board.shot.tracks.size() == 2, "2回目は設定を維持")
	board.edit_shot(initial.duplicate(true))
	await _drop([video,silent])
	_check(board.shot.scene_settings == original and board.shot.tracks.size() == 2, "複数同時なら変更しない")
	board.edit_shot(initial.duplicate(true))
	await _drop([cover])
	_check(board._current().has("video") and board._current().video.audio, "音声付き1コマ")
	_check(board.shot.scene_settings == original, "音声扱いなら設定を変えない")
	await _switch_option(board, OPTION, true, false)
