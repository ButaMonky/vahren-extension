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
func line(points:Array) -> Dictionary:
	var nodes:=[]
	for p in points:nodes.append(Model.node(p))
	return {"nodes":nodes,"closed":false}

func _initialize() -> void:
	await launch();ed.set_mode("height");ed._height_ui.select_tool("path")
	var t=ed.path_tool
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single":ed.split_view.activate_kind(kind)
		ed.look_at_cell(Vector2(15,12));await settle()
		t.command("新規");var l:=line([Vector2(12.5,10.5),Vector2(16.5,10.5),Vector2(20.5,10.5)])
		t.active().lines=[l];t.line_index=0;t.tool_mode=1;t.held=0
		var pane=ed.split_view.pane(kind) if kind!="single" else null
		var start:Vector2=ed.screen_at_ground(Model.grip(l,0,4)) if not pane else pane.global_position+pane.project_ground(Model.grip(l,0,4))
		await motion(start,root.get_mouse_position());mouse(start,true);drag_event(start,start+Vector2(12,16));mouse(start+Vector2(12,16),false)
		check(kind+" 端の取っ手",Vector2(l.nodes[0][4],l.nodes[0][5]).length()>0)
		t.held=1;t.edit_action("点で分ける");check(kind+" 分ける",t.active().lines.size()==2)
		t.edit_action("つなぐ");check(kind+" 端をつなぐ",t.active().lines.size()==1 and l.nodes.size()==3)
		t.edit_action("閉じる・開く");check(kind+" 閉じる",l.closed);t.edit_action("閉じる・開く")
		var first:=Model.point(l.nodes[0]);t.edit_action("向きを逆に");check(kind+" 開く・逆順",not l.closed and Model.point(l.nodes[-1])==first)
		t.held=1;await key(KEY_DELETE);check(kind+" Delete",l.nodes.size()==2)
		t.segment_index=0;t.edit_action("線を消す");check(kind+" 線の削除",t.active().lines.size()==2)
	ed.split_view.set_enabled(false);ed.look_at_cell(Vector2(15,12));await settle()
	t.command("新規");var first_path:int=t.selected
	t.active().lines=[line([Vector2(12.5,10.5),Vector2(14.5,10.5)])];t.line_index=0
	t.command("新規");t.active().lines=[line([Vector2(17.5,10.5),Vector2(19.5,10.5)])]
	t.selected=first_path;t.held=1;t.line_index=0;t.refresh()
	var n_paths:int=t.paths().size();await tap(ed.screen_at_ground(Vector2(17.5,10.5)),true)
	check("端をCtrlクリックして結合",t.paths().size()==n_paths-1 and t.current_line().nodes.size()==4)
	await tap(ed.screen_at_ground(Vector2(16,10.5)),true,true)
	check("線をCtrl+Shiftクリックで切る",t.active().lines.size()==2)
	var ai:int=t.selected;t.command("新規");t.active().lines=[line([Vector2(25,10),Vector2(26,10)])];t.refresh()
	t.rows.select(ai,false);t.rows.select(t.selected,false);var total:int=t.paths().size();t.edit_action("つなぐ");check("一覧の2本をつなぐ",t.paths().size()==total-1)
	for title in t.Edit.USES:
		t.use_path(title);await settle()
		var dialog=ed.get_child(-1)
		check(title+"の窓",dialog is ConfirmationDialog and dialog.visible)
		if dialog is ConfirmationDialog:dialog.canceled.emit();await settle()
	ed.set_bottom_panel(ed._section);ed._section._choose_mode("row");ed._section.open_profile();await settle()
	var window=ed._section.get_child(-1);var chart=window.find_child("SectionBezier",true,false)
	for i in [0,chart.curve.nodes.size()-1]:
		var side:int=1 if i==0 else -1;var before:Vector2=chart.curve.control(i,side)
		var pos:Vector2=chart._pos(before);var event:=InputEventMouseButton.new();event.position=pos;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=true;chart._input_chart(event)
		var move:=InputEventMouseMotion.new();move.position=pos+Vector2(3,-9 if before.y<.9 else 9);chart._input_chart(move);event.pressed=false;chart._input_chart(event)
		check("曲線の端 "+str(i),before!=chart.curve.control(i,side))
	window.queue_free();await finish("パス編集")
