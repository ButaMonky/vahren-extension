extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-footprint-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	ed._height_ui.select_tool("footprint")
	await settle()
	var terrain := panel_control("NewGroundTerrain") as OptionButton
	var height := panel_control("NewGroundHeight") as SpinBox
	check("外周の初期値は草地と地図の海面",terrain.get_selected_metadata()=="grass" and height.value==ed.map.sea)
	for i in terrain.item_count:
		if terrain.get_item_metadata(i) == "sand":
			await accessible(terrain)
			await press_item(terrain.get_popup(), i)
			break
	await number("NewGroundHeight",137)
	var c:=Vector2i(16,12)
	var original_height: int = ed.map.h_at(c)
	var original_ground: String = ed.map.terrain[ed.map.idx(c)]
	for remove:bool in [true,false]:
		var button:=panel_control("EraseGround" if remove else "RestoreGround") as Button
		await accessible(button)
		await tap(button.get_global_rect().get_center())
		await tap(pos_at(c))
		check(button.text+" を選んで通常クリック",button.button_pressed and ed.map.is_void(c)==remove)
	check("消して戻した既存マスは選んだ追加値で塗り替わらない",ed.map.h_at(c)==original_height and ed.map.terrain[ed.map.idx(c)]==original_ground)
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
	check("外周に足した一層の地図は指定した砂と絶対高度137",ed.map.terrain[ed.map.idx(Vector2i(0,1))]=="sand" and ed.map.h_at(Vector2i(0,1))==137)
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
	await check_layered_growth()
	await check_repeated_growth()
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(temp_dir)
	print("地図の形の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))

# 左上へ広げたときに、既存のレイヤー・印・編集結果を一筆分だけずらす。
func check_layered_growth() -> void:
	var source: Dictionary = ed.BattleMap.blank_dict(18,12)
	source.points = {"旗":[4,5]}
	ed.replace_map(source, false)
	ed._height_ui.select_tool("footprint")
	var stack = ed.layer_stack
	var mask := PackedFloat32Array()
	mask.resize(18*12)
	mask.fill(1.0)
	mask[5*18+4] = 0.5
	stack.layers[0].mask = mask
	var sheet: Dictionary = stack.sheet("丘", Vector2i(3,2))
	sheet.offset = Vector2i(3,4)
	sheet.heights.fill(48)
	sheet.influence.fill(1)
	stack.layers.append(sheet)
	stack.select(ed,1)
	stack.compose(ed,Rect2i(3,4,3,2),false)
	var old_map: Dictionary = ed.map.to_dict()
	var old_layers: Dictionary = stack.export_layers().duplicate(true)
	var elevation: int = ed.map.h_at(Vector2i(4,5))
	ed.footprint.pending[Vector2i(-3,-2)] = true
	ed.footprint.apply(ed)
	check("複数レイヤーの背景にも追加値を保存",ed.map.terrain[0]=="sand" and ed.map.heights[0]==137 and stack.layers[0].terrain[0]=="sand" and stack.layers[0].heights[0]==137)
	check("左上への拡張は押したマスだけを足場にする",ed.map.width==21 and ed.map.height==14 and not ed.map.is_void(Vector2i.ZERO) and ed.map.is_void(Vector2i(1,0)))
	check("拡張の後も足場の道具と選択レイヤーを保つ",ed._height_ui.selected_id=="footprint" and stack.selected==1 and stack.layers.size()==2)
	check("レイヤーと地点と高さは同じ距離だけ移動",stack.layers[1].offset==Vector2i(6,6) and ed.map.points["旗"]==Vector2(7,7) and ed.map.h_at(Vector2i(7,7))==elevation)
	check("背景マスクを新しい行幅に移す",stack.layers[0].mask.size()==21*14 and stack.layers[0].mask[7*21+7]==0.5)
	var grown: Dictionary = ed.map.to_dict()
	var grown_layers: Dictionary = stack.export_layers().duplicate(true)
	ed.undo()
	check("拡張を一回取り消すと地図とレイヤーが元通り",ed.map.to_dict()==old_map and stack.export_layers()==old_layers)
	ed.redo()
	check("やり直すと足場とレイヤーが再現する",ed.map.to_dict()==grown and stack.export_layers()==grown_layers)
	ed.minimap.setup(ed.view,ed.camera,ed.data["terrains"])
	var img: Image = ed.minimap._img
	var fast := img.get_data()
	img.fill(Color(0,0,0,0))
	for y in ed.map.height:
		for x in ed.map.width: ed.minimap._paint(Vector2i(x,y))
	check("ミニマップを全マスの従来描画と画素ごとに比較",img.get_data()==fast)
	var fortified: Dictionary = ed.BattleMap.blank_dict(32,24)
	fortified.objects = [{"id":"gate_wood", "x":8, "y":6}]
	ed.replace_map(fortified, false)
	ed._height_ui.select_tool("footprint")
	var units_before: int = ed.sim.n
	ed.footprint.pending[Vector2i(-2,2)] = true
	ed.footprint.apply(ed)
	check("門のある地図では建物とその戦闘用の表示を引き継ぐ",units_before>0 and ed.sim.n==units_before and ed.map.objects[0].x==10 and ed.view.batch_has_all_objects())

# 共有画像を移して使い続けても、全画面を作り直したときと同じ画素になる。
func check_repeated_growth() -> void:
	var fixture: Dictionary = ed.BattleMap.blank_dict(32,24)
	fixture.height[9] = fixture.height[9].left(18) + "c8" + fixture.height[9].substr(20)
	fixture.points = {"目印":[4,6]}
	ed.replace_map(fixture,false)
	ed.set_mode("height")
	ed.split_view.set_enabled(true)
	ed._height_ui.select_tool("footprint")
	await settle()
	var states: Array[Dictionary] = [ed.map.to_dict()]
	var cells := [Vector2i(-2,-3),Vector2i(-1,5),Vector2i(36,29),Vector2i(39,-1)]
	for cell: Vector2i in cells:
		ed.footprint.pending[cell] = true
		ed.footprint.pending[Vector2i(9,9)] = false
		ed.footprint.apply(ed)
		await settle()
		states.append(ed.map.to_dict())
	var last := Vector2i(39,0)
	check("二画面で連続拡張しても指定した追加値を保持",ed.map.h_at(last)==137 and ed.map.terrain[ed.map.idx(last)]=="sand")
	var shared = ed.overview
	var colors: PackedByteArray = shared.terrain_image.get_data()
	var heights: PackedByteArray = shared.height_image.get_data()
	var ground: PackedByteArray = shared.height_bytes
	var mini: PackedByteArray = ed.minimap._img.get_data()
	shared._build(ed)
	ed.minimap.setup(ed.view,ed.camera,ed.data.terrains)
	check("連続拡張の共有画像と空白の高さが全再描画と一致",colors==shared.terrain_image.get_data() and heights==shared.height_image.get_data() and ground==shared.height_bytes)
	check("連続拡張で原点が動いてもミニマップの全画素が一致",mini==ed.minimap._img.get_data())
	for i in range(cells.size()-1,-1,-1):
		ed.undo()
		check("連続拡張を一筆ずつ取り消す %d"%i,ed.map.to_dict()==states[i])
	for i in range(1,states.size()):
		ed.redo()
		check("連続拡張を一筆ずつ再現する %d"%i,ed.map.to_dict()==states[i])
