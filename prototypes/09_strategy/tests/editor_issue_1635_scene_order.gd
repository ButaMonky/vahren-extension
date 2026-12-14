extends "res://tests/editor_issue_1635_panel_lists.gd"


func _drag(panel: Control, y: int, delta: int, right := false, capture := "") -> void:
	var start := panel.get_global_transform_with_canvas() * Vector2(43,y)
	var mask := MOUSE_BUTTON_MASK_RIGHT if right else MOUSE_BUTTON_MASK_LEFT
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = start if down else start + Vector2(0,delta)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = mask if down else 0
		panel.get_window().push_input(event,true)
		if down:
			var motion := InputEventMouseMotion.new()
			motion.position = start + Vector2(0,delta)
			motion.global_position = motion.position
			motion.button_mask = mask
			panel.get_window().push_input(motion,true)
			await _settle()
			if not capture.is_empty():
				root.get_texture().get_image().get_region(Rect2i(panel.get_global_rect())).save_png(capture)
	await _settle()


func _run() -> void:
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
		var model := {"duration": 8.0, "layer_order": "free", "tracks": []}
		board.edit_shot(model)
		board.add_short_text()
		board.seek(1.5)

		var panel := board._scenes
		board._panel_layout._set_open("scenes",true)
		await _settle()
		var split := board.find_child("StoryColumnSplit",true,false) as SplitContainer
		if split:
			split.split_offset += 149 - int(panel.size.x)
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			path = path.replace(".png","-%d.png" % extent.y)
			root.get_texture().get_image().get_region(Rect2i(panel.get_global_rect())).save_png(path)
		var entries := []
		for i in range(1,5):
			entries.append({"id":"s%d" % i, "shot":{"scene_name":"Scene%d" % i,"duration":8.0,"tracks":[]}})
		model.editor_scenes = entries
		board._changed("準備",board._edit_view())
		await _settle()
		var tracks: Array = model.tracks.duplicate(true)
		await _drag(panel,37,84)
		await _drag(panel,65,20)
		_check(entries[0].id == "s1" and is_same(board.shot,model),"Root固定と短い移動")
		await _drag(panel,65,21,false,path.replace(".png","-drag.png"))
		_check(entries[1].id == "s1" and board.time == 1.5 and model.tracks == tracks,"下へ移動し時刻と帯を維持")
		_check(board.undo_edit() and model.editor_scenes[0].id == "s1","順序を戻す")
		_check(board.redo_edit() and model.editor_scenes[1].id == "s1","順序を再適用")
		await _click(panel,43,2)
		var current: Dictionary = board.shot
		board.seek(2.0)
		await _drag(panel,93,-17)
		_check(is_same(current,board.shot) and is_same(model.editor_scenes[0].shot,current) and panel.rows.find(-1)==1,"上に移した編集中の面を保持")
		await _drag(panel,37,84)
		_check(is_same(current,board.shot),"Rootのドラッグで切り替わらない")
		await _drag(panel,65,int(panel.size.y)+10)
		_check(is_same(current,model.editor_scenes[0].shot),"領域外は中止")
		await _drag(panel,65,180)
		_check(is_same(model.editor_scenes[3].shot,current) and board.time == 2,"余白で末尾")
		await _drag(panel,65,56)
		_check(is_same(current,board.shot) and model.editor_scenes[2].id == "s2","別の行を動かしても切替なし")
		await _click(panel,43,0)
		_check(is_same(board.shot,model) and board.undo_edit() and model.editor_scenes[1].id == "s1","Rootに戻り順序を取り消す")
		for i in 40:
			model.editor_scenes.append({"id":"extra%d"%i,"shot":{"duration":8.0,"scene_name":"同名","tracks":[]}})
		panel.sync_rows()
		await _settle()
		await _drag(panel,120,-84,true)
		_check(panel._scroll.value == 3 and panel._row_at(Vector2(43,39)) == 3,"右ドラッグで3行送り")
		board.free()
		await _check_dirty_caption()
	print("シーン順 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))


# 独立面を開いたまま行を並べ替える。履歴は親に帰ってから、未保存の印はその場で変える。
func _check_dirty_caption() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var text := {"id":"note", "kind":"text", "layer":1, "start":0.0, "end":5.0, "properties":{"text":"本文"}}
	var child := {"id":"inner", "kind":Board.Cuts.COMPOSITION, "layer":2, "start":0.0, "end":6.0,
		"shot":{"scene_name":"埋め込み", "duration":6.0, "tracks":[]}}
	var model := {"duration":8.0, "layer_order":"free", "tracks":[text, child], "editor_scenes":[
		{"id":"a", "shot":{"scene_name":"A", "duration":8.0, "tracks":[]}},
		{"id":"b", "shot":{"scene_name":"B", "duration":8.0, "layer_order":"free", "tracks":[text.duplicate(true)]}}]}
	board.edit_shot(model)
	board.seek(1.25)
	board._show_aux_bars(true)
	board._panel_layout._set_open("scenes", true)
	await _settle()
	var panel := board._scenes
	var caption := board._history_status
	var original := model.duplicate(true)
	var swapped := model.duplicate(true)
	swapped.editor_scenes.reverse()
	_check(Board.Cuts.validate(model).is_empty() and caption.is_visible_in_tree() and caption.text.is_empty(),
		"保存済みの場面と補助操作バー")
	await _click(panel, 43, 2)
	board.select_track(0)
	board.seek(2.0)
	var current := board.shot
	var history := board.get_edit_history()
	var counts := [0, 0]
	board.edited.connect(func(): counts[0] += 1)
	board.history_changed.connect(func(): counts[1] += 1)
	await _drag(panel, 65, 21)
	_check(model == swapped and is_same(current, model.editor_scenes[0].shot) and board.is_edit_dirty(),
		"独立面の順序だけ変えて編集中の面を維持")
	_check(caption.text == "未保存", "独立面で並べ替えた時点で未保存を表示")
	await _drag(panel, 65, 21)
	_check(model == original and not board.is_edit_dirty() and caption.text.is_empty(), "同じ面で順序を戻すと印が消える")
	await _drag(panel, 65, 21)
	_check(is_same(board.shot, current) and board.time == 2.0 and board.selected == 0,
		"時刻と帯の選択を保つ")
	_check(board.get_edit_history() == history and counts == [3, 0], "並べ替えごとの編集通知だけを送り、履歴は増やさない")
	await _click(panel, 43, 0)
	_check(is_same(board.shot, model) and board.time == 1.25 and board.selected == 0
		and board.get_edit_history().position == 1 and caption.text == "未保存", "親へ戻ると履歴1件")
	_check(board.undo_edit() and model == original and caption.text.is_empty(), "親で順序を取り消すと印が消える")
	_check(board.redo_edit() and model == swapped and caption.text == "未保存", "やり直すと印も戻る")
	await _click(panel, 43, 1)
	_check(board.shot.get("scene_name") == "B" and caption.text == "未保存", "未保存のまま同じ独立面に再入場")
	await _drag(panel, 65, 21)
	_check(model == original and not board.is_edit_dirty(), "再入場後に元の順へ戻して保存時と一致")
	_check(caption.text.is_empty(), "親へ戻る前に未保存の印が消える")
	await _click(panel, 43, 0)
	await _click(panel, 43, 3)
	await _drag(panel, 93, 21)
	_check(board.shot.get("scene_name") == "埋め込み" and model == original and caption.text.is_empty()
		and board.get_edit_history().position == 0, "埋め込み面では並べ替えない")
	board.free()
