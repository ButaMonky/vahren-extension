# ダミー出力で実際に左右の音を混ぜて下見メーターを確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


# 下端の表示と左右の音量を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var status := board._status
	var meter := status.meter
	var path := OS.get_temp_dir().path_join("meter-%d-%d.wav" % [OS.get_process_id(), Time.get_ticks_usec()])
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 8000
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.stereo = true
	var data := PackedByteArray()
	data.resize(8000 * 8 * 4)
	for i in 8000 * 8:
		var sample := sin(TAU * 220 * i / 8000)
		data.encode_s16(i * 4, roundi(24000 * sample))
		data.encode_s16(i * 4 + 2, roundi(3000 * sample))
	wave.data = data
	_check(wave.save_to_wav(path) == OK, "左右の大きさが異なる試験音")
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "meter", "kind": "audio", "start": 0.0, "end": 8.0, "source": path, "properties": {"volume": 1.0}}]})
	board.seek(1.25)
	await _settle()
	_check(status.left.contains("00:00:01.25 / 00:00:08.00") and status.left.contains("76 / 480"), "時刻とコマ")
	_check(status.right.contains("1920×1080") and status.right.contains("60fps") and status.right.ends_with("kHz"), "解像度と再生環境")
	_check(status.global_position.y >= board._panel_layout.get_global_rect().end.y, "画面の下端")
	_check(meter.global_position.x >= board._canvas.get_global_rect().end.x, "下見の右端")
	_check(status.peaks == Vector2.ZERO, "停止中は無音")
	var view := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	var index := view.get_item_index(board._panel_layout.LEVEL_METER)
	view.id_pressed.emit(view.get_item_id(index))
	board._panel_layout._refresh_view(view)
	_check(not view.is_item_checked(index) and not meter.visible and not status.is_processing(), "メーターを閉じる")
	view.id_pressed.emit(view.get_item_id(index))
	board._panel_layout._refresh_view(view)
	_check(view.is_item_checked(index) and meter.is_visible_in_tree(), "メーターを開く")
	board._toggle()
	await create_timer(0.45).timeout
	await _settle()
	print("左右のレベル ", status.peaks)
	_check(status.peaks.x > status.peaks.y + 0.15 and status.peaks.y > 0.1, "ステレオ実出力に追従")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	board.pause()
	await create_timer(0.12).timeout
	_check(status.peaks == Vector2.ZERO, "停止で消灯")
	board._panel_layout._detach("preview")
	await _settle()
	_check(meter.get_window() == board._canvas.get_window() and meter.get_window() != status.get_window(), "分離時は下見に付随")
	board._panel_layout._integrate("preview")
	await _settle()
	board.edit_shot({"duration": 1.02, "layer_order": "free", "tracks": []})
	board.seek(61.0 / 60.0)
	_check(status.left.ends_with("62 / 62"), "端数のコマを数える")
	board.end_edit_session()
	_check(status.left.is_empty() and status.right.is_empty(), "編集中の情報を解放")
	board.free()
	DirAccess.remove_absolute(path)
	print("ステータスとメーター 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
