extends "res://tests/editor_issue_1638_explorer_player.gd"


func _click(panel: Control, button: Button) -> void:
	var win := panel.get_window()
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	win.push_input(motion,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		win.push_input(click,true)
	await _settle()


# ホバー文だけを照合し、ボタンの読み上げ名と移動先の表示は維持する。
func _check_navigation_hints(panel: Control, phase: String) -> void:
	var buttons: Array[Button] = [panel.back,panel.forward,panel.up,panel.back.get_parent().get_child(4) as Button]
	var names: Array[String] = ["戻る","進む","上へ","ブックマーク"]
	var hints: Array[String] = ["前に戻る","次に移動","親のフォルダに移動","ブックマークを表示"]
	for index in buttons.size():
		var button := buttons[index]
		_check(button != null and button.tooltip_text == hints[index] and button.get_tooltip(Vector2.ONE) == hints[index], "%s %sのツールチップ" % [phase,names[index]])
		_check(button != null and button.accessibility_name == names[index], "%s %sの読み上げ名" % [phase,names[index]])
	_check(panel.path.tooltip_text == panel.history[panel.cursor] and panel.path.get_tooltip(Vector2.ONE) == panel.history[panel.cursor], phase + " パス欄は表示先のまま")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var base := ProjectSettings.globalize_path("user://素材-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	var folder := base.path_join("一覧")
	for sub in ["Feedback","Lenovo","カメラ ロール","スクリーンショット"]:
		DirAccess.make_dir_recursive_absolute(folder.path_join(sub))
	var picture := Image.create(60,40,false,Image.FORMAT_RGBA8)
	picture.fill(Color.CORAL)
	_check(picture.save_png(folder.path_join("夕暮れ.png"))==OK,"素材")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
		var layout := board._panel_layout
		for i in 4:
			var id := "media%d" % (i+1)
			layout._set_open(id,true)
			var panel: Control = layout._panels[id]
			panel.navigate(folder)
			await _settle()
			if i==0:
				var split := layout.find_child("StoryColumnSplit",true,false) as SplitContainer
				split.split_offset += 179-int(panel.size.x)
				await _settle()
				print(panel.size,panel.back.size,panel.path.size,panel.files.position,panel.files.get_item_rect(0),panel.files.get_item_rect(1))
				var path := OS.get_environment("VAHREN_BAND_CAPTURE")
				if extent.x==1920 and not path.is_empty():
					root.get_texture().get_image().get_region(Rect2i(panel.global_position,Vector2(179,295))).save_png(path)
			_check(panel.back.size==Vector2(28,28) and panel.path.position.x==84,"操作列")
			_check(panel.forward.disabled,"最新位置では進めない")
			_check_navigation_hints(panel,id + " 進むが無効")
			_check(panel.files.get_item_text(0)=="Feedback" and panel.files.get_item_text(4)=="夕暮れ.png","表示名")
			_check(panel.files.get_item_icon(0)!=panel.files.get_item_icon(4),"フォルダと画像")
			var pitch: float = panel.files.get_item_rect(1).position.y-panel.files.get_item_rect(0).position.y
			_check(pitch==43,"行の間隔 "+str(pitch))
			panel.files.grab_focus()
			var key := InputEventKey.new()
			key.keycode = KEY_L
			key.unicode = 108
			key.pressed = true
			root.push_input(key,true)
			key = key.duplicate()
			key.pressed = false
			root.push_input(key,true)
			await _settle()
			_check(panel.files.is_selected(1),"先頭文字でLenovoを選択")
			panel.navigate("Feedback")
			await _settle()
			await _click(panel,panel.back)
			_check(panel.files.item_count==5,"戻る")
			_check(not panel.forward.disabled,"履歴移動後は進める")
			_check_navigation_hints(panel,id + " 進むが有効")
			await _click(panel,panel.forward)
			_check(panel.files.item_count==0,"進む")
			await _click(panel,panel.up)
			_check(panel.files.item_count==5,"上へ")
			var subfolder := str(i+1)
			var own := base.path_join("取込").path_join(subfolder)
			DirAccess.make_dir_recursive_absolute(own)
			picture.save_png(own.path_join("素材"+subfolder+".png"))
			panel.navigate(own)
			await _settle()
			var start: Vector2 = panel.files.global_position + Vector2(50,24)
			var end: Vector2 = board._timeline.global_position + Vector2(277,61)
			await _drag(start,end)
			_check(board.shot.tracks.size()==i+1,"枠%dからPNGを配置" % (i+1))
			await _click(panel,panel.back)
			if i==3:
				layout._detach(id)
				await _settle()
				await _click(panel,panel.back)
				_check(panel.get_window()!=root and panel.files.item_count==0,"分離した枠で戻る")
				layout._integrate(id)
				await _settle()
			_check(layout._panels.media1.files.item_count==5,"履歴は枠別")
		board.free()
	print("素材参照 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
