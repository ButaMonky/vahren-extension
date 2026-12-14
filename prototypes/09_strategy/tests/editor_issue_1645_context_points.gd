extends "res://tests/editor_issue_1645_band_points.gd"

const Points := preload("res://scripts/strategy/cutscene_band_points.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line: Control = board._timeline
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":3.0,"midpoints":[1.0,61.0/60],"properties":{"text":"渡し場"}},
			{"id":"b","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"text":"対岸"}}]})
		board.seek(3.5)
		board._select_preview_objects(PackedStringArray(["a","b"]), "b")
		line.point_at_playhead = false
		await _settle()
		line.fit_view()
		await _settle()
		var single := {"start":0.0, "end":3.0, "midpoints":[2.0]}
		var left: float = line.time_at(Vector2(line.pixel(2.0) - 8.0, 0).x)
		_check(Points.menu_remove_time(line, single, left) == 2.0, "右端8pxも含む")
		var before := board.shot.duplicate(true)
		var menu := await _band(board, 1.0)
		_check(not _disabled(menu, "中間点を削除"), "既存の点を削除可能")
		# 隔離デスクトップのポインターが左上なので、比較画像で三角印を隠さないようにする。
		menu.position = Vector2i(extent.x / 2, 12)
		menu.set_focused_item(_index(menu, "中間点を追加"))
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		await _press_point(menu, "中間点を追加")
		_check(board.shot.tracks[0].midpoints == [1.0,61.0/60,62.0/60], "連続した点の次へ")
		_check(board.shot.tracks[1] == before.tracks[1] and board.time == 3.5, "別の選択帯と再生位置は維持")
		_check(board.undo_edit() and board.shot == before, "追加取消")
		await _settle()
		line.point_at_playhead = true
		await _press_point(await _band(board, 1.5), "中間点を追加")
		_check(is_equal_approx(board.shot.tracks[0].midpoints.back(), 178.0/60), "再生位置が外なら最終表示の一つ前")
		_check(board.undo_edit(), "末尾の追加取消")
		await _settle()
		await _press_point(await _band(board, line.time_at(line.pixel(1.0) - 7)), "中間点を削除")
		_check(board.shot.tracks[0].midpoints == [61.0/60], "再生位置オプションによらず7px先の印を削除")
		_check(board.undo_edit(), "削除取消")
		await _settle()
		menu = await _band(board, line.time_at(line.pixel(1.0) - 10))
		_check(_disabled(menu, "中間点を削除"), "10px先には届かない")
		menu.hide()
		await _settle()
	var short := {"start": 0.0, "end": 5.0/60, "midpoints": [3.0/60]}
	_check(Points.menu_add_time(short, 3.0/60, 60) < 0, "空きが前だけなら戻らない")
	_check(Points.menu_add_time(short, 0.0, 60) == 1.0/60, "開始位置は1コマ進む")
	var edge := {"start": 0.9999995, "end": 2.0}
	_check(Points.menu_add_time(edge, 1.0, 60) == 61.0/60, "開始とほぼ重なるときは同じ区間の次のコマへ")
	board.free()
	print("右クリック中間点 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
