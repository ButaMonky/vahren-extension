# 地形と物の道具を同じ地図で使い、再配置・手置き・除外・保存を確かめる。
extends "res://tests/editor_gimp_keys.gd"

const Actions := preload("res://scripts/editor/auto_object_actions.gd")
const CELL := Vector2i(15,12)


func seed_forest() -> void:
	var def: Dictionary = ed.map.terrain_defs.forest
	def.auto_objects = {"types":[{"id":"scenery_tree_round","weight":1}],"density":1.0,"seed":17,"edge_distance":0}
	ed.map.refresh_auto_objects()


func stroke(c: Vector2i,id: String) -> void:
	ed.begin_edit()
	ed.set_cell(c,id,-1,-1)
	ed.end_edit()


func source(c: Vector2i) -> Dictionary:
	return ed.map.auto_object_at(ed.map.idx(c))


# 地図の右と左、両方の投影で実際のマスをクリックする。
func pixel(c: Vector2i, kind: String) -> Vector2:
	var pane=ed.split_view.pane(kind)
	return pane.get_global_transform_with_canvas()*pane.project(Vector2(c)+Vector2(.5,.5),ed.map.h_at(c))


func old_map() -> void:
	ed._open_path("res://data/maps/valley.json")
	var expected := 0
	var assigned: Dictionary = ed.data.tileset.scatter
	var hasher := preload("res://scripts/slope_renderer.gd").new()
	for i in ed.map.terrain.size():
		var c := Vector2i(i%ed.map.width,i/ed.map.width)
		if ed.map.blocked[i] or ed.map.is_void(c): continue
		var acc := 0.0
		var roll: float = hasher._hash01(c.x,c.y,1)
		for e in assigned.get(ed.map.effective_terrain_at(c),[]):
			acc += e.chance
			if roll >= acc: continue
			if str(e.deco).begins_with("tree"):
				expected+=1
				var ob := source(c)
				if ob.get("id","") != "scenery_"+e.deco:
					check("旧地図の木の位置・種類 "+str(c),false)
					return
			break
	check("旧地図の木の種類・位置・総数を維持",expected>0 and ed.map.auto_object_count()==expected)
	print("嵐の谷：従来の木 %d 本、配置 %d 本" % [expected,ed.map.auto_object_count()])


func _initialize() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1920,1080)
	root.borderless=true
	root.gui_embed_subwindows=true
	temp_dir=OS.get_temp_dir().path_join("vahren-auto-%d"%Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await old_map()
	await fresh_map()
	seed_forest()
	stroke(CELL,"forest")
	var original:=source(CELL).duplicate(true)
	check("有効な林から木を作る",original.get("id")=="scenery_tree_round")
	stroke(CELL,"sand")
	check("砂にすると自動の木が消える",source(CELL).is_empty())
	stroke(CELL,"forest")
	check("同じ種なら同じ位置・種類・向き",source(CELL)==original)
	ed.begin_edit()
	check("手で置いた物は優先できる",ed.place_object("wall_stone",CELL))
	ed.end_edit()
	stroke(CELL,"sand")
	stroke(CELL,"forest")
	check("手置きと重なる木は生えず、塗り直しても手置きが残る",source(CELL).is_empty() and ed._object_at(CELL)>=0)
	ed.undo()
	ed.undo()
	ed.undo()
	check("手置きを取り消すと元の木が戻る",source(CELL)==original)
	ed.set_mode("object")
	ed.split_view.set_enabled(true)
	ed.split_view.look_at(Vector2(CELL))
	await settle()
	var objtool=ed.tools[ed._tool_numbers.tool_object]
	objtool.mode=objtool.Mode.REMOVE
	await tap(pixel(CELL,"top"))
	check("真上の画面で木を消すと置かない印が残る",source(CELL).is_empty() and ed.map.auto_exclusions.has(ed.map.idx(CELL)))
	stroke(CELL,"sand")
	stroke(CELL,"forest")
	check("林を塗り直しても置かない印を守る",source(CELL).is_empty())
	var saved: Dictionary = ed.map.to_dict()
	var reopened=ed.BattleMap.new()
	reopened.setup(saved,ed.common_terrain_defs,ed.data.rules,ed.data.objects)
	check("ゲーム用の地図を再読しても印が残る",reopened.auto_exclusions.has(ed.map.idx(CELL)))
	ed.height_command("clear_auto_marks")
	check("印を消して再生成",source(CELL)==original)
	ed.undo()
	check("印を消す操作を取り消せる",source(CELL).is_empty())
	ed.redo()
	var spot:=pixel(CELL,"top")
	await motion(spot,root.get_mouse_position())
	mouse(spot,true,false,false,false,MOUSE_BUTTON_RIGHT)
	mouse(spot,false,false,false,false,MOUSE_BUTTON_RIGHT)
	await settle()
	var menu: PopupMenu
	for popup in ed._ui.find_children("*","PopupMenu",true,false):
		if popup.visible and popup.item_count and popup.get_item_text(0) == "固定にする": menu=popup
	if menu:
		await press_item(menu,0)
		check("右クリックでその木だけ固定できる",ed._object_at(CELL)>=0 and source(CELL).is_empty())
		ed.undo()
	else: check("自動の物の右クリックに「固定にする」がある",false)
	objtool.mode=objtool.Mode.MOVE
	var dest:=CELL+Vector2i.RIGHT
	var a:=pixel(CELL,"iso")
	var b:=pixel(dest,"iso")
	await motion(a,root.get_mouse_position())
	mouse(a,true)
	await motion(b,a,true)
	mouse(b,false)
	await settle()
	check("斜めの画面で自動の木を移すと固定される",ed._object_at(dest)>=0 and source(CELL).is_empty())
	stroke(dest,"sand")
	check("固定後は塗り直しても残る",ed._object_at(dest)>=0)
	var other:=CELL+Vector2i.DOWN*2
	stroke(other,"forest")
	Actions.select_all(ed)
	check("自動の物だけを選ぶ",ed.selection_mask.value(other)>=.5 and ed.selection_mask.value(dest)==0.0)
	Actions.show_objects(ed,false)
	check("非表示でもデータは残る",not ed.map.show_auto_objects and not source(other).is_empty())
	Actions.show_objects(ed,true)
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://task-110-auto-objects.png")
	Actions.fix(ed,Vector2i.ZERO,true)
	check("すべて固定",ed.map.auto_object_count()==0 and ed._object_at(other)>=0)
	ed.undo()
	check("一度戻すと未固定に戻る",not source(other).is_empty())
	ed.queue_free()
	await settle()
	print("地形からの自動配置：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
