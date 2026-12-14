extends "res://tests/editor_issue_1645_ctrl_drag.gd"


# 途中に未選択の帯を挟む。横の移動量によらず実機では手前の選択帯が固定帯の直後に来る。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	for sample in [[false,12],[false,24],[false,-12],[true,12],[true,-12],[false,4]]:
		await _setup_case()
		var before := _board.shot.duplicate(true)
		var a := _point(1,62.0/60)
		var c := _point(1,262.0/60)
		_click(a)
		if sample[0]:
			_click(c)
		var grab := a if sample[0] else c
		var dest := grab+Vector2(sample[1],0)
		_button(grab,true,false)
		_motion(dest,false)
		var shift := 0 if sample[1]==4 else 160
		_check(roundi(_timeline._group_plan.shift*60)==shift,"ガイド "+str(sample))
		if sample==[false,12]:
			await RenderingServer.frame_post_draw
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty():
				root.get_texture().get_image().get_region(Rect2i(_timeline.global_position,Vector2i(670,161))).save_png(path)
		_button(dest,false,false)
		_check(_position("a",1,40+shift) and _position("c",1,240+shift) and _position("b",1,140),"確定 "+str(sample))
		if shift:
			_check(_board.undo_edit() and _board.shot==before,"一括で戻す")
		else:
			_check(_board.shot==before,"吸着で元の位置に残る")
	var api := preload("res://scripts/strategy/cutscene_key_tools.gd")
	var shot := _board.shot
	_check(api.group_drag_plan(shot,["a","c"],0.2,0).shift==0.2,"複写等の従来の個別判定")
	_check(api.group_drag_plan(shot,["a","e"],0.2,0,true).shift==0.2,"別段はまとめない")
	print("同段の間隔 成功 ",_passed," 失敗 ",_failed)
	quit(1 if _failed else 0)
