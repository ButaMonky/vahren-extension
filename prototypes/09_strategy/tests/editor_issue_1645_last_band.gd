extends "res://tests/editor_issue_1645_mark_menu.gd"


func _boundary(board: Control, seconds: float, label: String) -> Image:
	await _settle()
	var line: Control = board._timeline
	var picture := root.get_texture().get_image()
	var edge := Vector2i(line.global_position + Vector2(roundf(line.pixel(seconds)), line.HEADER + line.row_height * 0.5))
	_check(picture.get_pixelv(edge - Vector2i.RIGHT).to_html(false) == "404040", label + " 直前は通常")
	_check(picture.get_pixelv(edge).to_html(false) == "555555", label + " 末尾の縦線")
	_check(picture.get_pixelv(edge + Vector2i.RIGHT).to_html(false) == "343434", label + " 縦線の直後は暗転")
	return picture


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var scene := {"duration":6.0, "layer_order":"free", "tracks":[
			{"id":"a", "kind":"text", "layer":2, "start":0.0, "end":2.7, "properties":{"text":"渡し場"}}]}
		board.edit_shot(scene)
		var line := board._timeline
		line.set_scale_level(20,0.0)
		board.seek(0.5)
		board._add_marker_at(5.0,"後方の目印")
		await _boundary(board,2.7,"手動尺と目印は無視")
		var model := board.shot.duplicate(true)
		model.tracks.append({"id":"b","kind":"text","layer":3,"start":2.0,"end":3.6,"properties":{"text":"余白","opacity":0.0}})
		board.edit_shot(model)
		board.select_track(0)
		board.seek(1.0)
		var picture := await _boundary(board,3.6,"透明な帯")
		if path:
			picture.save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		board.select_track(1)
		line.set_scale_level(19,0.0)
		board.seek(1.5)
		await _boundary(board,3.6,"選択・倍率・時刻変更")
		board._commit_band_drag(1, line.BandHit.BODY, PackedFloat64Array([2.5,4.1]), 3.0)
		await _boundary(board,4.1,"透明な帯を移動")
		board._commit_band_drag(1, line.BandHit.RIGHT_EDGE, PackedFloat64Array([2.5,3.2]), 2.8)
		await _boundary(board,3.2,"末尾を短縮")
		board._remove_track_at(1)
		await _boundary(board,2.7,"透明な帯を削除")
		_check(board.shot.duration == 6.0 and board._markers()[0].time == 5.0,"手動尺と目印を維持")
		_check(board.undo_edit(),"削除の取り消し")
		await _boundary(board,3.2,"取り消しで復元")
		line.set_scale_level(26, 0.0)
		line.scroll_to_time(4.0)
		await _settle()
		var left := Vector2i(line.global_position + Vector2(line.LABELS, line.HEADER + 12))
		_check(line.pixel(3.2) < line.LABELS and root.get_texture().get_image().get_pixelv(left).to_html(false) == "343434",
			"末尾が左に隠れているときは見出し横に線を残さない")
		# 最小倍率では1コマの帯も2pxで表示する。実時刻の終端線で帯の色を消さない。
		board.edit_shot({"duration":6.0, "layer_order":"free", "tracks":[
			{"id":"tiny", "kind":"text", "layer":2, "start":3.0, "end":3.0+1.0/60, "properties":{"text":"灯"}}]})
		board.select_track(-1)
		board.seek(0.0)
		line.set_scale_level(0, 0.0)
		line.scroll_to_time(0.0)
		await _settle()
		var tiny := Vector2i(line.global_position + Vector2(roundf(line.pixel(3.0)), line.HEADER + line.row_height + 14))
		var small := root.get_texture().get_image()
		_check(small.get_pixelv(tiny).b8 >= 190 and small.get_pixelv(tiny + Vector2i.RIGHT).b8 >= 190, "1コマの帯を2px残す")
		board.free()
	print("末尾の暗転 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
