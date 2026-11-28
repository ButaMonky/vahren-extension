extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-footprint-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	ed._height_ui.select_tool("footprint")
	await settle()
	var c:=Vector2i(16,12)
	for remove:bool in [true,false]:
		var button:=panel_control("EraseGround" if remove else "RestoreGround") as Button
		await accessible(button)
		await tap(button.get_global_rect().get_center())
		await tap(pos_at(c))
		check(button.text+" を選んで通常クリック",button.button_pressed and ed.map.is_void(c)==remove)
	await tap(pos_at(c),true)
	check("戻すを選んでいる間もCtrlで消せる",ed.map.is_void(c))
	ed.undo()
	check("足場を一筆ずつ元に戻す",not ed.map.is_void(c))
	var m: Dictionary=ed.BattleMap.blank_dict(5,3)
	m.points={"旗":[1,1]}
	m.deploy=[{"name":"入口","role":"attack","rect":[[1,0],[2,0]]}]
	ed.replace_map(m,false)
	ed._height_ui.select_tool("footprint")
	for y in 3: ed.selection_mask.set_value(Vector2i(2,y),1)
	ed.height_command("make_void")
	var issues: Array=preload("res://scripts/map_check.gd").run(ed.map)
	var kinds:=issues.map(func(entry):return entry.kind)
	check("選択から空白・検査",ed.map.is_void(Vector2i(2,1)) and "deploy_void" in kinds and "void_island" in kinds)
	ed.selection_mask.set_value(Vector2i(2,1),1)
	ed.height_command("make_ground")
	check("選択から地図",not ed.map.is_void(Vector2i(2,1)))
	ed.footprint.pending[Vector2i(-2,1)]=true
	ed.footprint.apply(ed)
	check("外に描いて広がり地点も移る",ed.map.width==7 and ed.map.points["旗"]==Vector2(3,1) and ed.map.is_void(Vector2i(1,1)))
	ed.footprint.pending[Vector2i(0,1)]=false
	ed.footprint.apply(ed)
	check("保存時の外周だけを切る",ed.map_for_save().size==[5,3] and ed.map_for_save().points["旗"]==[1.0,1.0])
	ed.trim_void=false
	check("切らずに保存",ed.map_for_save().size==[7,3])
	ed.map.sea=90
	var stack=ed.layer_stack
	var sheet: Dictionary=stack.sheet("加算",Vector2i(1,1))
	sheet.mode="add"
	sheet.heights[0]=100
	sheet.influence[0]=1
	stack.layers.append(sheet)
	stack.compose(ed,Rect2i(0,0,1,1),false)
	check("海面を表示・重ね方に使う",ed._height_ui.sea_level()==90 and ed.map.heights[0]==int(stack.layers[0].heights[0])+10)
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(temp_dir)
	print("地図の形の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
