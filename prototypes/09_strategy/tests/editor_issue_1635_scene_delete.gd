# 実機で行を押したまま削除した結果と照合する。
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
		panel.sync_rows()
		var bar := board.find_child("StoryMainMenu",true,false) as HBoxContainer
		_check(not bar._available("現在のシーンを削除"),"Rootの削除不可")
		await _held(panel,0,KEY_DELETE)
		_check(model.tracks.size()==1 and model.editor_scenes.size()==2,"Rootと帯を保護")
		await _held(panel,2,KEY_DELETE)
		var dialog := root.find_child("StorySceneDelete",true,false) as Window
		_check(dialog!=null and dialog.size==Vector2i(302,204) and dialog._cancel.has_focus(),"別の行の確認")
		if not dialog:
			board.free()
			continue
		await _key_in_window(dialog,KEY_ESCAPE)
		_check(model.editor_scenes.size()==2 and not is_instance_valid(dialog),"Esc")
		await _held(panel,2,KEY_DELETE)
		dialog = root.find_child("StorySceneDelete",true,false)
		dialog._ok.pressed.emit()
		await _settle()
		_check(is_same(board.shot,model) and board.time==1.5 and model.editor_scenes==[a],"別の行だけ削除")
		_check(board.undo_edit() and model.editor_scenes.size()==2,"元に戻す")
		board._navigation.enter(board,model.editor_scenes[0])
		board.add_short_text()
		await _settle()
		_check(bar._available("現在のシーンを削除"),"編集メニュー")
		bar.actions["現在のシーンを削除"].call()
		await _settle()
		dialog = root.find_child("StorySceneDelete",true,false)
		_check(dialog!=null and dialog.size==Vector2i(342,204) and dialog._cancel.has_focus(),"現在の面の確認")
		if not dialog:
			board.free()
			continue
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			dialog.get_texture().get_image().save_png(path.replace(".png","-%d.png"%extent.y))
		await _key_in_window(dialog,KEY_ENTER)
		_check(model.editor_scenes.size()==2 and not is_instance_valid(dialog),"既定はキャンセル")
		await _held(panel,1,KEY_DELETE)
		dialog = root.find_child("StorySceneDelete",true,false)
		dialog._ok.grab_focus()
		await _key_in_window(dialog,KEY_ENTER)
		_check(model.editor_scenes.size()==1 and board._scene_title()=="町","次の面を開く")
		await _held(panel,1,KEY_DELETE)
		_check(is_same(board.shot,model) and not model.has("editor_scenes"),"空の最後の面を削除してRoot")
		_check(board.undo_edit() and model.editor_scenes.size()==1,"最後の面を復元")
		board._navigation.create_scene(board,"裏門",{})
		board.seek(0.5)
		board._panel_layout._detach("scenes")
		await _settle()
		await _held(panel,1,KEY_DELETE)
		_check(model.editor_scenes.size()==1 and board._scene_title()=="裏門" and board.time==0.5,"別窓で他の行を削除しても現在面は維持")
		board._panel_layout._integrate("scenes")
		board._navigation.back_to(board,0)
		await _settle()
		var locked: Dictionary = board._new_track(Board.Cuts.COMPOSITION)
		locked.shot = {"scene_name":"鍵","duration":8.0,"tracks":[]}
		locked.locked = true
		board._place_new_track(locked)
		board._changed("子を追加")
		board.select_track(0)
		await _settle()
		await _held(panel,panel.rows.size()-1,KEY_DELETE,2)
		_check(board.shot.tracks.size()==2 and board.selected==0,"鍵の行から選択帯を削除しない")
		board.free()
	print("シーン削除 成功 %d 失敗 %d"%[passed,failed])
	quit(int(failed>0))


func _held(panel: Control,row: int,code: Key,count := 1) -> void:
	var win := panel.get_window()
	var press := InputEventMouseButton.new()
	press.position = panel.get_global_transform_with_canvas() * Vector2(42,37+row*28)
	press.global_position = press.position
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	win.push_input(press,true)
	var key := InputEventKey.new()
	key.ctrl_pressed = false
	key.keycode = code
	for i in count:
		key.pressed = true
		win.push_input(key,true)
		key.pressed = false
		win.push_input(key,true)
	press.pressed = false
	press.button_mask = 0
	win.push_input(press,true)
	await _settle()
