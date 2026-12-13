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


func _open(board: Control, point: Vector2) -> bool:
	_click(point,true)
	_click(point,true,true)
	await _settle()
	return not board._navigation.parents.is_empty()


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
		board._panel_layout._set_open("scenes",true)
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
		_check(not await _open(board,point+Vector2(0,32)),"テキストは開かない")
		_check(not await _open(board,point+Vector2(0,64)),"鍵付きは開かない")
		_click(point,true,false,24)
		_check(board.shot.tracks[0].start>0 and board.undo_edit() and board.shot==before,"Altドラッグと取消")
		await _settle()
		board.seek(201.0/60)
		_click(point,true)
		_check(board.time==201.0/60 and board.find_child("StoryCompositionEdit",true,false)==null,"Alt単独は親の位置を維持")
		var document := board.shot
		var timeline_panel: Control = board._panel_layout._panels.timeline
		var region := timeline_panel.get_global_rect()
		var content := line.get_global_rect()
		var scenes := board._scenes
		var parent_point := scenes.get_global_transform_with_canvas()*Vector2(40,36)
		var child_point := parent_point + Vector2(0,scenes.ROW)
		var frames := line.frame_range
		frames.anchor = 120
		frames.current = 60
		for set_child in [false, true]:
			_click(child_point,false)
			await _settle()
			_check(board._navigation.parents.size()==1 and frames.anchor<0,"子の範囲は独立")
			if set_child:
				frames.anchor = 2
				frames.current = 5
			_click(parent_point,false)
			await _settle()
			_check(frames.anchor==120 and frames.current==60 and not frames.extending,"親の逆向き範囲を復元")
			_check(board.time==201.0/60 and board.shot==before and not board.is_edit_dirty()
				and not board.can_undo_edit() and line.scale_level()==18,"親の位置・倍率・履歴を維持")
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty() and extent.x==1920:
			root.get_texture().get_image().save_png(capture.get_basename()+"-parent.png")
		var opened := await _open(board,point)
		_check(opened and board.find_child("StoryCompositionEdit",true,false)==null and line._band_id.is_empty(),"窓を開かずAltダブルクリック")
		if not opened:
			board.free()
			continue
		_check(frames.anchor==2 and frames.current==5,"帯からも子の範囲を復元")
		_check(board._scene_title()=="霧の渡し場" and board._navigation.parents[0].view.time==201.0/60,"子を開いて親の位置を維持")
		print(extent," パネル ",region," → ",timeline_panel.get_global_rect()," 内側 ",content," → ",line.get_global_rect()," 一覧 ",scenes.rows)
		_check(board._timeline==line and timeline_panel.get_global_rect()==region and scenes.rows==[-2,-1],"同じパネルと一覧")
		board.seek(22.0/60)
		board.add_short_text()
		_check(document.tracks[0].shot.tracks.size()==2 and board.is_edit_dirty(),"親の作品にも変更を反映")
		_check(board.undo_edit() and document==before and not board.is_edit_dirty(),"子だけを取消")
		_click(parent_point,false)
		await _settle()
		_check(board.shot==before and not board.can_undo_edit() and line.scale_level()==18,"戻るだけでは履歴を作らない")
		opened = await _open(board,point+Vector2(30,0))
		if not opened:
			_check(false,"中間点上から子を再度開く")
			board.free()
			continue
		_check(board.time==22.0/60,"前回の子の時刻を復元")
		board.seek(216.0/60)
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if path:
			root.get_texture().get_image().save_png(path if extent.x==1920 else path.get_basename()+"-small.png")
		board.add_short_text()
		board.add_short_text()
		board.mark_edit_saved()
		_check(not board.is_edit_dirty(),"子を開いていても作品全体を保存基準にする")
		_click(parent_point,false)
		await _settle()
		_check(board.shot.tracks[0].shot.tracks.size()==3 and board.time==201.0/60 and not board.is_edit_dirty(),"親の位置と保存状態を維持")
		_check(board.undo_edit() and board.shot==before and board.is_edit_dirty(),"子の変更を一度で取消")
		_check(not board._child_positions.is_empty(),"反映後も位置を保持")
		board._select_band(0,false)
		board._remove_bands(false)
		_check(board._child_positions.is_empty(),"削除で古い位置を破棄")
		var replacement: Dictionary = before.tracks[0].duplicate(true)
		replacement.shot.scene_name = "別の子"
		board.shot.tracks.push_front(replacement)
		board._changed("同じIDの子を追加")
		board._navigation.enter(board,replacement)
		_check(frames.anchor<0,"削除済みIDの範囲を再利用しない")
		board._navigation.back_to(board,0)
		board._child_positions[replacement.id] = 2.0
		_check(board.restore_edit_history_position(0) and board._child_positions.is_empty(),"削除をまたいで元の子へ戻る")
		board._child_positions[replacement.id] = 1.0
		board.edit_shot(_sample(board))
		_check(board._child_positions.is_empty(),"別の親に時刻を持ち越さない")
		var child: Dictionary = board.shot.tracks[0]
		var grandchild: Dictionary = child.duplicate(true)
		grandchild.id = "grandchild"
		grandchild.layer = 2
		child.shot.tracks.append(grandchild)
		var project := {"events":[{"id":"intro","nodes":[{"kind":"shot","id":"main","shot":board.shot}]}]}
		board.edit_shot(board.shot,project,"intro","main")
		board._key_clipboard_origin = board._clipboard_scene()
		board._navigation.enter(board,child)
		_check(not board._key_clipboard_from_current_shot(),"親子の同じ帯IDは別の貼り付け先")
		board._open_embedded_scene(grandchild)
		await _settle()
		var dialog := board.find_child("StoryCompositionEdit",true,false) as ConfirmationDialog
		if dialog:
			var inner := dialog.find_child("StoryCompositionWorkbench",true,false) as Control
			var branch: Dictionary = inner.shot
			for depth in 3:
				var extra: Dictionary = grandchild.duplicate(true)
				extra.id = "depth%d" % depth
				branch.tracks.append(extra)
				branch = extra.shot
			dialog.confirmed.emit()
			await _settle()
			_check(is_instance_valid(dialog) and dialog.visible and grandchild.shot.tracks.size()==1,
				"Rootから深さを超えると窓を閉じず修正できる")
			if not is_instance_valid(dialog):
				board.free()
				continue
			inner.shot.tracks.pop_back()
			inner.add_short_text()
			dialog.confirmed.emit()
			await _settle()
		_check(grandchild.shot.tracks.size()==2 and board.is_edit_dirty(),"従来の設定欄でも孫に反映")
		board._navigation.enter(board,grandchild)
		_check(board._navigation.parents.size()==2,"孫へ移動")
		frames.anchor = 13
		frames.current = 13
		board._navigation.back_to(board,0)
		board._navigation.enter(board,child)
		board._navigation.enter(board,grandchild)
		_check(frames.anchor==13 and frames.current==13,"直接戻った孫の単一コマを復元")
		board._navigation.back_to(board,0)
		_check(board._key_clipboard_from_current_shot() and board._navigation.parents.is_empty(),"Rootへ直接戻る")
		_check(board.shot.tracks[0].shot.tracks[1].shot.tracks.size()==2 and board.undo_edit()
			and board.shot.tracks[0].shot.tracks[1].shot.tracks.size()==1,"親で孫の変更も取消")
		board._navigation.enter(board,board.shot.tracks[0])
		var reused: Dictionary = board.shot.tracks[1].duplicate(true)
		_check(board._child_positions.is_empty(),"再入場直後は孫の再生位置なし")
		board._select_band(1,false)
		board._remove_bands(false)
		_check(board.shot.tracks.size()==1,"孫を削除")
		board.shot.tracks.append(reused)
		board._changed("同じIDの孫を追加")
		board._navigation.enter(board,reused)
		_check(frames.anchor<0,"孫のID再利用で以前の範囲を引き継がない")
		board.free()
	print("子シーン移動 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
