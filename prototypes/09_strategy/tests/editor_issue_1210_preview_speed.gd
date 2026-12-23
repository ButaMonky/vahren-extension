extends "res://tests/editor_issue_1646_preview_context.gd"

const Playback := preload("res://scripts/strategy/cutscene_video_playback.gd")

# #1210：下見の速度。作品の時刻だけが遅くなり、待ちの秒数・作品データは変わらず、音は止まる。


func _run() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	board.edit_shot({"duration": 8.0, "tracks": [], "markers": [{"id": "m1", "kind": "stop", "name": "a", "time": 1.0, "preview_wait": 1.0}]})
	await _settle()
	var original := board.shot.duplicate(true)
	var key: Button = board._preview_row.speed_key
	_check(board.preview_speed == 1.0 and not key.visible, "初期は×1.0で表示なし")
	board.set_preview_speed(0.5)
	_check(key.visible and key.text == "×0.5 無音", "倍率と無音を表示 " + key.text)
	_check(board._canvas.preview_speed == 0.5 and board._scene_player.surface.preview_speed == 0.5, "下見の面へ速度を渡す")
	board.seek(0.0)
	board._toggle()
	board.set_process(false)
	board._process(1.0)
	_check(is_equal_approx(board.time, 0.5), "実時間1秒で作品0.5秒 %f" % board.time)
	board._process(1.0)
	_check(is_equal_approx(board.time, 1.0) and board._preview_clock.waiting, "クリック待ちは飛ばさない %f" % board.time)
	board._process(0.6)
	_check(board._preview_clock.waiting, "待ちは実時間で数える（途中）")
	board._process(0.6)
	_check(not board._preview_clock.waiting, "指定の秒数で再開")
	board.pause()
	key.pressed.emit()
	_check(board.preview_speed == 1.0 and not key.visible and board._canvas.preview_speed == 1.0, "押すと×1.0へ戻る")
	board.seek(2.0)
	board._toggle()
	board.set_process(false)
	board._process(1.0)
	_check(is_equal_approx(board.time, 3.0), "×1.0は実時間どおり %f" % board.time)
	board.pause()
	_check(board.shot == original, "作品は変わらない")
	# .ogv の再生器にも下見の速度が掛かる。ffmpeg が無い環境では飛ばす。
	var ogv := ProjectSettings.globalize_path("user://issue_1210.ogv")
	if OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc=size=64x64:rate=30:duration=1",
			"-c:v", "libtheora", ogv]) == 0:
		var videos := Playback.new(board._canvas)
		var frame := {"id": "v", "offset": 0.0, "video_stream": {"stream": ogv, "width": 64, "height": 64, "fps": 30.0, "duration": 1.0, "rate": 2.0}}
		board._canvas.preview_speed = 0.25
		videos.art(frame, true)
		var player: VideoStreamPlayer = videos._players.values()[0].player
		_check(is_equal_approx(player.speed_scale, 0.5), ".ogv は帯の速度×下見の速度 %f" % player.speed_scale)
		board._canvas.preview_speed = 1.0
		videos.art(frame, true)
		_check(is_equal_approx(player.speed_scale, 2.0), "×1.0 で帯の速度へ戻る")
		player.stop()
	else:
		print("ffmpeg が無いので .ogv の確認は飛ばした")
	board.free()
	print("下見の速度 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
