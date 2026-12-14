# 実機の複製窓と、確定後に開く面と元の配置を照合する。
# 一覧・見出し・上部メニュー・押下中のキーを同じ手順で確かめる。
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
		model.scene_settings = {"label":"Town","width":"1280"}
		model.editor_scenes = [{"id":"other","shot":{"scene_name":"Other","duration":8.0,"tracks":[]}}]
		board._add_marker()
		await _settle()
		var before := model.duplicate(true)
		var dialog := await _open_duplicate(board,false)
		if dialog == null:
			board.free()
			continue
		print("複製窓 ",dialog.size," ",dialog.caption.get_global_rect())
		_check(dialog.size == Vector2i(358,45) and dialog.caption.get_global_rect() == Rect2(46,12,300,21),"実寸")
		_check(dialog.title=="シーンを複製" and dialog.caption.text.is_empty() and dialog.caption.has_focus(),"空の名前で開始")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			dialog.get_texture().get_image().save_png(path.replace(".png","-%d.png"%extent.y))
		await _key_in_window(dialog,KEY_ENTER)
		_check(is_instance_valid(dialog) and dialog.visible and model==before,"空欄は閉じない")
		if not is_instance_valid(dialog):
			board.free()
			continue
		await _key_in_window(dialog,KEY_ESCAPE)
		_check(model==before and not is_instance_valid(dialog),"Escで中止")
		dialog = await _open_duplicate(board,true)
		dialog.caption.text = "Village"
		await _key_in_window(dialog,KEY_ENTER)
		_check(board._scene_title()=="Village" and board.time==1.5 and panel.rows.find(-1)==1,"Root直後に同じ位置で開く")
		_check(board.shot.tracks == before.tracks and not board.shot.has("editor_scenes") and board.shot.scene_settings == before.scene_settings,"帯とラベルを複製し一覧は入れ子にしない")
		_check(board._markers().size()==1 and not is_same(board.shot.tracks[0],model.tracks[0]),"マークと独立した帯")
		var first: Dictionary = board.shot
		var bar := board.find_child("StoryMainMenu",true,false) as HBoxContainer
		for action in ["シーンを新規作成","現在のシーンを複製","現在のシーン名を変更","現在のシーンを設定"]:
			_check(bar._available(action),action)
		var edit: PopupMenu = bar.get_child(1).get_popup()
		var scenes: PopupMenu
		for i in edit.item_count:
			if edit.get_item_text(i) == "シーン操作":
				scenes = edit.get_item_submenu_node(i)
		_check(scenes != null and not scenes.is_item_disabled(scenes.get_item_index(41272)),"編集から複製")
		if not scenes:
			board.free()
			continue
		scenes.index_pressed.emit(scenes.get_item_index(41272))
		await _settle()
		dialog = root.find_child("StorySceneDuplicate",true,false)
		dialog.caption.text = "Village"
		await _key_in_window(dialog,KEY_ENTER)
		_check(model.editor_scenes.size()==3 and is_same(board.shot,model.editor_scenes[1].shot) and model.editor_scenes[2].id=="other","同名で直後")
		_check(model.editor_scenes[0].id != model.editor_scenes[1].id and board.time==1.5,"独自IDと時刻")
		board.add_short_text()
		_check(board.shot.tracks.size()==2 and first.tracks.size()==1 and model.tracks==before.tracks,"複製先だけを変更")
		board._navigation.back_to(board,0)
		await _settle()
		_check(board.undo_edit() and model.editor_scenes.size()==3 and model.editor_scenes[1].shot.tracks.size()==1,"子の編集を戻す")
		_check(board.undo_edit() and model.editor_scenes.size()==2,"複製を戻す")
		_check(board.redo_edit() and model.editor_scenes.size()==3,"再適用")
		board._panel_layout._detach("scenes")
		await _settle()
		var win := panel.get_window()
		var press := InputEventMouseButton.new()
		press.position = panel.get_global_transform_with_canvas() * Vector2(42,65)
		press.global_position = press.position
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.button_mask = MOUSE_BUTTON_MASK_LEFT
		win.push_input(press,true)
		var key := InputEventKey.new()
		key.ctrl_pressed = true
		key.keycode = KEY_D
		key.pressed = true
		win.push_input(key,true)
		press.pressed = false
		press.button_mask = 0
		win.push_input(press,true)
		await _settle()
		dialog = win.find_child("StorySceneDuplicate",true,false)
		_check(dialog != null and dialog.visible and board._scene_title()=="Village","別窓の行を押したまま複製キー")
		if dialog:
			dialog.close_requested.emit()
			await _settle()
		_check(model.editor_scenes.size()==3 and board.shot.tracks.size()==1,"閉じても帯は増えない")
		board._panel_layout._integrate("scenes")
		await _settle()
		board._navigation.back_to(board,0)
		var child: Dictionary = board._new_track(Board.Cuts.COMPOSITION)
		child.shot = {"scene_name":"小道","duration":8.0,"tracks":[]}
		board._place_new_track(child)
		board._changed("子を追加")
		board._navigation.enter(board,child)
		board.seek(1.5)
		board._navigation.back_to(board,0)
		board.seek(0.5)
		await _settle()
		_check(board.time==0.5,"親の時刻を分ける")
		dialog = await _open_duplicate(board,false,panel.rows.size()-1)
		if dialog:
			dialog.caption.text = "子の複製"
			await _key_in_window(dialog,KEY_ENTER)
		_check(board.time==1.5 and board._scene_title()=="子の複製" and not is_same(board.shot,child.shot),"子の位置を継承")
		board.free()
	print("シーン複製 成功 %d 失敗 %d"%[passed,failed])
	quit(int(failed>0))


func _open_duplicate(board: Control, heading: bool, row := 0) -> Window:
	var panel: Control = board._timeline if heading else board._scenes
	await _right(panel,Vector2(42,panel._scroll_y()+12 if heading else 37+row*28))
	var menu := board.find_child("StorySceneHeadingMenu" if heading else "StoryListMenu",true,false) as PopupMenu
	if not menu:
		_check(false,"右メニュー")
		return null
	_check(not menu.is_item_disabled(menu.get_item_index(2)),"複製を選択できる")
	menu.id_pressed.emit(2)
	menu.hide()
	await _settle()
	return root.find_child("StorySceneDuplicate",true,false) as Window
