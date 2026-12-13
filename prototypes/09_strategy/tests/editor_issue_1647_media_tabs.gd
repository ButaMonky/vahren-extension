extends "res://tests/editor_issue_1642_preview_zoom.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var base := ProjectSettings.globalize_path("user://素材")
	for part in ["背景/夜", "人物/夜", "音声", "字幕"]:
		DirAccess.make_dir_recursive_absolute(base.path_join(part))
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"tracks":[]})
		await _settle()
		var layout := board._panel_layout
		var menu := board.find_child("StoryMediaViews",true,false) as PopupMenu
		var first: Control = layout._panels.media1
		var second: Control = layout._panels.media2
		menu.about_to_popup.emit()
		_check(first.cursor == -1 and not menu.is_item_checked(0),"表示メニューだけでフォルダーを読まない")
		var names := ["背景","人物","音声","字幕"]
		for i in 4:
			menu.id_pressed.emit(menu.get_item_id(i))
			var panel: Control = layout._panels["media%d"%(i+1)]
			panel.navigate(base.path_join(names[i]))
		await _settle()
		menu.about_to_popup.emit()
		for i in 4:
			_check(menu.is_item_checked(i) and menu.get_item_text(i)=="user://素材/"+names[i],"表示メニューのパス%d"%i)
		layout._join("media1",{})
		for id in ["media2","media3","media4"]:
			layout._join(id,layout._group_of("media1"))
		await _settle()
		var a := board.find_child("StoryTab_media1",true,false) as Button
		var b := board.find_child("StoryTab_media2",true,false) as Button
		_check(a.text=="背景" and b.text=="人物","初期タブ")
		a.pressed.emit()
		first.navigate("夜")
		second.navigate("夜")
		await _settle()
		_check(a.text=="夜" and b.text=="夜" and a.tooltip_text=="user://素材/背景/夜" and b.tooltip_text=="user://素材/人物/夜","同名の別フォルダー")
		_check(first.visible and not second.visible and a.button_pressed,"非選択タブの移動で表示を奪わない")
		first._step(-1)
		_check(a.text=="背景" and b.text=="夜","履歴を戻る")
		first._step(1)
		_check(a.text=="夜","履歴を進む")
		first._parent_folder()
		second._parent_folder()
		_check(a.text=="背景" and b.text=="人物","上へ移動")
		first.navigate("未作成")
		_check(first.path.text==a.tooltip_text and a.text=="背景","移動失敗時の表示維持")
		first.path.text = "入力途中"
		menu.about_to_popup.emit()
		_check(menu.get_item_text(0)=="user://素材/背景","入力途中の内容を反映しない")
		first.navigate(base.path_join("背景"))
		await _settle()
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if capture and extent.x == 1920:
			root.get_texture().get_image().save_png(capture)
		layout._detach("media2")
		await _settle()
		_check(second.get_window()!=root and second.get_window().title=="メディアエクスプローラー:2","分離した窓の見出し")
		second.navigate(base.path_join("背景"))
		menu.about_to_popup.emit()
		_check(menu.get_item_text(0)==menu.get_item_text(1) and menu.get_item_id(0)!=menu.get_item_id(1),"同じパスでも独立")
		menu.id_pressed.emit(menu.get_item_id(1))
		await _settle()
		menu.about_to_popup.emit()
		_check(menu.is_item_checked(0) and not menu.is_item_checked(1),"分離した2番だけ閉じる")
		menu.id_pressed.emit(menu.get_item_id(1))
		await _settle()
		_check(second.get_window().visible and second.get_window()!=root,"再表示後も別窓")
		layout._integrate("media2")
		await _settle()
		layout._join("media2",layout._group_of("media1"))
		await _settle()
		second.navigate("夜")
		var tab := board.find_child("StoryTab_media2",true,false) as Button
		_check(second.is_visible_in_tree() and tab.text=="夜" and second.folder_changed.get_connections().size()==1,"再統合したタブだけを更新")
		board.free()
	print("素材タブ 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
