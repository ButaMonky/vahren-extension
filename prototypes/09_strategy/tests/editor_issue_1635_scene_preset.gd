extends "res://tests/editor_issue_1635_scene_rename.gd"

const Presets := preload("res://scripts/strategy/cutscene_scene_preset.gd")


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
		var tag := "町\\門"
		var caption := "朝の門"
		if FileAccess.file_exists(Presets.path_for(caption,tag)):
			caption += str(Time.get_ticks_usec())
		var path := Presets.path_for(caption,tag)
		var dialog := await _register_scene(board,caption,tag)
		_check(dialog.title=="プリセットを作成 - シーン" and dialog.caption.has_focus(),"名前とラベルの小窓")
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			dialog.get_texture().get_image().save_png(capture.replace(".png","-%d.png"%extent.y))
		await _key_in_window(dialog,KEY_ENTER)
		_check(FileAccess.file_exists(path) and model==before,"登録しても作品は変わらない")
		if not FileAccess.file_exists(path):
			board.free()
			continue
		board.add_short_text()
		await _settle()
		for accept in [false,true]:
			dialog = await _register_scene(board,caption,tag)
			await _key_in_window(dialog,KEY_ENTER)
			var confirm := root.find_child("StoryScenePresetOverwrite",true,false) as ConfirmationDialog
			_check(confirm!=null and confirm.visible,"同名の上書き確認")
			if not confirm:
				continue
			if accept:
				confirm.confirmed.emit()
			else:
				confirm.canceled.emit()
			await _settle()
			await _right(panel,Vector2(43,100))
			var menu := board.find_child("StoryListMenu",true,false) as PopupMenu
			_check(menu!=null and menu.get_item_index(7)>=0 and not menu.is_item_disabled(menu.get_item_index(7)),"余白から追加")
			var branch := menu
			for folder in ["シーンをプリセットから追加","町","門"]:
				var slot := _find(branch,folder)
				branch.set_focused_item(slot)
				await _key_in_window(root,KEY_RIGHT)
				await create_timer(0.32).timeout
				branch = branch.get_item_submenu_node(slot)
				_check(branch.visible,folder+"を開く")
			var index := _find(branch,caption)
			_check(index>=0,"ラベル階層から選択")
			branch.set_focused_item(index)
			await _settle()
			if not capture.is_empty() and not accept:
				print("メニュー ",menu.position," ",branch.position," ",branch.size)
				root.get_texture().get_image().save_png(capture.replace(".png","-list-%d.png"%extent.y))
			await _key_in_window(root,KEY_ENTER)
			_check(not is_instance_valid(menu) or not menu.visible,"追加後はメニューを閉じる")
			await _settle()
			_check(board._scene_title()==caption and board.shot.tracks.size()==(2 if accept else 1),"取消時は旧版、上書き時は新版")
			_check(board._markers().size()==1 and board.shot.get("scene_settings",{}).get("label")==tag,"マークとラベル")
			_check(not board.shot.has("editor_scenes") and not is_same(model.tracks[0],board.shot.tracks[0]),"一覧は含めず独立")
			board._navigation.back_to(board,0)
			await _settle()
		_check(model.editor_scenes.size()==3 and board.undo_edit() and model.editor_scenes.size()==2,"追加を取り消す")
		DirAccess.remove_absolute(path)
		board.free()
	print("シーンプリセット 成功 %d 失敗 %d"%[passed,failed])
	quit(int(failed>0))


func _find(menu: PopupMenu, title: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i)==title:
			return i
	return -1


func _register_scene(board: Control, caption: String, tag: String) -> Window:
	await _right(board._timeline,Vector2(42,board._timeline._scroll_y()+12))
	var menu := board.find_child("StorySceneHeadingMenu",true,false) as PopupMenu
	_check(not menu.is_item_disabled(menu.get_item_index(8)),"見出しからプリセット作成")
	menu.id_pressed.emit(8)
	menu.hide()
	await _settle()
	var dialog := root.find_child("StoryScenePreset",true,false) as Window
	dialog.caption.text = caption
	dialog.tag.text = tag
	await _settle()
	return dialog
