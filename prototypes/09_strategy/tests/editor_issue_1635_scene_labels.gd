# シーンリストの見出し、絞り込みと行操作を一緒に検査する。
# 隠れたシーンの順序は実機の保存結果に合わせる。
extends "res://tests/editor_issue_1635_scene_order.gd"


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
		await _settle()
		var split := board.find_child("StoryColumnSplit",true,false) as SplitContainer
		if split:
			split.split_offset += 320 - int(panel.size.x)
		await _settle()
		var labels := ["Town","Town\\Gate","Town\\Gate\\Day","Town",""]
		var entries := []
		for i in labels.size():
			entries.append({"id":"s%d"%(i+1),"shot":{"scene_name":"Scene%d"%(i+1),"duration":8.0,
				"scene_settings":{"label":labels[i]},"tracks":[]}})
		model.editor_scenes = entries
		board._changed("準備",board._edit_view())
		await _settle()
		var before := model.duplicate(true)
		var menu := await _labels_menu(panel)
		if not menu:
			board.free()
			continue
		menu.position = Vector2i(115,150)
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().get_region(Rect2i(menu.position,menu.size)).save_png(path.replace(".png","-menu-%d.png"%extent.y))
		_check(menu.item_count == 5 and menu.is_item_checked(0) and menu.get_item_text(2) == "ラベルなし","全て表示・ラベルなし・重複除外")
		var branch := menu.get_node(menu.get_item_submenu(4)) as PopupMenu
		var sub := branch.get_node(branch.get_item_submenu(1)) as PopupMenu
		_check(sub.get_item_text(0) == "Day","3階層")
		_choose(sub,0,menu)
		await _settle()
		_check(panel.rows.size() == 1 and panel._labels.caption() == "シーンリスト [Town>Gate>Day]","階層名の表示")
		_check(model == before and board.time == 1.5,"絞り込みは非編集")
		await _capture(panel,"-day",extent.y)
		menu = await _labels_menu(panel)
		_check(menu.is_item_checked(4),"選択中の親")
		_choose(menu,3,menu)
		await _settle()
		_check(panel._scene_indices == [0,3] and panel.rows.size() == 2,"階層を含めず完全一致")
		await _capture(panel,"-town",extent.y)
		await _drag(panel,37,28)
		_check(model.editor_scenes.map(func(e):return e.id) == ["s4","s2","s3","s1","s5"],"非表示の位置を維持")
		_check(board.undo_edit() and model == before,"並べ替えだけ戻る")
		await _click(panel,43,0)
		_check(board._scene_title() == "Scene1" and panel.rows.find(-1)==0,"先頭が独立シーン")
		await _click(panel,43,1)
		_check(board._scene_title() == "Scene4","Root非表示の切替")
		menu = await _labels_menu(panel)
		_choose(menu,2,menu)
		await _settle()
		_check(panel.rows.size() == 2 and panel._labels.caption() == "シーンリスト [ラベルなし]","ラベルなし")
		await _click(panel,panel.size.x-36,-1)
		_check(board._scene_title() == "Scene4" and model.editor_scenes.size() == 5,"非表示のシーンを削除しない")
		await _click(panel,43,0)
		_check(is_same(board.shot,model),"親へ戻る")
		board._panel_layout._detach("scenes")
		await _settle()
		var window := panel.get_window()
		var origin := window.position
		await _drag(panel,12,15)
		await create_timer(0.45).timeout
		_check(window.position != origin and not window.find_child("StorySceneLabels",true,false),"見出しドラッグで移動のみ")
		menu = await _labels_menu(panel)
		if menu:
			_choose(menu,0,menu)
			await _settle()
			_check(panel.rows.size() == 6 and panel._labels.caption() == "シーンリスト","別窓から全て表示")
		board._panel_layout._integrate("scenes")
		await _settle()
		panel._choose_label("Town\\Gate")
		model.editor_scenes[1].shot.scene_settings.label = "Port"
		panel.sync_rows()
		_check(panel.rows.size() == 6,"対象がなくなれば全件")
		board.free()
	print("シーンラベル 成功 %d 失敗 %d"%[passed,failed])
	quit(int(failed > 0))


func _labels_menu(panel: Control) -> PopupMenu:
	await _click(panel,48,-1)
	if panel.get_window() != root:
		await create_timer(0.45).timeout
		await _settle()
	var menu := panel.get_window().find_child("StorySceneLabels",true,false) as PopupMenu
	_check(menu != null and menu.visible,"タイトルクリック")
	return menu


func _choose(menu: PopupMenu, index: int, top: PopupMenu) -> void:
	menu.index_pressed.emit(index)
	top.hide()


func _capture(panel: Control, tag: String, height: int) -> void:
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		root.get_texture().get_image().get_region(Rect2i(panel.get_global_rect())).save_png(path.replace(".png","%s-%d.png"%[tag,height]))
