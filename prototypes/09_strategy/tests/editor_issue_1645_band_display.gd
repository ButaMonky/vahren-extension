extends "res://tests/editor_issue_1645_ruler_menu.gd"

const ABSOLUTE := "音声波形を絶対値で表示"
const HIDE := "音声波形表示時はオブジェクト名を非表示"
const FOLLOW := "オブジェクト名を常に先頭から表示"


func _labels(line: Control, row: int) -> int:
	var image := root.get_texture().get_image()
	var start := Vector2(line.LABELS + 6, line.HEADER + line.row_height * row + 10)
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var transform := line.get_global_transform_with_canvas()
	var count := 0
	for x in 120:
		for y in 14:
			var c := image.get_pixelv(Vector2i(scale * (transform * (start + Vector2(x, y)))))
			if minf(c.r, minf(c.g, c.b)) > 0.84:
				count += 1
	return count


func _audio_sample() -> String:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 8000
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(64000)
	for i in 32000:
		var envelope := 0.5 + 0.4 * sin(i * TAU / 4000)
		samples.encode_s16(i * 2, roundi(32000 * envelope * sin(i * TAU / 32)))
	stream.data = samples
	var source := "user://display-%d.wav" % Time.get_ticks_usec()
	_check(stream.save_to_wav(source) == OK, "波形用WAV")
	return source


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var source := _audio_sample()
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":4.0, "layer_order":"free", "tracks":[
			{"id":"a","kind":"text","name":"字幕","properties":{"text":"霧の渡し場"},"layer":1,"start":0.0,"end":4.0},
			{"id":"b","kind":"audio","name":"風の音","source":"","properties":{},"layer":3,"start":0.0,"end":4.0},
			{"id":"sound","kind":"audio","name":"波の音","source":source,"properties":{},"layer":2,"start":0.0,"end":4.0}]})
		board.select_track(0)
		var line := board._timeline
		await _settle()
		var wave := line._audio_waveform({"source":source})
		var deadline := Time.get_ticks_msec() + 5000
		while wave != null and not wave.done and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(wave != null and wave.done and wave.message.is_empty(), "WAV解析完了")
		await _settle()
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		board._open_add_menu(3, 1.0)
		await _settle()
		var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
		var options := _sub(menu, "オプション")
		for label in [ABSOLUTE, HIDE, FOLLOW]:
			_check(not options.is_item_checked(_index(options, label)), "初期オフ " + label)
		menu.hide()
		await _settle()
		_check(_labels(line, 1) > 10, "波形に音声名")
		_check(line._wave_lines.has("sound"), "音声を解析")
		if not line._wave_lines.has("sound"):
			board.free()
			continue
		var normal: PackedVector2Array = line._wave_lines.sound.lines
		menu = await _ruler(board)
		options = _sub(menu, "オプション")
		_choose(options, ABSOLUTE)
		_choose(options, HIDE)
		menu.hide()
		await _settle()
		var absolute: PackedVector2Array = line._wave_lines.sound.lines
		_check(normal.size() > 4 and normal != absolute and absolute[1].y == absolute[3].y, "波形を下端基準で再描画")
		_check(_labels(line, 1) == 0 and _labels(line, 0) > 10, "音声名のみ隠す")
		_check(_labels(line, 2) > 10, "素材未指定の音声名を維持")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		preload("res://scripts/strategy/cutscene_ruler_menu.gd").open(line)
		await _settle()
		menu = board.find_child("StoryScaleMenu", true, false)
		options = _sub(menu, "オプション")
		_check(options.is_item_checked(_index(options, HIDE)) and options.is_item_checked(_index(options, ABSOLUTE)), "横倍率と設定共有")
		_choose(menu, "音声波形の表示")
		menu.hide()
		await _settle()
		_check(_labels(line, 1) > 10, "波形を消すと名前復帰")
		line._zoom = 2.0
		line._view_start = 1.0
		line.queue_redraw()
		await _settle()
		_check(_labels(line, 0) == 0 and _labels(line, 1) == 0, "初期は帯とともに画面外へ")
		board._open_add_menu(3, 1.0)
		await _settle()
		menu = board.find_child("StoryAddObjectMenu", true, false)
		options = _sub(menu, "オプション")
		_choose(options, FOLLOW)
		_choose(options, ABSOLUTE)
		menu.hide()
		await _settle()
		_check(_labels(line, 0) > 10 and _labels(line, 1) > 10, "横送りに追従")
		_check(board.shot == before and board.get_edit_history().position == history, "作品と履歴を維持")
		board.free()
	DirAccess.remove_absolute(source)
	print("帯の表示 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
