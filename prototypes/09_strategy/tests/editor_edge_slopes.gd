extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-borders-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var tool=ed.edge_slope
	ed._height_ui.select_tool("edge_slope")
	tool.first=Vector3i(2,2,0)
	tool.last=tool.first
	tool.changed={tool.first:1}
	tool.value=1
	tool.record(ed,Vector3i(6,5,0),true)
	tool.commit(ed)
	var serialized: Dictionary=ed.map.to_dict()
	check("Shiftでまっすぐな境目を保存",serialized.edges=={"h":[[66,1],[98,1],[130,1],[162,1]]})
	ed.replace_map(serialized,false)
	check("読み込むと同じ指定",ed.map.borders.get_value(Vector2i(2,4),Vector2i(3,4),32)==1)
	ed.height_command("overlay",5)
	check("表示の切替と3色",bool(ed.display.flags&32) and tool.COLORS[0]!=tool.COLORS[1] and tool.COLORS[1]!=tool.COLORS[2] and tool.COLORS[2]!=tool.COLORS[0])
	ed.map.edge[0]=1
	ed.map.heights[0]=6
	var kinds: Array=preload("res://scripts/map_check.gd").run(ed.map).map(func(r):return r.kind)
	check("見た目と歩行が違う境目を注意","visual_step_walkable" in kinds)
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(temp_dir)
	print("坂/崖の道具の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
