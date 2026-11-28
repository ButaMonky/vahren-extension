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

func find_button(node:Node,title:String) -> Button:
	for b:Button in node.find_children("*","Button",true,false):
		if b.text==title:return b
	return null

# 空の地図から実際に曲線を引き、同じアイコンで既存の縦断曲線も開く。
func test_height_icon() -> void:
	var icon := ed._height_ui.grid.get_node_or_null("Group_path_height") as Button
	check("道具箱に専用のベジェ高さアイコンがある", icon != null and icon.icon != null and icon.is_visible_in_tree())
	if not icon: return
	await accessible(icon)
	await tap(icon.get_global_rect().get_center())
	check("空の地図でパスの作図を開始", ed._height_ui.selected_id == "path_height" and ed.path_tool.paths().is_empty())
	var start := pos_at(Vector2i(9, 10))
	var handle := pos_at(Vector2i(12, 8))
	await motion(start, root.get_mouse_position())
	mouse(start, true)
	drag_event(start, handle)
	mouse(handle, false)
	await tap(pos_at(Vector2i(23, 14)))
	var nodes: Array = ed.path_tool.current_line().get("nodes", [])
	check("ドラッグでベジェの取っ手を作れる", nodes.size() == 2 and Vector2(nodes[0][4], nodes[0][5]).length() > 1)
	await key(KEY_ENTER)
	await settle()
	var dialog = ed.path_tool.profile_window
	check("Enterで新規パスの縦断曲線を開く", is_instance_valid(dialog) and dialog.visible)
	if not is_instance_valid(dialog): return
	dialog.longitudinal.curve.configure(PackedVector2Array([Vector2(0,.2),Vector2(1,.8)]),PackedByteArray([0,0]))
	dialog.longitudinal.update_curve()
	dialog.confirmed.emit()
	await settle()
	check("新しいパスに高さ曲線を記録する", ed.path_tool.current_line().has("absolute_height"))
	ed._height_ui.select_tool("brush")
	await accessible(icon)
	await tap(icon.get_global_rect().get_center())
	dialog = ed.path_tool.profile_window
	check("既存パスはアイコンから保存した高さ曲線を直接開く", is_instance_valid(dialog) and dialog.visible and is_equal_approx(dialog.longitudinal.curve.sample(1.0), .8))
	if is_instance_valid(dialog): dialog.canceled.emit()
	await settle()
	ed._height_ui.select_tool("brush")
	await choose("ツール", "ベジェパスで高さを決める")
	dialog = ed.path_tool.profile_window
	check("ツールメニューからも専用道具を選べる", ed._height_ui.selected_id == "path_height" and is_instance_valid(dialog) and dialog.visible)
	if is_instance_valid(dialog): dialog.canceled.emit()
	await settle()

func _initialize() -> void:
	await launch()
	ed.set_mode("height")
	await test_height_icon()
	ed._height_ui.select_tool("path")
	ed.path_tool.command("新規")
	var m=ed.path_tool.Model
	ed.path_tool.active().lines=[{"nodes":[m.node(Vector2(8.5,12.5)),m.node(Vector2(24.5,12.5))],"closed":false}]
	ed.path_tool.line_index=0
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single":ed.split_view.activate_kind(kind)
		await settle()
		if kind=="single":
			var b:=find_button(ed._height_ui._preview,"高さを決める");await accessible(b);await tap(b.get_global_rect().get_center())
		elif kind=="top":await press_item(submenu("フィルター","パス"),0)
		else:
			ed.set_bottom_panel(ed._section)
			await settle();await tap(ed._section._mode_buttons.path.get_global_rect().get_center());await settle()
			await tap(ed._section.path_height_button.get_global_rect().get_center())
		await settle()
		var d=ed.path_tool.profile_window
		check(kind+" 同じ縦断の窓",is_instance_valid(d) and d.visible and d.height_controls.is_visible_in_tree())
		if not is_instance_valid(d):continue
		var headings:Array=[]
		for label in d.panel.get_children():
			if label is Label:headings.append(label.text)
		check(kind+" 4つの欄",headings==["中心の高さ（縦断）","断面の形","幅とぼかし","地形も塗る"])
		d.longitudinal.curve.configure(PackedVector2Array([Vector2(0,.2),Vector2(1,.8)]),PackedByteArray([0,0]))
		d.longitudinal.update_curve();await settle();d.get_ok_button().pressed.emit();if d.active:d.confirmed.emit()
		await settle()
		check(kind+" 曲線の高さ",abs(ed.map.h_at(Vector2i(8,12))-51)<=1 and abs(ed.map.h_at(Vector2i(16,12))-128)<=1 and abs(ed.map.h_at(Vector2i(24,12))-204)<=1)
	await finish("パスで高さを決める")
