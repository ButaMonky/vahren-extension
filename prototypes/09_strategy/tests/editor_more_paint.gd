extends "res://tests/editor_paint_engine.gd"

func tap_brush(tool,id: String,c: Vector2i,ctrl:=false) -> void:
	ed._height_ui.select_tool(id)
	tool.start(ed,c,id,ctrl)
	if tool.dragging:tool.finish(ed,id)

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-more-paint-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var t=ed.more_paint
	ed.set_brush_diameter(1)
	var a:=Vector2i(4,4)
	var b:=Vector2i(12,4)
	ed.map.heights[ed.map.idx(a)]=80
	ed.map.heights[ed.map.idx(a+Vector2i.RIGHT)]=90
	ed.map.terrain[ed.map.idx(a)]="water"
	var terrain_before:Array=ed.map.terrain.duplicate()
	for mode in 3:
		t.align=mode
		tap_brush(t,"stamp",a,true)
		tap_brush(t,"stamp",b)
		tap_brush(t,"stamp",b+Vector2i.RIGHT)
		check("位置合わせ %d で高さだけを転写"%mode,ed.map.h_at(b)==80 and ed.map.h_at(b+Vector2i.RIGHT)==(90 if mode==1 else 80) and ed.map.terrain==terrain_before)
	ed.layer_stack.add(ed)
	t.merged=true
	tap_brush(t,"stamp",a,true)
	tap_brush(t,"stamp",b)
	check("見えている結果から影響度も転写",ed.layer_stack.layers[1].heights[ed.map.idx(b)]==80 and ed.layer_stack.layers[1].influence[ed.map.idx(b)]==1)
	ed.layer_stack.remove(ed,1)
	ed.set_brush_diameter(3)
	tap_brush(t,"heal",a,true)
	tap_brush(t,"heal",Vector2i(16,8))
	check("修復の中心は元の凸形を残す",ed.map.h_at(Vector2i(16,8))>ed.map.h_at(Vector2i(16,9)) and ed.map.h_at(Vector2i(16,8))<80)
	ed.set_brush_diameter(1)
	ed._height_ui.select_tool("smudge")
	t.start(ed,a,"smudge",false)
	t.motion(ed,Vector2(a+Vector2i.DOWN),"smudge",false)
	t.finish(ed,"smudge")
	check("にじみが進行方向へ伸びる",ed.map.h_at(a+Vector2i.DOWN)>4)
	for band in 3:
		ed.map.heights.fill(10)
		ed.map.heights[1]=100
		ed.map.heights[2]=200
		t.band=band
		for x in 3: tap_brush(t,"dodge",Vector2i(x,0))
		for x in 3: check("対象 %d マス %d"%[band,x],(ed.map.h_at(Vector2i(x,0))>[10,100,200][x])==(x==band))
		tap_brush(t,"dodge",Vector2i(band,0),true)
		check("Ctrlで下げる",ed.map.h_at(Vector2i(band,0))<=[10,100,200][band]+1)
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(temp_dir)
	print("追加の描画道具の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
