extends "res://tests/editor_issue_1645_layer_edge_scroll.gd"


func _cancel(point: Vector2) -> void:
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc, true)
	_mouse(point, false, MOUSE_BUTTON_LEFT)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line = board._timeline
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		for level in [18, 20]:
			board.edit_shot({"duration": 90.0, "layer_order":"free", "tracks":[
				{"id":"gate","kind":"text","layer":1,"start":100.0/60,"end":140.0/60,"properties":{"text":"渡し場"}}]})
			line.set_scale_level(level)
			line.scroll_to_time(0)
			line.snap_objects = false
			await _settle()
			var scale: float = line._fixed_scale()
			var before: Dictionary = board.shot.duplicate(true)
			var history: int = board.get_edit_history().position
			var grab := _grab(1)
			var edge := Vector2(line.LABELS + line._timeline_width(),grab.y)
			await _drag(edge)
			_check(is_zero_approx(line._view_start), "境界上は静止")
			var far := edge + Vector2(12 if level == 18 else 20,0)
			var step := 6 if level == 18 else 5
			await _drag(far)
			_check(is_equal_approx(line._view_start * 60, float(step)), "右送り %s" % line._view_start)
			var target := 100 + floori((far.x - line.LABELS)/scale) - 120
			_check(roundi(line._band_guide[0]*60) == target, "最初のガイド")
			await _settle()
			_check(roundi(line._view_start*60) == step, "静止中は送らない")
			await _drag(far + Vector2(0,1))
			_check(roundi(line._view_start*60) == step*2 and roundi(line._band_guide[0]*60) == target+step, "再移動")
			for down in [true,false]:
				var alt := InputEventKey.new()
				alt.keycode = KEY_ALT
				alt.pressed = down
				alt.alt_pressed = down
				root.push_input(alt,true)
				await _settle()
				_check(roundi(line._band_guide[0]*60) == target+step, "Alt切替で横送りを二重に加えない")
			_check(before == board.shot, "移動中は未確定")
			var back := Vector2(line.LABELS - 8*scale, grab.y)
			await _drag(back)
			_check(roundi(line._view_start*60) == step*2-4, "左送り")
			await _drag(back - Vector2(40,0))
			_check(is_zero_approx(line._view_start), "先頭で停止")
			await _cancel(back - Vector2(40,0))
			_check(before == board.shot and history == board.get_edit_history().position, "取消")
			var trim := Vector2(line.pixel(140.0/60),grab.y)
			_mouse(trim,true,MOUSE_BUTTON_LEFT)
			await _drag(far)
			_check(line._band_action == line.BandHit.RIGHT_EDGE and is_zero_approx(line._view_start), "長さ調整では送らない")
			await _cancel(far)
			_grab(1)
			await _drag(far)
			await _drag(far + Vector2(0,1))
			_mouse(far + Vector2(0,1), false, MOUSE_BUTTON_LEFT)
			await _settle()
			var track: Dictionary = board.shot.tracks[0]
			print(extent, " 倍率 ", scale, " 表示開始 ", line._view_start*60, " 開始 ", track.start*60, " 期待 ", target+step)
			_check(roundi(track.start*60) == target+step and roundi((track.end-track.start)*60) == 40, "送り前のガイドで確定")
			_check(board.get_edit_history().position == history+1, "履歴は1回")
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty() and level == 18:
				print("画面 ",line.global_position,line.size)
				root.get_texture().get_image().save_png(path.replace(".png","-%d.png"%extent.y))
		board.edit_shot({"duration": 3.0, "layer_order":"free", "tracks":[
			{"id":"gate","kind":"text","layer":1,"start":100.0/60,"end":140.0/60,"properties":{"text":"渡し場"}}]})
		line.set_scale_level(18)
		line.scroll_to_time(0)
		await _settle()
		var original := board.shot.duplicate(true)
		var start := _grab(1)
		var right := Vector2(line.LABELS + line._timeline_width() + 12,start.y)
		for i in range(5):
			await _drag(right + Vector2(i%2,0))
			_check(roundi(line._view_start*60) == 6*i, "短い場面は前回のガイドまで %d" % i)
		_mouse(right,false,MOUSE_BUTTON_LEFT)
		await _settle()
		_check(roundi(board.shot.tracks[0].start*60) == roundi(right.x - line.LABELS) - 2, "短い場面の確定先")
		_check(board.shot.duration == board.shot.tracks[0].end and board.shot.duration > 3.0, "移動と同時に延長")
		_check(board.undo_edit() and board.shot == original, "一度で尺も帯も戻す")
		for ctrl in [true,false]:
			board.edit_shot({"duration": 8.0, "layer_order":"free", "tracks":[
				{"id":"gate","kind":"text","layer":1,"start":100.0/60,"end":140.0/60},
				{"id":"fixed","kind":"text","layer":2,"start":100.0/60,"end":140.0/60}]})
			line.set_scale_level(18)
			line.scroll_to_time(0)
			await _settle()
			var held := _grab(1)
			var arrow := InputEventKey.new()
			arrow.keycode = KEY_DOWN
			arrow.ctrl_pressed = ctrl
			arrow.pressed = true
			root.push_input(arrow,true)
			await _settle()
			_mouse(held,false,MOUSE_BUTTON_LEFT)
			await _settle()
			var moved: Dictionary = board.shot.tracks.filter(func(t): return t.id == "gate")[0]
			var other: Dictionary = board.shot.tracks.filter(func(t): return t.id == "fixed")[0]
			_check(moved.layer == 2 and roundi(moved.start*60)==140 and roundi(moved.end*60)==180, "下へ移動して衝突回避 Ctrl=%s"%ctrl)
			_check(other.layer == 2 and roundi(other.start*60)==100 and roundi(other.end*60)==140, "移動先の帯は不変")
		board.edit_shot({"duration": 8.0, "layer_order":"free", "tracks":[
			{"id":"gate","kind":"text","layer":1,"start":100.0/60,"end":140.0/60},
			{"id":"next","kind":"text","layer":1,"start":160.0/60,"end":200.0/60},
			{"id":"fixed","kind":"text","layer":2,"start":100.0/60,"end":140.0/60}]})
		line.set_scale_level(18)
		line.scroll_to_time(0)
		await _settle()
		var origin := _grab(1)
		var down := InputEventKey.new()
		down.keycode = KEY_DOWN
		down.pressed = true
		root.push_input(down,true)
		await _settle()
		_check(not line._group_plan.is_empty(), "下段の帯を避ける")
		await _drag(origin + Vector2(48,0))
		_check(line._group_plan.is_empty() and roundi(line._band_guide[1]*60)==160, "元段へ戻ると隣の手前に収まる")
		var over := origin + Vector2(60,0)
		await _drag(over)
		_mouse(over,false,MOUSE_BUTTON_LEFT)
		await _settle()
		var gate: Dictionary = board.shot.tracks.filter(func(t): return t.id == "gate")[0]
		_check(gate.layer == 1 and roundi(gate.start*60)==200, "同じ段でさらに右へ運ぶと隣を越える")
	board.free()
	print("左右送り 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
