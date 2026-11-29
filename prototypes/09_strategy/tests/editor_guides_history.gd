extends "res://tests/editor_paint_engine.gd"

func gesture(g,from: Vector2,to: Vector2) -> void:
	var event:=InputEventMouseButton.new()
	event.position=from
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	g.input(event)
	var motion_event:=InputEventMouseMotion.new()
	motion_event.position=to
	g.input(motion_event)
	event.position=to
	event.pressed=false
	g.input(event)

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-guides-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var g=ed.guides
	var p:Vector2=g.screen(Vector2(12,10))
	var left:=Vector2(g.bounds().position.x+4,p.y)
	ed.get_viewport().warp_mouse(p)
	await settle()
	gesture(g,left,p)
	check("左の定規から縦ガイド",g.items()==[[0,12]])
	ed._height_ui.select_tool("move")
	var end:Vector2=g.screen(Vector2(15,10))
	gesture(g,p,end)
	check("移動ツールでガイドを動かす",g.items()==[[0,15]])
	gesture(g,end,left)
	check("定規に戻すと消える",g.items().is_empty())
	g.edit([[0,12]])
	var work: String = ed.files.work_text()
	var raw: Dictionary = JSON.parse_string(work)
	# JSONの数値はGodotで小数として読み込まれる。軸と位置をその型で照合する。
	check("数字の位置を作業ファイルに保存",raw.editor_guides==[[0.0,12.0]] and not ed.map_for_save().has("editor_guides"))
	for id in ["rect","brush"]:
		ed._height_ui.select_tool(id)
		check("角と直線の端が8px以内で吸着 "+id,g.needs_snap(id=="brush") and is_equal_approx(g.snap(p+Vector2(7,0)).x,p.x))
	g.snap_enabled=false
	check("吸着をオフにできる",g.snap(p+Vector2(7,0))==p+Vector2(7,0))
	ed.history.clear()
	g.edit([[1,3]])
	g.edit([[1,5]])
	var panel=ed._height_ui.history_panel
	ed._inspector.show()
	ed._height_ui.dock_tabs.current_tab=3
	panel.refresh()
	check("履歴の操作名と件数",panel.list.item_count==3 and panel.list.get_item_text(1).contains("ガイド"))
	panel.jump(1)
	check("履歴へ戻る",g.items()==[[1,3]])
	panel.jump(2)
	check("履歴を進む",g.items()==[[1,5]])
	var path := temp_dir.path_join("guides.work.json")
	check("作業ファイルを開き直すと元のガイドを復元",ed.files.write_text(path,work) and ed.open_tab(path)>=0 and g.items()==[[0,12]])
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("ガイドと履歴の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
