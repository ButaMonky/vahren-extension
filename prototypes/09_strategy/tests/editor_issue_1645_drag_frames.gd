extends "res://tests/editor_issue_1645_layer_snap.gd"


func run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size=Vector2i(1920,1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := board._timeline
	board.edit_shot({"duration":12.0,"layer_order":"free","markers":[{"time":7.0,"name":"クリック待ち","kind":"stop"}],"tracks":[{"id":"a","kind":"text","layer":1,"start":2.0,"end":6.0,"midpoints":[2.0],"properties":{"text":"霧の渡し場","y":450.0}}]})
	board.select_track(0)
	board.seek(3.0)
	await _settle()
	line.fit_view()
	await _settle()
	var point := Vector2(line.pixel(6.0)-2,row_y(board,"a"))
	var goal := Vector2(line.pixel(7.0)-2,point.y)
	button(line,point,true)
	move(line,goal)
	check(line._band_guide[1] == 7.0, "予告は7秒")
	button(line,goal,false)
	check(band(board,"a").end == 7.0, "確定は7秒")
	check(not Board.Cuts.sample(board.shot, 419.0/60).texts.is_empty() and Board.Cuts.sample(board.shot, 7.0).texts.is_empty(), "直前まで表示")
	check(board.undo_edit() and band(board,"a").end == 6.0, "取消")
	board.edit_shot({"duration":40.0,"layer_order":"free","tracks":[{"id":"a","kind":"text","layer":1,"start":100.0/60,"end":140.0/60,"properties":{"text":"霧の渡し場"}}]})
	board.select_track(0)
	board.seek(22.0/60)
	await _settle()
	line.set_scale_level(18)
	line.scroll_to_time(0.0)
	await _settle()
	# 実機で測った倍率、左端・右端・中央の押下位置と、各移動量に対するフレーム差。
	const STEPS := [4,5,6,7,-4,-5,-6,-7]
	const CASES := [
		[4.0,[400,559,476], [1,1,1,1,-1,-2,-2,-2], [1,2,2,2,-1,-1,-1,-1], [1,1,1,1,-1,-2,-2,-2]],
		[2.5,[251,349,302], [2,2,2,3,-2,-2,-2,-3], [2,2,3,3,-1,-2,-2,-3], [2,2,3,3,-1,-2,-2,-2]],
		[0.6,[60,83,71], [6,8,10,11,-7,-9,-10,-12], [7,8,10,12,-7,-8,-10,-12], [7,8,10,12,-7,-8,-10,-12]]]
	for data in CASES:
		for part in 3:
			line._drag_scale = data[0]
			point = Vector2(line.LABELS + data[1][part], row_y(board,"a"))
			button(line,point,true)
			for i in STEPS.size():
				goal = point + Vector2(STEPS[i],0)
				move(line,goal)
				var frames: int = data[part+2][i]
				var first := 100 if part == 1 else 100 + frames
				var last := 140 if part == 0 else 140 + frames
				check(is_equal_approx(line._band_guide[0]*60,first) and is_equal_approx(line._band_guide[1]*60,last), str([data[0],part,STEPS[i],line._band_guide]))
			var preview := line._band_guide.duplicate()
			button(line,goal,false)
			check(is_equal_approx(band(board,"a").start,preview[0]) and is_equal_approx(band(board,"a").end,preview[1]), "確定")
			check(board.undo_edit(), "取消")
			await _settle()
	# 隣り合う字幕も同じ境界で切り替わる。
	var shot := board.shot.duplicate(true)
	shot.tracks.append({"id":"b","kind":"text","layer":1,"start":140.0/60,"end":5.0,"properties":{"text":"対岸"}})
	board.edit_shot(shot)
	board.select_track(0)
	await _settle()
	line.set_scale_level(18)
	line.scroll_to_time(0.0)
	line._drag_scale = 4.0
	point = Vector2(line.LABELS + 558, row_y(board,"a"))
	goal = point + Vector2(16,0)
	button(line,point,true)
	move(line,goal,false,true)
	check(line._band_guide[1] == 2.4, "連動端の予告")
	button(line,goal,false,false,true)
	check(band(board,"a").end == 2.4 and band(board,"b").start == 2.4, "連動端の確定")
	var before: Array = Board.Cuts.sample(board.shot,143.0/60).texts
	var after: Array = Board.Cuts.sample(board.shot,2.4).texts
	check(before.size() == 1 and after.size() == 1 and before[0].id == "a" and after[0].id == "b", "144コマ目で交代")
	board.free()
	print("成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
