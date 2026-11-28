extends "res://tests/editor_paint_engine.gd"

func launch() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("batch-ui-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()

func pixel(c:Vector2i,kind:String) -> Vector2:
	if kind=="single":return pos_at(c)
	var pane=ed.split_view.pane(kind)
	return pane.global_position+pane.project_ground(Vector2(c)+Vector2.ONE*0.5)

func finish(title:String) -> void:
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("%s：成功 %d、失敗 %d"%[title,ok,ng])
	quit(int(ng!=0))
func _initialize() -> void:
	await launch()
	var ui=ed._height_ui
	var panels=ui.panels
	check("右は初回ふつう",panels.state("right")=="normal")
	for kind in ["single","top","iso"]:
		await fresh_map()
		if kind!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(kind)
		panels.set_state("right","slim")
		panels.open_popup("right",0)
		await settle()
		var panel=ui.layer_panel
		await tap(panel.contents.get_global_rect().get_center())
		check(kind+"・窓内の操作で閉じない",panels.popup_side=="right")
		await tap(panels._popup.find_child("PinPanel",true,false).get_global_rect().get_center())
		await settle()
		var new_button:Button=panel.find_child("LayerNew",true,false)
		for width in [240,400]:
			panel.custom_minimum_size.x=width
			await settle()
			var fits:=true
			for button in new_button.get_parent().get_children():
				fits=fits and panel.get_global_rect().grow(1).encloses(button.get_global_rect())
			check(kind+"・幅%dに操作が収まる"%width,fits)
		panel.custom_minimum_size.x=0
		await settle()
		await accessible(new_button)
		await tap(new_button.get_global_rect().get_center())
		if not new_button.is_visible_in_tree():print("新規ボタンの表示 ",panels.state("right")," ",panels.popup_side)
		var dialog
		for child in ed.get_children():
			if child is ConfirmationDialog and child.title=="新しいレイヤーの追加":dialog=child
		if not dialog:
			check("作成窓が開く",false);break
		dialog.content.select(4)
		dialog.content.item_selected.emit(4)
		await settle()
		check("ノイズの下見",dialog.noise_scroll.visible and ed.layer_stack.layers.size()==2)
		dialog.confirmed.emit()
		await settle()
		var h:PackedFloat32Array=ed.layer_stack.layers[1].heights
		ed.undo()
		preload("res://scripts/editor/height_noise.gd").show_noise(ed,{},true)
		check(kind+"・フィルターの全マスと一致",h==ed.layer_stack.layers[1].heights)
		ed.split_view.set_enabled(false)
	await finish("レイヤーの窓")
