# 演出エディターの時間欄：フレームで入れると秒で保存され、秒欄が追従し、元に戻せる（段階③）。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func _frames(board: Control, name: String) -> SpinBox:
	return board.find_child(name + "Frames", true, false) as SpinBox


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "tracks": [
		{"id": "t1", "kind": "text", "start": 1.0, "end": 4.0, "properties": {"text": "あ"},
			"keys": {"opacity": [[0.0, 1.0, "linear"], [1.0, 0.5, "linear"]]}}],
		"markers": [{"time": 2.0, "name": "m", "kind": "stop"}]})
	await process_frame
	board.select_track(0)
	board._settings_open = true
	board._rebuild()
	await process_frame
	var track: Dictionary = board.shot.tracks[0]
	# 1) 開始：フレーム 30 → 0.5 秒で保存、秒欄が追従
	var start := board.find_child("StoryTrackStart", true, false) as SpinBox
	var start_frames := _frames(board, "StoryTrackStart")
	check(start != null and start_frames != null, "開始に秒とフレームの欄が並ぶ")
	if start == null or start_frames == null:
		quit(1)
		return
	check(start_frames.value == 60.0, "開始 1.0 秒はフレーム欄 60")
	start_frames.value = 30.0
	await process_frame
	check(is_equal_approx(float(track.start), 0.5) and is_equal_approx(start.value, 0.5), "フレーム 30 を入れると 0.5 秒で保存され秒欄が追従")
	# 2) 秒を入れるとフレームが追従
	start.value = 0.25
	await process_frame
	check(is_equal_approx(float(track.start), 0.25) and start_frames.value == 15.0, "秒を入れるとフレーム欄が追従")
	# 3) 1 フレームは 1/60 秒そのもので保存される（秒欄の刻みで丸めない）
	start_frames.value = 1.0
	await process_frame
	check(is_equal_approx(float(track.start), 1.0 / 60.0), "1フレームは 1/60 秒で保存")
	# 4) 元に戻す
	board.undo_edit()
	await process_frame
	var again := board.find_child("StoryTrackStart", true, false) as SpinBox
	check(is_equal_approx(float(board.shot.tracks[0].start), 0.25), "元に戻すと直前の値")
	check(again != null and _frames(board, "StoryTrackStart").value == 15.0, "元に戻すとフレーム欄も合う")
	# 5) 終了・長さ
	var end_frames := _frames(board, "StoryTrackEnd")
	end_frames.value = 180.0
	await process_frame
	check(is_equal_approx(float(board.shot.tracks[0].end), 3.0), "終了もフレームで入る")
	var length := board.find_child("StoryShotLength", true, false) as SpinBox
	var length_frames := _frames(board, "StoryShotLength")
	check(length != null and length_frames != null and length_frames.value == 360.0, "演出の長さに秒とフレームが並ぶ")
	if length_frames != null:
		length_frames.value = 480.0
		await process_frame
		check(is_equal_approx(float(board.shot.duration), 8.0), "長さもフレームで入る")
	# 6) 目印の下見の待ち
	board._marker_index = 0
	board._refresh_markers()
	var wait := board.find_child("TimelineMarkerPreviewWait", true, false) as SpinBox
	var wait_frames := _frames(board, "TimelineMarkerPreviewWait")
	check(wait_frames != null and wait_frames.editable, "下見の待ちに秒とフレームが並ぶ")
	if wait_frames != null:
		wait_frames.value = 90.0
		await process_frame
		check(is_equal_approx(float(board.shot.markers[0].preview_wait), 1.5), "下見の待ちをフレームで入れると 1.5 秒")
	var marker_frames := board.find_child("TimelineMarkerFrames", true, false) as SpinBox
	check(marker_frames != null and marker_frames.suffix == "フレーム", "目印の呼び名は「フレーム」")
	# 7) キーの移動量
	var shift := board.find_child("StoryKeyShift", true, false) as SpinBox
	var shift_frames := _frames(board, "StoryKeyShift")
	check(shift != null and shift_frames != null, "キーの移動量に秒とフレームが並ぶ")
	if shift_frames != null:
		shift_frames.value = 30.0
		check(is_equal_approx(board._time_value(shift), 0.5), "移動量 30 フレームは 0.5 秒")
		shift.value = 0.25
		check(is_equal_approx(board._time_value(shift), 0.25) and shift_frames.value == 15.0, "秒を入れ直すとフレームが追従")
	# 8) キーの時刻
	board.channel = "opacity"
	board.selected_key = 1
	board._rebuild()
	await process_frame
	var key_frames := board.find_child("StoryKeyTimeFrames", true, false) as SpinBox
	check(key_frames != null, "キーの時刻に秒とフレームが並ぶ")
	if key_frames != null:
		key_frames.value = 120.0
		await process_frame
		check(is_equal_approx(float(board.shot.tracks[0].keys.opacity[1][0]), 1.75), "キーの時刻をフレームで入れると秒で保存（絶対 2.0 秒は帯の開始 0.25 からの 1.75）")
	print("演出の時間欄（フレーム入力）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
