extends "res://tests/editor_issue_1641_main_menu.gd"


func _click(point: Vector2, alt: bool, twice := false, distance := 0.0) -> void:
	for down in [true,false]:
		var at := point if down else point + Vector2(distance,0)
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.global_position = at
		motion.alt_pressed = alt
		motion.button_mask = 0 if down else MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion,true)
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.alt_pressed = alt
		event.double_click = twice and down
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event,true)


func _open(board: Control, point: Vector2) -> ConfirmationDialog:
	_click(point,true)
	_click(point,true,true)
	await _settle()
	return board.find_child("StoryCompositionEdit",true,false) as ConfirmationDialog


func _sample(board: Control) -> Dictionary:
	var child: Dictionary = board._new_track(Board.Cuts.COMPOSITION)
	child.merge({"layer":1,"start":0.0,"end":5.5,"midpoints":[2.0],"shot":{"scene_name":"霧の渡し場","duration":8.0,
		"layer_order":"free","tracks":[{"kind":"text","id":"greeting","layer":1,"start":0.0,"end":6.0,
		"properties":{"text":"舟が来たぞ。"}}]}},true)
	var other := child.duplicate(true)
	other.merge({"id":"other","layer":3,"locked":true},true)
	var track := {"id":"note","layer":2,"kind":"text","start":0.0,"end":4.0,"properties":{"text":"案内"}}
	return {"duration":10.0,"layer_order":"free","tracks":[child,track,other]}


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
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
		board.edit_shot({"duration":10.0,"tracks":[]})
		board.edit_shot(_sample(board))
		var line := board._timeline
		await _settle()
		line.set_scale_level(18)
		line.scroll_to_time(0)
		await _settle()
		var point := line.get_global_transform_with_canvas()*Vector2(line.pixel(1.5),line.HEADER+18)
		var before := board.shot.duplicate(true)
		_click(point,false)
		_click(point,false,true)
		_check(board.find_child("StoryCompositionEdit",true,false)==null and board.selected==0,"通常は選択")
		_check(await _open(board,point+Vector2(0,32))==null,"テキストは開かない")
		_check(await _open(board,point+Vector2(0,64))==null,"鍵付きは開かない")
		_click(point,true,false,24)
		_check(board.shot.tracks[0].start>0 and board.undo_edit() and board.shot==before,"Altドラッグと取消")
		await _settle()
		board.seek(201.0/60)
		_click(point,true)
		_check(board.time==201.0/60 and board.find_child("StoryCompositionEdit",true,false)==null,"Alt単独は親の位置を維持")
		var dialog := await _open(board,point)
		_check(dialog!=null and dialog.visible and line._band_id.is_empty(),"Altダブルクリック")
		if not dialog:
			board.free()
			continue
		var nested := dialog.find_child("StoryCompositionWorkbench",true,false) as Control
		_check(nested._scene_title()=="霧の渡し場" and board.time==201.0/60,"子を開いて親の位置を維持")
		nested.seek(22.0/60)
		nested.add_short_text()
		dialog.canceled.emit()
		await _settle()
		_check(board.shot==before and not board.can_undo_edit(),"キャンセルで作品と履歴を維持")
		dialog = await _open(board,point+Vector2(30,0))
		if not dialog:
			_check(false,"子を再度開く")
			board.free()
			continue
		nested = dialog.find_child("StoryCompositionWorkbench",true,false)
		_check(nested.time==22.0/60 and board.time==201.0/60,"前回の子の時刻を復元")
		nested.seek(216.0/60)
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if path:
			root.get_texture().get_image().save_png(path if extent.x==1920 else path.get_basename()+"-small.png")
		nested.add_short_text()
		dialog.confirmed.emit()
		await _settle()
		_check(board.shot.tracks[0].shot.tracks.size()==2 and board.time==201.0/60,"反映して親へ戻る")
		_check(board.undo_edit() and board.shot==before,"子の変更を一度で取消")
		_check(not board._child_positions.is_empty(),"反映後も位置を保持")
		board._select_band(0,false)
		board._remove_bands(false)
		_check(board._child_positions.is_empty(),"削除で古い位置を破棄")
		var replacement: Dictionary = before.tracks[0].duplicate(true)
		replacement.shot.scene_name = "別の子"
		board.shot.tracks.push_front(replacement)
		board._changed("同じIDの子を追加")
		board._child_positions[replacement.id] = 2.0
		_check(board.restore_edit_history_position(0) and board._child_positions.is_empty(),"削除をまたいで元の子へ戻る")
		board._child_positions[replacement.id] = 1.0
		board.edit_shot(_sample(board))
		_check(board._child_positions.is_empty(),"別の親に時刻を持ち越さない")
		board.free()
	print("子シーン移動 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
