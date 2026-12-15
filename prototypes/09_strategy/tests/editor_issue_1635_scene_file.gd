extends "res://tests/editor_issue_1635_scene_rename.gd"

const Files := preload("res://scripts/strategy/cutscene_scene_file.gd")


func _embed(node: Node) -> void:
	if node is FileDialog and node.name==&"StorySceneFile":
		_check(node.use_native_dialog,"通常はOSの選択窓")
		node.use_native_dialog = false


func _run() -> void:
	root.child_entered_tree.connect(_embed)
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
		model.scene_settings = {"label":"Town","width":"1280"}
		model.editor_scenes = [{"id":"other","shot":{"scene_name":"Other","duration":8.0,"tracks":[]}}]
		board._add_marker()
		await _settle()
		model.scene_name = "霧の渡し場"
		var before := model.duplicate(true)
		var dir := ProjectSettings.globalize_path("user://scene-test-"+str(Time.get_ticks_usec()))
		DirAccess.make_dir_recursive_absolute(dir)
		var path := dir.path_join("霧の渡し場.vscene")
		var dialog := await _open_file(board,true,10)
		if not dialog:
			board.free()
			continue
		_check(dialog.file_mode==FileDialog.FILE_MODE_SAVE_FILE and dialog.current_file==path.get_file(),"保存名")
		dialog.current_dir = dir
		dialog.current_file = path.get_file()
		await _settle()
		dialog.get_ok_button().pressed.emit()
		await _settle()
		_check(model==before and FileAccess.file_exists(path),"保存しても作品不変")
		if not FileAccess.file_exists(path):
			board.free()
			continue
		var saved := Files.read_scene(path)
		_check(saved.get("tracks")==model.tracks and not saved.has("editor_scenes"),"Rootの一覧を除く")
		board.add_short_text()
		await _settle()
		dialog = await _open_file(board,false,9)
		_check(dialog.file_mode==FileDialog.FILE_MODE_OPEN_FILE,"開く")
		dialog.current_dir = dir
		dialog.current_file = path.get_file()
		await _settle()
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			dialog.get_texture().get_image().save_png(capture.replace(".png","-%d.png"%extent.y))
		dialog.get_ok_button().pressed.emit()
		await _settle()
		_check(model.editor_scenes.size()==2 and board._scene_title()=="霧の渡し場" and board.shot.tracks.size()==1,"独立面で開く")
		_check(board._markers().size()==1 and board.shot.scene_settings.label=="Town","マークと設定")
		board._navigation.back_to(board,0)
		await _settle()
		await _drop_file(panel,path)
		_check(model.editor_scenes.size()==3 and is_same(board.shot,model.editor_scenes[2].shot),"一覧にドロップ")
		board._panel_layout._detach("scenes")
		await _settle()
		panel.get_window().child_entered_tree.connect(_embed)
		await _drop_file(panel,path)
		_check(model.editor_scenes.size()==4 and is_same(board.shot,model.editor_scenes[3].shot),"独立窓にドロップ")
		dialog = await _open_file(board,false,9)
		if dialog:
			_check(dialog.get_parent()==panel.get_window(),"分離窓に所属")
			dialog.canceled.emit()
			await _settle()
		_check(model.editor_scenes.size()==4 and model.tracks.size()==2,"取消で不変")
		board._panel_layout._integrate("scenes")
		board._navigation.back_to(board,0)
		_check(board.undo_edit() and model.editor_scenes.size()==3,"直前の追加を戻す")
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(dir)
		board.free()
	print("シーンファイル 成功 %d 失敗 %d"%[passed,failed])
	quit(int(failed>0))


func _open_file(board: Control, heading: bool, id: int) -> FileDialog:
	var panel: Control = board._timeline if heading else board._scenes
	var host := panel.get_window()
	await _right(panel,Vector2(42,panel._scroll_y()+12 if heading else 37))
	var menu := host.find_child("StorySceneHeadingMenu" if heading else "StoryListMenu",true,false) as PopupMenu
	_check(menu!=null and not menu.is_item_disabled(menu.get_item_index(id)),"右クリック項目")
	if not menu:
		return null
	menu.id_pressed.emit(id)
	menu.hide()
	await _settle()
	var dialog := host.find_child("StorySceneFile",true,false) as FileDialog
	_check(dialog!=null and dialog.visible,"ファイル選択窓")
	return dialog


func _drop_file(panel: Control,path: String) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = panel.get_global_transform_with_canvas()*Vector2(43,37)
	motion.global_position = motion.position
	panel.get_window().push_input(motion,true)
	await _settle()
	panel.get_window().files_dropped.emit(PackedStringArray([path]))
	await _settle()
