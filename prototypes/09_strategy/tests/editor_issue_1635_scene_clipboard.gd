# 実機で行を押したままコピー・貼り付けした順序と照合する。
extends "res://tests/editor_issue_1635_scene_rename.gd"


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
		var a := {"id":"a","shot":{"scene_name":"門","duration":8.0,"tracks":[],"scene_settings":{"label":"Town"}}}
		var b := {"id":"b","shot":{"scene_name":"町","duration":8.0,"tracks":[]}}
		model.editor_scenes = [a,b]
		board._add_marker()
		panel.sync_rows()
		await _settle()
		var menu := await _scene_menu(board,0)
		_check(menu.is_item_disabled(menu.get_item_index(4)),"未コピー")
		menu.id_pressed.emit(3)
		menu.hide()
		await _settle()
		menu = await _scene_menu(board,2)
		_check(menu.get_item_index(4)>=0 and not menu.is_item_disabled(menu.get_item_index(4)),"コピー後")
		if menu.get_item_index(4)<0:
			print("一覧 ",panel.rows," ",panel.size," ",board._scene_title())
			board.free()
			continue
		menu.id_pressed.emit(4)
		menu.hide()
		await _settle()
		_check(model.editor_scenes.size()==3 and is_same(model.editor_scenes[1].shot,board.shot),"指定行の直前に貼り付け")
		_check(board.time==1.5 and board._markers().size()==1 and board.shot.tracks.size()==1 and not board.shot.has("editor_scenes"),"Rootの帯とマーク")
		board._navigation.back_to(board,0)
		_check(board.undo_edit() and model.editor_scenes.size()==2,"貼り付けの取り消し")
		await _settle()
		await _held(panel,1,KEY_C)
		_check(is_same(board.shot,model),"押下コピーで面を切り替えない")
		var original: Dictionary = model.editor_scenes[0]
		original.shot.scene_name = "改名"
		await _held(panel,0,KEY_V)
		_check(model.editor_scenes.size()==3 and is_same(board.shot,model.editor_scenes[0].shot),"Rootの直後")
		_check(board._scene_title()=="改名" and board.shot.get("scene_settings",{}).get("label")=="Town","改名後の参照先とラベル")
		board.add_short_text()
		_check(original.shot.tracks.is_empty() and board.shot.tracks.size()==1,"貼った後は独立")
		board._panel_layout._detach("scenes")
		await _settle()
		await _held(panel,3,KEY_V)
		_check(model.editor_scenes.size()==4 and is_same(model.editor_scenes[2].shot,board.shot) and board.shot.tracks.is_empty(),"別窓で繰り返し貼り付け")
		board._panel_layout._integrate("scenes")
		board._navigation.back_to(board,0)
		board.add_short_text()
		_check(board.undo_edit() and not board._navigation.copied_scene(board).is_empty(),"無関係な履歴で消さない")
		var replacement := original.duplicate(true)
		board._navigation.enter(board,model.editor_scenes[1])
		board._navigation.delete_scene(board)
		model.editor_scenes.insert(1,replacement)
		_check(board._navigation.copied_scene(board).is_empty(),"同じIDの別の面には移らない")
		board._navigation.copy_scene({})
		board.edit_shot({"duration":8.0,"tracks":[]})
		_check(board._navigation.copied_scene(board).is_empty(),"作品をまたがない")
		board.free()
	print("シーン参照コピー 成功 %d 失敗 %d"%[passed,failed])
	quit(int(failed>0))


func _scene_menu(board: Control,row: int) -> PopupMenu:
	await _right(board._scenes,Vector2(42,37+row*28))
	return board.find_child("StoryListMenu",true,false) as PopupMenu


func _held(panel: Control,row: int,code: Key) -> void:
	var win := panel.get_window()
	var press := InputEventMouseButton.new()
	press.position = panel.get_global_transform_with_canvas() * Vector2(42,37+row*28)
	press.global_position = press.position
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	win.push_input(press,true)
	var key := InputEventKey.new()
	key.ctrl_pressed = true
	key.keycode = code
	key.pressed = true
	win.push_input(key,true)
	press.pressed = false
	press.button_mask = 0
	win.push_input(press,true)
	await _settle()
