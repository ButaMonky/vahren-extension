# 空白から音声バッファを追加し、実機の保存結果と右欄を照合する。
# フレームバッファと同じ右クリック、右キー、Enterの経路を通す。
extends "res://tests/editor_issue_1645_frame_source.gd"

const AUDIO_BUFFER := "オーディオバッファ"


# 2解像度で挿入、設定、再選択、履歴を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		await _exercise(extent)
	board.free()
	print("オーディオバッファ 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 通常の音声ファイルの設定と混ざらないことも確認する。
func _exercise(extent: Vector2i) -> void:
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	var empty := board.shot.duplicate(true)
	await _add_source(2, AUDIO_BUFFER)
	var track := board._current()
	_check(track.get("clear_audio_buffer", false), "クリアは既定オン")
	if not track.has("clear_audio_buffer"):
		return
	_check(track.kind == "audio" and track.layer == 2 and track.start == 1.0, "音声の段と位置")
	_check(board.track_title(track) == AUDIO_BUFFER and board._object_label(track) == AUDIO_BUFFER, "帯名")
	_check(preload("res://scripts/strategy/cutscene_timeline_hint.gd").band(board,track).begins_with(AUDIO_BUFFER+"\n"), "案内")
	_check(Board.Cuts.validate(board.shot).is_empty() and Board.Cuts.sample(board.shot,1.1).audio.is_empty(), "空ファイルを鳴らさない")
	board.seek(1.1)
	await _settle()
	var clear := board._fields.find_child("StoryAudioBufferClear", true, false) as BaseButton
	_check(clear != null and clear.is_visible_in_tree() and clear.button_pressed, "クリアを表示")
	if not clear:
		return
	_check(board._inspector.groups.playback.button.text.contains("音声再生"), "音声再生の見出し")
	_check(board._property_rows.pan.caption.text == "左右", "左右の項目名")
	_check(board._property_rows.volume.input.value == 100.0 and board._property_rows.pan.input.value == 0.0, "音量と左右の既定値")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and extent.x == 1920:
		_check(root.get_texture().get_image().save_png(path) == OK, "設定と帯の画像")
	var added := board.shot.duplicate(true)
	_check(board._timeline._audio_waveform(track) == null, "ファイル未選択の表示を出さない")
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = clear.get_global_rect().get_center()
		click.global_position = click.position
		root.push_input(click, true)
	await _settle()
	_check(not board._current().clear_audio_buffer, "クリアを解除")
	board._property_rows.volume.input.value = 75.25
	await _settle()
	board._property_rows.pan.input.value = -10.5
	await _settle()
	_check(is_equal_approx(board._current().properties.volume, 0.7525) and board._current().properties.pan == -10.5, "数値を変更")
	_check(Board.Cuts.validate(board.shot).is_empty(), "変更後の作品検査")
	await _add_source(3, "音声ファイル")
	_check(not board._current().has("clear_audio_buffer") and board._fields.find_child("StoryAudioBufferClear", true, false) == null, "通常の音声は従来どおり")
	_check(board._timeline._audio_waveform(board._current()) != null and board._timeline._audio_waveform(track) == null, "通常音声の波形と区別")
	board.select_track(0)
	await _settle()
	clear = board._fields.find_child("StoryAudioBufferClear", true, false) as BaseButton
	_check(clear != null and not clear.button_pressed and board._property_rows.volume.input.value == 75.25, "再選択")
	for i in 4:
		_check(board.undo_edit(), "設定を取り消す")
	_check(board.shot == added, "既定値に戻る")
	_check(board.undo_edit() and board.shot == empty, "追加を取り消す")
	_check(board.redo_edit() and board.shot == added, "追加をやり直す")
	await _settle()
	for pair in [[150.0, 1.5], [1001.0, 10.0], [-12.0, 0.0]]:
		board._property_rows.volume.input.value = pair[0]
		await _settle()
		_check(is_equal_approx(board._current().properties.volume, pair[1]), "実機の音量補正 %s" % pair[0])
	for limit in [-100.0, 100.0]:
		board._property_rows.pan.input.value = limit * 1.5
		await _settle()
		_check(is_equal_approx(board._current().properties.pan, limit), "実機の左右補正 %s" % limit)
