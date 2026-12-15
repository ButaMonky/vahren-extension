extends "res://tests/editor_issue_1635_panel_lists.gd"


# 窓の内部に実際の押下と解放を届ける。
func _press(control: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().get_center() + Vector2(control.get_window().position)
	motion.global_position = motion.position
	root.push_input(motion,true)
	await _settle()
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center() + Vector2(control.get_window().position)
		event.global_position = event.position
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)
	await _settle()


# 作成窓からRootとは独立した面を開く。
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
		var before := model.duplicate(true)
		var panel := board._scenes
		board._panel_layout._set_open("scenes",true)
		await _settle()
		await _click(panel,panel.size.x-36,-1)
		_check(model == before,"Rootで－は無効")
		await _click(panel,panel.size.x-58,-1)
		var dialog := root.find_child("StorySceneCreate",true,false) as Window
		_check(dialog != null and dialog.visible,"＋で作成画面")
		if not dialog:
			board.free()
			continue
		_check(dialog.size == Vector2i(446,367) and dialog.title == "シーンを作成","実寸")
		_check(dialog.fields.title.text == "Scene1" and dialog.fields.title.has_selection(),"名前の初期選択")
		_check(dialog.fields.width.text == "1920" and dialog.fields.height.text == "1080","初期解像度")
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			dialog.get_texture().get_image().save_png(capture.replace(".png","-%d.png" % extent.y))
		var pick := dialog.get_node("Choices_height") as MenuButton
		await _press(pick)
		_check(pick.get_popup().visible and pick.get_popup().item_count == 7,"解像度候補")
		_check(pick.get_popup().position.x == dialog.position.x + 286, "候補を高さ欄の左端に合わせる")
		pick.get_popup().hide()
		pick.get_popup().index_pressed.emit(3)
		_check(dialog.fields.width.text == "1280" and dialog.fields.height.text == "720","高さ側でも対で変更")
		dialog.fields.title.text = "朝の門"
		await _press(dialog._ok)
		_check(board._scene_title() == "朝の門" and board.shot.tracks.is_empty() and board.time == 0,"空の面に切替")
		if not model.has("editor_scenes"):
			board.free()
			continue
		_check(model.tracks == before.tracks and board.shot.scene_settings.width == "1280","Rootに帯を置かない")
		var embedded := board._new_track(Board.Cuts.COMPOSITION)
		embedded.shot = {"duration": 8.0, "layer_order":"free", "tracks":[]}
		board._place_new_track(embedded)
		board._changed("子を追加")
		board._open_embedded_scene(embedded)
		await _settle()
		var child_window := board.find_child("StoryCompositionEdit",true,false) as ConfirmationDialog
		var nested := child_window.find_child("StoryCompositionWorkbench",true,false) as Control
		nested.add_short_text()
		child_window.confirmed.emit()
		await _settle()
		_check(embedded.shot.tracks.size() == 1, "独立面から開いた子の変更を反映")
		_check(Board.Cuts.validate(model).is_empty(), "独立面を含めた入力検査")
		var damaged := model.duplicate(true)
		damaged.editor_scenes[0].shot.tracks[0].shot.duration = 0.0
		_check(not Board.Cuts.validate(damaged).is_empty(), "子の長さを検査")
		board.seek(2.0)
		await _click(panel,54,0)
		_check(is_same(board.shot,model) and model.tracks == before.tracks and board.time == 1.5,"Rootの状態")
		await _click(panel,54,1)
		_check(board.shot.tracks.size() == 1 and board.time == 2.0,"再入場")
		await _click(panel,panel.size.x-58,-1)
		dialog = root.find_child("StorySceneCreate",true,false)
		if dialog:
			dialog.fields.title.text = "朝の門"
			await _press(dialog._ok)
		_check(model.editor_scenes.size() == 2 and board.shot.tracks.is_empty(),"同名でも独立")
		await _click(panel,54,1)
		_check(board.shot.tracks.size() == 1 and panel.rows.find(-1) == 1,"1枚目に切替")
		await _click(panel,54,2)
		_check(board.shot.tracks.is_empty() and panel.rows.find(-1) == 2,"2枚目に切替")
		await _click(panel,panel.size.x-36,-1)
		_check(is_same(board.shot,model.editor_scenes[0].shot) and model.editor_scenes.size() == 1,"末尾の－で前の面に復帰")
		await _click(panel,54,0)
		_check(board.undo_edit() and model.editor_scenes.size() == 2,"削除を取り消す")
		var menu := PopupMenu.new()
		preload("res://scripts/strategy/cutscene_scene_heading.gd").fill(menu,board,{},true,false)
		_check(not menu.is_item_disabled(0) and menu.is_item_disabled(1), "Rootのメニューは作成のみ有効、削除不可")
		menu.id_pressed.emit(0)
		menu.free()
		await _settle()
		dialog = root.find_child("StorySceneCreate",true,false)
		_check(dialog != null and dialog.visible,"時間軸メニューから作成")
		if dialog:
			dialog.close_requested.emit()
			await _settle()
		board._panel_layout._detach("scenes")
		await _settle()
		await _click(panel,panel.size.x-58,-1)
		dialog = panel.get_window().find_child("StorySceneCreate",true,false)
		_check(dialog != null and dialog.visible and dialog.get_parent() != root,"別窓の＋")
		if dialog:
			dialog.close_requested.emit()
			await _settle()
		_check(model.editor_scenes.size() == 2,"閉じたら増えない")
		board._panel_layout._integrate("scenes")
		await _settle()
		board.free()
	print("シーン作成 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
