extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const Media := preload("res://scripts/strategy/cutscene_media_import.gd")
const GIF := preload("res://tests/editor_cutscene_media_drop.gd").GIF_FIXTURE
const DEFAULTS := {"file":"", "position":0.0, "speed":100.0, "loop":false, "audio":false}
var board: Board
var imported_folders: Array[String] = []


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	await _settle()
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tools := OS.execute("ffmpeg", ["-version"], [], true) == 0 and OS.execute("ffprobe", ["-version"], [], true) == 0
	if not tools:
		print("ffmpeg・ffprobe がないため素材変換のみ省略")
		_check(OS.get_environment("VAHREN_REQUIRE_MEDIA_IMPORT") != "1","動画の取り込みに必要なツール")
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		await _exercise(extent, tools)
		board.edit_shot({"duration":8.0, "tracks":[]})
		await _settle()
		for folder in imported_folders:
			Media.discard(folder)
		imported_folders.clear()
	board.free()
	print("動画ファイル 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _menu_key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


func _add_video() -> void:
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0)
	board._timeline_scroll.scroll_vertical = 0
	await _settle()
	var point := Vector2(line.pixel(1.0), line.HEADER + (line.layer_slot(2) + 0.5) * line.row_height)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = line.get_global_transform_with_canvas() * point
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		root.push_input(event, true)
	await _settle()
	var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	_check(menu != null and menu.visible, "空白を右クリック")
	if menu == null:
		return
	var label := "メディアオブジェクトを追加"
	var media := _sub(menu, label)
	menu.set_focused_item(_index(menu, label))
	_menu_key(KEY_RIGHT)
	await create_timer(0.35).timeout
	await _settle()
	var index := _index(media, "動画ファイル")
	var enabled := media.visible and index >= 0 and not media.is_item_disabled(index)
	_check(enabled, "動画ファイルを選択できる")
	if not enabled:
		menu.hide()
		return
	media.set_focused_item(index)
	_menu_key(KEY_ENTER)
	await _settle()


func _field(suffix: String) -> Node:
	return board._fields.find_child("StoryVideo" + suffix, true, false)


func _exercise(extent: Vector2i, tools: bool) -> void:
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	var empty := board.shot.duplicate(true)
	await _add_video()
	var item := board._current()
	_check(board.shot.tracks.size() == 1 and item.get("kind") == Board.Cuts.FRAME_CLIP and item.has("video"), "空の動画帯を追加")
	if not item.has("video"):
		return
	_check(item.video == DEFAULTS and not item.has("frame_clip"), "実機の既定値")
	_check(item.layer == 2 and is_equal_approx(item.start, 1.0) and item.end > item.start, "押した段と時刻")
	_check(Board.Cuts.sample(board.shot, 1.1).portraits.is_empty(), "未指定では描かない")
	_check(Board.Cuts.validate(board.shot).is_empty(),"未指定の帯を検証")
	var added := board.shot.duplicate(true)
	_check(board.undo_edit() and board.shot == empty, "追加を取り消す")
	_check(board.redo_edit() and board.shot == added, "追加をやり直す")
	await _settle()
	var file := _field("File") as Button
	var position := _field("Position") as Board.PropertySlider
	var speed := _field("Speed") as Board.PropertySlider
	var looping := _field("Loop") as CheckBox
	var audio := _field("Audio") as CheckBox
	var ready := file != null and position != null and speed != null and looping != null and audio != null
	_check(ready, "設定欄の5項目")
	if not ready:
		return
	_check(file.is_visible_in_tree() and not file.disabled and position.value == 0 and speed.value == 100 and not looping.button_pressed and not audio.button_pressed, "動画設定の初期表示")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and extent.x == 1920:
		_check(root.get_texture().get_image().save_png(path) == OK, "設定欄を撮影")
	file.pressed.emit()
	await _settle()
	var dialog := root.find_child("StoryVideoDialog", true, false) as FileDialog
	_check(dialog != null and dialog.visible, "ファイル選択窓")
	if dialog == null:
		return
	_check(dialog.title == "動画ファイル" and dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE, "動画ファイルの窓名と単一選択")
	if not tools:
		var before_cancel := [board.shot.duplicate(true), board._edit_view(), board._history.duplicate(true), board._history_position]
		dialog.get_cancel_button().pressed.emit()
		await _settle()
		_check(not is_instance_valid(dialog) and before_cancel == [board.shot, board._edit_view(), board._history, board._history_position], "取消で帯・選択・時刻・履歴を保持")
		return
	dialog.hide()
	var source := ProjectSettings.globalize_path("user://video_%d_%d.gif" % [OS.get_process_id(), Time.get_ticks_usec()])
	var stream := FileAccess.open(source, FileAccess.WRITE)
	_check(stream != null, "GIFを準備")
	if stream == null:
		return
	stream.store_buffer(Marshalls.base64_to_raw(GIF))
	stream.close()
	dialog.file_selected.emit(source)
	var deadline := Time.get_ticks_msec() + 30000
	await process_frame
	while board._media_import_thread != null and Time.get_ticks_msec() < deadline:
		await process_frame
	await _settle()
	DirAccess.remove_absolute(source)
	var loaded := board._current()
	_check(board._media_import_thread == null and loaded.has("frame_clip") and loaded.get("video", {}).get("file") == source, "同じ帯にGIFを割り当てる")
	if not loaded.has("frame_clip"):
		return
	imported_folders.append(ProjectSettings.globalize_path(loaded.frame_clip.images[0].source).get_base_dir())
	_check(board.shot.tracks.size() == 1 and loaded.id == item.id and loaded.layer == item.layer and loaded.start == item.start and loaded.end == item.end, "素材の長さに合わせて帯を変更しない")
	var at: float = loaded.start + loaded.video.duration + 0.001
	var stopped: Dictionary = board._canvas._frame_clip_art(Board.Cuts.sample(board.shot, at).portraits[0])
	var assigned := board.shot.duplicate(true)
	(_field("Loop") as CheckBox).button_pressed = true
	var repeated: Dictionary = board._canvas._frame_clip_art(Board.Cuts.sample(board.shot, at).portraits[0])
	_check(not stopped.is_empty() and not repeated.is_empty() and stopped.index == loaded.frame_clip.frames-1 and repeated.index == 0,"GIFの最終コマ保持と先頭への復帰")
	_check(board.undo_edit() and board.shot == assigned,"ループ変更を戻す")
	await _settle()
	_check(board.undo_edit() and board.shot == added, "素材だけ取り消す")
	_check(board.redo_edit() and board.shot == assigned, "素材を復元")
	await _settle()
	audio = _field("Audio") as CheckBox
	_check(audio.disabled and not audio.button_pressed, "音声のない素材は音声付き無効")
	(_field("Position") as Board.PropertySlider).value = 0.1
	await _settle()
	(_field("Speed") as Board.PropertySlider).value = 50.0
	await _settle()
	(_field("Loop") as CheckBox).button_pressed = true
	await _settle()
	var settings: Dictionary = board._current().video
	_check(is_equal_approx(settings.position, 0.1) and settings.speed == 50.0 and settings.loop, "再生位置・速度・ループを変更")
	var frames: Array = Board.Cuts.sample(board.shot, loaded.start + 0.1).portraits
	_check(frames.size() == 1 and is_equal_approx(frames[0].offset, 0.15), "位置0.1秒＋経過0.1秒×50%")
	_check(board.undo_edit() and not board._current().video.loop and board._current().video.speed == 50.0, "ループだけ取り消す")
	_check(board.redo_edit() and board._current().video.loop, "ループを復元")

	if extent.x == 1920:
		await _with_audio()


func _with_audio() -> void:
	var source := ProjectSettings.globalize_path("user://video_%d_%d.mp4" % [OS.get_process_id(), Time.get_ticks_usec()])
	var result := OS.execute("ffmpeg", ["-hide_banner","-loglevel","error","-nostdin",
		"-f","lavfi","-i","color=c=red:s=32x24:r=10:d=0.5",
		"-f","lavfi","-i","sine=frequency=440:sample_rate=48000:duration=0.5",
		"-c:v","mpeg4","-c:a","aac","-shortest",source],[],true)
	_check(result == 0,"音声付きMP4を準備")
	if result != 0:
		return
	_field("File").pressed.emit()
	await _settle()
	var dialog := root.find_child("StoryVideoDialog",true,false) as FileDialog
	dialog.hide()
	dialog.file_selected.emit(source)
	var deadline := Time.get_ticks_msec()+30000
	await process_frame
	while board._media_import_thread != null and Time.get_ticks_msec()<deadline:
		await process_frame
	await _settle()
	var track := board._current()
	_check(track.video.file == source and not track.video.get("sound","").is_empty(),"MP4に差し替え")
	if track.video.file != source:
		DirAccess.remove_absolute(source)
		return
	_check(not String(track.video.get("stream", "")).is_empty() and not track.has("frame_clip"), "MP4は連番画像でなく動画のまま持つ")
	# 元の動画をそのまま読む場合は、元のファイルを帯が使うので、試験の終わりまで残す。
	imported_folders.append(ProjectSettings.globalize_path(track.video.sound).get_base_dir())
	_check(Board.Cuts.validate(board.shot).is_empty(),"音声付きの帯を検証")
	var at: float = track.start+0.2
	var sample := Board.Cuts.sample(board.shot,at)
	_check(sample.audio.is_empty() and board.shot.tracks.size()==1,"追加の音声帯や意図しない再生がない")
	var art: Dictionary = board._canvas._frame_clip_art(sample.portraits[0])
	# 動画の絵は小さな画面に描いてから使うので、描き終わるのを待って読む。
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	_check(not art.is_empty() and art.texture.get_image().get_pixel(1,1).r>0.9,"動画の赤いコマを表示")
	var audio := _field("Audio") as CheckBox
	_check(not audio.disabled,"音声付き有効")
	audio.button_pressed = true
	await _settle()
	sample = Board.Cuts.sample(board.shot,at)
	_check(sample.audio.size()==1 and is_equal_approx(sample.audio[0].offset,0.2) and sample.audio[0].video_rate==0.5,"速度と位置は映像・音声で共通")
	board._canvas._sync_audio(sample.audio,at,true)
	_check(board._canvas._playing.has(track.id) and board._canvas._playing[track.id].pitch_scale==0.5,"音声を同じ速度で開始")
	board._canvas._sync_audio([],at)
	var looped := Board.Cuts.sample(board.shot,at+1.0)
	_check(looped.audio.size()==1 and is_equal_approx(looped.audio[0].offset,0.2),"音声もループ")
	DirAccess.remove_absolute(source)
