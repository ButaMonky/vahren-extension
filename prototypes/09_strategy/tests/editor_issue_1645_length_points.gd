extends "res://tests/editor_issue_1645_object_length.gd"

const Points := preload("res://scripts/strategy/cutscene_band_points.gd")


func _track(points: Array, layer := 1) -> Dictionary:
	var offsets := []
	for frame in points:
		offsets.append((frame - 100) / 60.0)
	return {"id":"a%d"%layer,"kind":"text","layer":layer,"start":100.0/60,"end":140.0/60,
		"properties":{"text":"渡し舟"},"midpoints":offsets}


func _frames(track: Dictionary) -> Array:
	var result := []
	for offset in track.midpoints:
		result.append(roundi((Board.Cuts.key_origin(track)+offset)*60))
	result.append(roundi(track.end*60)-1)
	return result


# 各行の先頭が入力コマ数、残りは保存した実機の中間点と最終表示コマ。
func _matrix(points: Array, samples: Array) -> void:
	for sample in samples:
		var item := _track(points)
		item.end = Points.resize_points(item,(100+sample[0])/60.0,60.0)
		_check(_frames(item)==sample.slice(1),"実機 "+str(sample)+" 結果 "+str(_frames(item)))


func _run() -> void:
	_matrix([103,115,130],[[15,101,105,110,114],[80,106,130,160,179],[21,101,107,115,120],
		[39,102,114,129,138],[6,101,102,103,105],[1,101,102,103,104],[3,101,102,103,104],[12,101,104,108,111]])
	_matrix([101,102,103,137,138],[[1,101,102,103,104,105,106],[5,101,102,103,104,105,106],
		[12,101,102,103,110,111,112],[15,101,102,103,113,114,115],[79,102,104,106,174,176,178],
		[80,102,104,106,174,176,179],[117,102,105,108,210,213,216]])
	_matrix([120,160],[[118,159,160,217],[61,130,159,160]])
	_matrix([160],[[61,159,160]])
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":140.0/60,"layer_order":"free","tracks":[_track([120])]})
		board.select_track(0)
		await _settle()
		var original := board.shot.duplicate(true)
		for pair in [[15,107,114],[40,119,139],[1,101,102],[40,119,139]]:
			var dialog := await _open_length(board)
			var before := board.shot.duplicate(true)
			_set_count(dialog,str(pair[0]))
			_check(board.shot==before and not dialog.ok.disabled,"確定前は移動しない")
			await _apply(dialog)
			_check(_frames(board._current())==pair.slice(1) and roundi(board.shot.duration*60)==pair[-1]+1,"連続変更 "+str(pair))
			var after := board.shot.duplicate(true)
			_check(board.undo_edit() and board.shot==before,"変更ごとに戻す")
			_check(board.redo_edit() and board.shot==after,"中間点も再実行")
		for i in 4:
			board.undo_edit()
		_check(board.shot==original,"最初の点に戻る")
		var next := {"id":"b","kind":"text","layer":1,"start":152.0/60,"end":190.0/60,"properties":{"text":"対岸"}}
		var keyed := _track([120],2)
		keyed.keys = {"x":[[0.0,0.0],[0.5,80.0]]}
		board.edit_shot({"duration":190.0/60,"layer_order":"free","tracks":[_track([101,136,138]),next,keyed]})
		board._select_band(2,false)
		board._select_band(0,true)
		await _settle()
		var saved := board.shot.duplicate(true)
		for count in [80,15]:
			var dialog := await _open_length(board)
			_set_count(dialog,str(count))
			await _apply(dialog)
			var tracks: Array = board.shot.tracks
			_check(_frames(tracks[0])==([101,147,149,151] if count==80 else [101,112,113,114]),"隣接制約の後に補正")
			_check(_frames(tracks[2])==([140,179] if count==80 else [114,129]) and tracks[2].keys==keyed.keys,"最終キーを含めて補正")
			_check(tracks[1]==saved.tracks[1] and Board.Cuts.validate(board.shot).is_empty(),"未選択と作品を維持")
			var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
			if capture and extent.x==1920 and count==80:
				board._timeline.fit_view()
				await _settle()
				root.get_texture().get_image().save_png(capture)
			_check(board.undo_edit() and board.shot==saved,"複数の帯を一括で戻す")
		board.free()
	var split := _track([90,120,155])
	split.key_start = 70.0/60
	split.midpoints = [20.0/60,50.0/60,85.0/60]
	split.end = Points.resize_points(split,115.0/60,60.0)
	_check(_frames(split)==[90,107,155,114],"分割前の起点と範囲外の点を保持")
	print("長さと中間点 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
