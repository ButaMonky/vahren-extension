extends "res://tests/editor_issue_1619_band_selection.gd"


# 同じ段の3本と、下の段の衝突相手・設定対象を実機のコマ位置に並べる。
func _setup_case() -> void:
	var tracks := []
	for data in [["a",1,40,99],["b",1,140,199],["c",1,240,299],["d",2,80,159],["e",3,190,269],["f",4,300,379]]:
		tracks.append({"id":data[0],"kind":"text","layer":data[1],"start":data[2]/60.0,"end":(data[3]+1)/60.0,
			"properties":{"text":data[0]}})
	_board.edit_shot({"duration":10.0,"layer_order":"free","tracks":tracks})
	await process_frame
	await process_frame
	_timeline.set_scale_level(18,0.0)
	_timeline.scroll_to_time(0.0)
	_board.seek(159.0/60)
	await process_frame
	_click(_point(4,339.0/60),false)


# 段移動で配列順が変わっても同じ帯を確認する。
func _position(id: String, layer: int, frame: int) -> bool:
	for track: Dictionary in _board.shot.tracks:
		if track.id==id:
			return track.layer==layer and roundi(track.start*60)==frame
	return false


# 移動対象、設定対象、削除で消える帯を別々に検査する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	for which in ["a","c","f","down","escape","click"]:
		await _setup_case()
		var before := _board.shot.duplicate(true)
		var a := _point(1,62.0/60)
		var b := _point(1,162.0/60)
		var c := _point(1,262.0/60)
		var f := _point(4,339.0/60)
		if which!="f":
			_click(a)
		_click(b)
		var start: Vector2 = {"a":a,"f":f,"down":a}.get(which,c)
		var dest := start + (Vector2(0,32) if which=="down" else Vector2(12,0))
		if which=="click":
			_click(c,false)
			_check(_board.shot==before and _board._command_band_ids()=={"c":true},"クリックだけで移動しない")
			continue
		_button(start,true,false)
		_motion(dest,false)
		if which=="escape":
			_key(KEY_ESCAPE,false)
			_button(dest,false,false)
			_check(_board.shot==before and _board._current().id=="f" and _board._command_band_ids()=={"a":true,"b":true},"Escで選択を維持")
			continue
		if which=="c":
			await RenderingServer.frame_post_draw
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				root.get_texture().get_image().get_region(Rect2i(_timeline.global_position,Vector2i(580,161))).save_png(path)
		_button(dest,false,false)
		var focus := "a" if which=="down" else String(which)
		if which=="down":
			_check(_position("a",2,160) and _position("b",2,260),"下段の固定帯の直後に2本を置く")
		else:
			_check(_position("a",1,40 if which=="f" else 52) and _position("b",1,152),which+" 選択中の帯を移動")
		_check(_position("c",1,252 if which=="c" else 240) and _position("f",4,312 if which=="f" else 300),which+" つかんだ帯だけ追加")
		_check(_board._current().id==focus and _board._command_band_ids()=={focus:true},which+" 次の操作対象")
		_check(_board.undo_edit() and _board.shot==before and _board._current().id==focus and _board._command_band_ids()=={focus:true},which+" 移動前の位置と操作対象")
		_check(_board.redo_edit() and _board._current().id==focus,which+" やり直し")
		_board._remove_bands(false)
		_check(_board.shot.tracks.size()==5 and not _board.shot.tracks.any(func(t):return t.id==focus),which+" 削除は1本")
	# 鍵のある組を含むときは別の組をつかんでも元の選択を消さない。
	await _setup_case()
	var protected := _board.shot.duplicate(true)
	protected.tracks[0].band_group = "locked_pair"
	protected.tracks[1].band_group = "locked_pair"
	protected.tracks[1].locked = true
	protected.tracks[2].band_group = "free_pair"
	protected.tracks[3].band_group = "free_pair"
	_board.edit_shot(protected)
	await process_frame
	_timeline.set_scale_level(18,0.0)
	_timeline.scroll_to_time(0.0)
	_click(_point(4,339.0/60),false)
	_click(_point(1,62.0/60))
	var state := _board.shot.duplicate(true)
	var grab := _point(1,262.0/60)
	_button(grab,true,false)
	_motion(grab+Vector2(12,0),false)
	_button(grab+Vector2(12,0),false,false)
	_check(_board._current().id=="f" and _board._band_selection=={"a":true},"移動拒否時に設定と選択を維持")
	_board._remove_bands(false)
	_check(_board.shot==state,"別の組を誤って削除しない")
	print("選択帯の移動 成功 ",_passed," 失敗 ",_failed)
	quit(1 if _failed else 0)
