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
const Model:=preload("res://scripts/editor/path_model.gd")
func key_mod(code:Key,down:bool,ctrl:bool,shift:bool) -> void:
	var e:=InputEventKey.new();e.keycode=code;e.pressed=down;e.ctrl_pressed=ctrl;e.shift_pressed=shift;root.push_input(e,true)

func _initialize() -> void:
	await launch()
	ed.set_mode("height");ed.set_view_mode("top")
	var path=ed.path_tool
	path.command("新規")
	path.active().lines=[{"closed":false,"nodes":[Model.node(Vector2(12.5,10.5)),Model.node(Vector2(18.5,10.5)),Model.node(Vector2(18.5,14.5))]}]
	path.line_index=0;path.tool_mode=0
	var l:Dictionary=ed.layer_stack.sheet("移動できる部分",Vector2i(2,2))
	l.offset=Vector2i(14,12);l.influence.fill(1.);ed.layer_stack.layers.append(l)
	for pane:String in ["single","top","iso"]:
		if pane!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(pane)
		ed.look_at_cell(Vector2(15,12));ed._height_ui.select_tool("path")
		await settle()
		for pair in [[Vector2i(12,15),"path-add"],[Vector2i(18,10),"path-node"],[Vector2i(15,10),"path-insert"]]:
			await motion(pixel(pair[0],pane),root.get_mouse_position())
			check(pane+" "+pair[1],ed.tool_cursor.current==pair[1])
		await motion(pixel(Vector2i(12,10),pane),root.get_mouse_position())
		key_mod(KEY_CTRL,true,true,false);check(pane+" 最初の点を閉じる",ed.tool_cursor.current=="path-close")
		key_mod(KEY_SHIFT,true,true,true);check(pane+" 点を消す",ed.tool_cursor.current=="path-delete")
		key_mod(KEY_SHIFT,false,true,false);key_mod(KEY_CTRL,false,false,false)
		var second:={"closed":false,"nodes":[Model.node(Vector2(13.5,13.5)),Model.node(Vector2(17.5,13.5))]}
		second.nodes[0][5]=-2.0
		path.active().lines.append(second)
		path.line_index=-1
		var grip:=pixel(Vector2i(13,11),pane)
		var anchor:=pixel(Vector2i(13,13),pane)
		await motion(grip,root.get_mouse_position())
		check(pane+" 終了した線の取っ手に四方向矢印",ed.tool_cursor.current=="path-handle")
		mouse(grip,true)
		check(pane+" 修飾キーなしで取っ手をつかむ",path.drag=="handle" and path.line_index==1)
		var target:=pixel(Vector2i(14,11),pane)
		await motion(target,grip,true)
		mouse(target,false)
		check(pane+" 取っ手だけ動く",absf(second.nodes[0][4])>0.4 and Model.point(second.nodes[0])==Vector2(13.5,13.5))
		path.line_index=0
		await motion(anchor,root.get_mouse_position())
		check(pane+" 別の線の点に手のひら",ed.tool_cursor.current=="path-node")
		mouse(anchor,true)
		target=pixel(Vector2i(14,13),pane)
		await motion(target,anchor,true)
		mouse(target,false)
		check(pane+" 点を増やさず移動",second.nodes.size()==2 and Model.point(second.nodes[0]).x>14.0 and path.active().lines.size()==2)
		path.active().lines.pop_back();path.line_index=0
		ed._height_ui.select_tool("rect");await settle()
		await motion(pixel(Vector2i(14,12),pane),root.get_mouse_position())
		check(pane+" 選択置き換え",ed.tool_cursor.current=="select-replace")
		key_mod(KEY_SHIFT,true,false,true);check(pane+" 加算",ed.tool_cursor.current=="select-add")
		key_mod(KEY_CTRL,true,true,true);check(pane+" 交差",ed.tool_cursor.current=="select-intersect")
		key_mod(KEY_SHIFT,false,true,false);check(pane+" 減算",ed.tool_cursor.current=="select-subtract")
		key_mod(KEY_CTRL,false,false,false)
		ed._height_ui.select_tool("move");await settle()
		await motion(pixel(Vector2i(14,12),pane),root.get_mouse_position())
		check(pane+" つかめる",ed.tool_cursor.current=="move-hand")
		await motion(pixel(Vector2i(12,15),pane),root.get_mouse_position())
		check(pane+" 禁止",ed.tool_cursor.current=="move-forbid")
		ed._height_ui.settings.tool_cursors=false;await process_frame;await process_frame
		check(pane+" オフは矢印",ed.tool_cursor.current=="arrow")
		ed._height_ui.settings.tool_cursors=true
		ed.split_view.set_enabled(false)
	await finish("状態で変わるマウスの形")
