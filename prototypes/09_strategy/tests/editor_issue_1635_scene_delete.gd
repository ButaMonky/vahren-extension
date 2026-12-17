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
		await _scene_minus_states()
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


# 既存の見た目の判定だけを照合し、実クリックで以前からの動作も確認する。
func _scene_minus_states() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var model := {"duration":8.0, "layer_order":"free", "tracks":[], "editor_scenes":[
		{"id":"a","shot":{"scene_name":"門","duration":8.0,"tracks":[],"scene_settings":{"label":"Town"}}},
		{"id":"b","shot":{"scene_name":"原","duration":8.0,"tracks":[],"scene_settings":{"label":"Meadow"}}}]}
	board.edit_shot(model)
	var panel: Control = board._scenes
	board._panel_layout._set_open("scenes",true)
	await _settle()
	_check(panel.rows.has(-1) and board._navigation.current_scene(board).is_empty(), "Rootと子の行を表示")
	_check(_minus_ink(panel) == Color("999999"), "Rootの削除は無効色")
	await _click_minus(panel)
	_check(root.find_child("StorySceneDelete",true,false) == null and model.editor_scenes.size() == 2, "Rootの減号で削除しない")
	board._navigation.enter(board,model.editor_scenes[1])
	board.add_short_text()
	board.select_track(-1)
	await _settle()
	_check(panel.rows.has(-1) and board.selected == -1 and not board._navigation.current_scene(board).is_empty(), "別場面を編集中で帯は未選択")
	_check(_minus_ink(panel) == Color.WHITE, "編集中の独立面では減号が白")
	panel._choose_label("Town")
	await _settle()
	_check(not panel.rows.has(-1) and not panel.rows.is_empty(), "絞り込みで編集中のシーンだけ一覧から外れる")
	_check(_minus_ink(panel) == Color("999999"), "現在行が一覧から外れたときの減号は無効色")
	await _click_minus(panel)
	_check(root.find_child("StorySceneDelete",true,false) == null and model.editor_scenes.size() == 2, "非表示の現在行を減号で削除しない")
	panel._choose_label(null)
	await _settle()
	await _click_minus(panel)
	var dialog := root.find_child("StorySceneDelete",true,false) as Window
	_check(is_instance_valid(dialog) and dialog._cancel.has_focus(), "有効の減号から従来の確認を開く")
	if dialog:
		await _key_in_window(dialog,KEY_ESCAPE)
	_check(model.editor_scenes.size() == 2 and board._scene_title() == "原", "確認の取消後も現在面を維持")
	board._panel_layout._detach("scenes")
	await _settle()
	_check(panel.get_window() != root and panel.rows.has(-1) and _minus_ink(panel) == Color.WHITE, "分離後も選べる減号は白")
	board._panel_layout._integrate("scenes")
	board._navigation.back_to(board,0)
	await _settle()
	_check(panel.get_window() == root and _minus_ink(panel) == Color("999999"), "統合しRootへ戻ると再び無効色")
	board.free()
	await _settle()


# 修正前の一覧描画は状態を見ず白を指定していた。
func _minus_ink(panel: Control) -> Color:
	if not panel.has_method("_scene_minus_ink"):
		return Color.WHITE
	return panel._scene_minus_ink()


func _click_minus(panel: Control) -> void:
	var at := panel.get_global_transform_with_canvas() * Vector2(panel.size.x - 36.0,12.0)
	var host := panel.get_window()
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		host.push_input(event,true)
	await _settle()
