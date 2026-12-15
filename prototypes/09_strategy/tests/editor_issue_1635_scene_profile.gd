extends "res://tests/editor_issue_1635_scene_settings.gd"

const Dialog := preload("res://scripts/strategy/cutscene_scene_dialog.gd")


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

		var dialog := await _settings(board,false)
		var name_field: LineEdit = dialog._profile_name
		var save: Button = dialog.get_node("SaveProfile")
		_check(name_field.position==Vector2(12,332) and save.get_global_rect()==Rect2(227,332,25,25),"位置と寸法")
		await _press(save)
		_check(dialog._notice.visible and dialog._notice.text=="保存するプリセット名を設定してください","名前の指定")
		var caption := "Codex268Preview"
		if dialog._profiles.has(caption):
			caption += str(Time.get_ticks_usec())
		name_field.text = " "+caption+" "
		dialog.fields.width.text = "1280"
		dialog.fields.height.text = "720"
		dialog.fields.rate.text = "24"
		dialog.fields.audio.text = "48000"
		dialog.fields.background.text = "aa3344"
		dialog.fields.label.text = "別ラベル"
		await _press(save)
		_check(dialog._notice.text=="設定のプリセットを保存しました" and model==before,"作品は変更しない")
		_check(name_field.text==caption,"登録後の名前")
		dialog.fields.rate.text = "60"
		name_field.text = " "+caption+" "
		name_field.text_submitted.emit(name_field.text)
		_check(name_field.text==caption and dialog.fields.rate.text=="24","Enterで再読込")
		dialog.fields.rate.text = "23.976"
		await _press(save)
		_check(dialog._notice.text=="設定のプリセットを保存しました","同名更新")
		dialog.close_requested.emit()
		await _settle()
		Dialog.open(board,root)
		await _settle()
		dialog = root.find_child("StorySceneCreate",true,false)
		var menu: PopupMenu = dialog.get_node("Choices_profile").get_popup()
		var found := -1
		for i in menu.item_count:
			if menu.get_item_text(i)==caption:
				_check(found<0,"同名は一つ")
				found = i
		_check(found>=0,"新規作成でも候補に残る")
		if found<0:
			board.free()
			continue
		dialog.fields.title.text = "村"
		dialog.fields.label.text = "朝"
		menu.index_pressed.emit(found)
		await _settle()
		_check(dialog.fields.title.text=="村" and dialog.fields.label.text=="朝","固有の名前とラベル")
		_check(dialog.fields.width.text=="1280" and dialog.fields.height.text=="720" and dialog.fields.rate.text=="23.976" and dialog.fields.audio.text=="48000","映像と音声")
		_check(dialog.fields.background.text=="aa3344" and dialog._profile_name.has_focus(),"背景と選択")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			dialog.get_texture().get_image().save_png(path.replace(".png","-%d.png"%extent.y))
		await _press(dialog._ok)
		_check(board._scene_title()=="村" and board.shot.scene_settings.label=="朝" and board.shot.scene_settings.rate=="23.976","OKで作成")
		_check(not board.shot.scene_settings.has("profile"),"作品にプリセット名を入れない")
		var file := Dialog.Profile.DIRECTORY.path_join(caption.sha256_text()+".json")
		DirAccess.remove_absolute(file)
		board.free()
	print("シーン設定プリセット 成功 %d 失敗 %d"%[passed,failed])
	quit(int(failed>0))
