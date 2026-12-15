extends "res://tests/editor_issue_1645_ctrl_drag.gd"

const ROWS := [["a",1,40,99], ["b",1,140,199], ["c",1,240,299], ["d",2,80,159], ["e",2,200,259], ["f",2,300,379]]


func _move_range(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _timeline.get_global_transform_with_canvas() * point
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.ctrl_pressed = true
	motion.shift_pressed = true
	root.push_input(motion, true)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		# 事前のCtrl選択、移動量、確定時のaの開始フレームと段、Esc。
		var cases := [["",15,0,55,1,false], ["f",15,0,55,1,false], ["af",15,0,55,1,false],
				["",4,0,44,1,false], ["",2,0,40,1,false], ["",3,3,40,1,false], ["",10,32,20,2,false], ["",-15,0,20,1,false], ["f",15,0,55,1,true]]
		for edge in [41,99]:
			for prior in ["","f","af"]:
				cases.append([prior,15,0,55,1,false,edge])
		for edge in [32,107,31,108]:
			cases.append(["",15,0,55,1,false,edge])
		for case in cases:
			var tracks := []
			for data in ROWS:
				tracks.append({"id":data[0], "kind":"text", "layer":data[1], "start":data[2]/60.0, "end":(data[3]+1)/60.0, "properties":{"text":data[0]}})
			_board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":tracks})
			await process_frame
			await process_frame
			_timeline.set_scale_level(18, 0.0)
			_timeline.scroll_to_time(0)
			await process_frame
			var a := _point(1, 60.0/60)
			var f := _point(2, 330.0/60)
			_click(f, false)
			_board.seek(379.0/60)
			for id in case[0]:
				_click(a if id == "a" else f)
			var start := _board.shot.duplicate(true)
			var history := _board.get_edit_history()
			var press := _point(1, case[6]/60.0) if case.size() > 6 else a
			if case.size() > 6 and case[6] in [31,108]:
				_button(press, true, true, false, true)
				_move_range(press + Vector2(15,0))
				_check(not _timeline._box_range and _timeline._box_from != Vector2.INF, "範囲の外は矩形 "+str(case))
				_button(press + Vector2(15,0), false, true, false, true)
				_check(_board.shot == start and _board.get_edit_history() == history, "外からは移動しない "+str(case))
				continue
			if case.size() > 6:
				var edge_hit := Board.Timeline.BandHit.LEFT_EDGE if case[6] <= 41 else Board.Timeline.BandHit.RIGHT_EDGE
				_check(_timeline._band_hit(press, true) == edge_hit, "押下位置は左右の端 "+str(case))
			var dest := press + Vector2(case[1], case[2])
			var ids := "a" if case[0] == "" else "abcdef"
			var label := str(case)
			_button(press, true, true, false, true)
			_move_range(dest)
			_check(_board.shot == start, "確定前は変更しない "+label)
			if case[1] not in [2,3]:
				var plan: Dictionary = _timeline._group_plan
				_check(plan.has("layers") and plan.layers.size() == ids.length() and plan.layers.a == case[4] and roundi(plan.shift * 60) == case[3] - 40, "移動先ガイド "+label)
			if case.size() == 6 and case[0] == "af" and extent.x == 1920 and not path.is_empty():
				await RenderingServer.frame_post_draw
				var pos := Vector2i(_timeline.get_global_transform_with_canvas().origin.round())
				root.get_texture().get_image().get_region(Rect2i(pos, Vector2i(620, 110))).save_png(path)
			if case[5]:
				_key(KEY_ESCAPE, false)
			_button(dest, false, true, false, true)
			_check(_board._current().get("id") == "f" and _board._paste_layer() == 2 and is_equal_approx(_board.time, 379.0/60), "設定と時刻 "+label)
			if case[5]:
				_check(_board.shot == start and _board.get_edit_history() == history and _board._command_band_ids() == {"f":true}, "Escで元の選択に戻る")
				continue
			var picked := _board._command_band_ids().keys()
			picked.sort()
			_check("".join(picked) == ids, "次の操作対象 "+label+str(picked))
			for data in ROWS:
				var offset: int = case[3] - 40 if ids.contains(data[0]) else 0
				_check(_position(data[0], case[4] if data[0] == "a" else data[1], data[2] + offset), "確定 "+label+data[0])
			if case.size() > 6:
				for track in _board.shot.tracks:
					var index := "abcdef".find(track.id)
					_check(roundi((track.end-track.start)*60) == ROWS[index][3]-ROWS[index][2]+1, "帯の長さ "+label+track.id)
			if case[1] in [2,3]:
				_check(_board.get_edit_history() == history, "微動はクリック扱い")
			else:
				var moved := _board.shot.duplicate(true)
				_check(_board.undo_edit() and _board.shot == start, "一度で戻す "+label)
				_check(_board.redo_edit() and _board.shot == moved and _board._current().get("id") == "f", "やり直し "+label)
		var protected := _board.shot.duplicate(true)
		protected.tracks[0].band_group = "locked_pair"
		protected.tracks[1].band_group = "locked_pair"
		protected.tracks[1].locked = true
		_board.edit_shot(protected)
		await process_frame
		await process_frame
		_timeline.set_scale_level(18, 0.0)
		_timeline.scroll_to_time(0)
		await process_frame
		var origin := _point(1, 1.0)
		_click(_point(2, 330.0/60), false)
		var original := _board.shot.duplicate(true)
		var before := _board.get_edit_history()
		_button(origin, true, true, false, true)
		_move_range(origin + Vector2(15,0))
		_check(not String(_timeline._group_plan.get("problem","")).is_empty(), "鍵付きの組は移動できない")
		_button(origin + Vector2(15,0), false, true, false, true)
		_check(_board.shot == original and _board.get_edit_history() == before and _board._current().get("id") == "f", "鍵付きの組を分断せず設定対象を保持")
	_board.free()
	print("Ctrl＋Shift移動 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))
