extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("warp-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var stack=ed.layer_stack
	var tool=ed.transform_tools
	var l: Dictionary=stack.sheet("目印",Vector2i(4,4))
	l.influence.fill(1)
	l.heights=PackedFloat32Array([0,10,40,80,5,11,54,96,7,38,73,120,9,39,98,255])
	l.terrain[0]="rock"
	stack.insert(ed,l,1,"目印")
	var native=stack.compositor()
	var src: PackedVector2Array=tool.corners(Rect2i(0,0,4,4))
	var rotate:=PackedVector2Array([Vector2(4,0),Vector2(4,4),Vector2(0,4),Vector2.ZERO])
	var flip:=PackedVector2Array([Vector2(4,0),Vector2.ZERO,Vector2(0,4),Vector2(4,4)])
	var r:=Rect2i(0,0,4,4)
	check("90度回転・鏡像",native.warp_layer(l,rotate,r,0).heights[3]==0 and native.warp_layer(l,flip,r,0).heights[12]==255)
	var scaled: PackedVector2Array=tool.corners(Rect2i(0,0,8,8))
	var vals:=[]
	var terrain:=true
	for i in 3:
		var result: Dictionary=native.warp_layer(l,scaled,Rect2i(0,0,8,8),i)
		vals.append(result.heights[3])
		terrain=terrain and result.terrain[1]=="rock"
	check("2倍・補間3種・地形は最近傍",vals[0]!=vals[1] and vals[1]!=vals[2] and terrain)
	var shear:=PackedVector2Array([Vector2.ZERO,Vector2(4,0),Vector2(8,4),Vector2(4,4)])
	var perspective:=PackedVector2Array([Vector2(2,1),Vector2(5,0),Vector2(6,4),Vector2(0,4)])
	var warped: Dictionary=native.warp_layer(l,shear,Rect2i(0,0,8,4),0)
	var mapped: PackedVector2Array=native.project_handles(src,perspective,src)
	var match_corners:=mapped.size()==4
	for i in 4: match_corners=match_corners and mapped[i].distance_to(perspective[i])<0.001
	check("剪断・遠近の4点",warped.heights[3*8+6]==255 and match_corners)
	ed.set_mode("height")
	ed._height_ui.select_tool("scale")
	tool.begin(ed)
	tool.quad=scaled
	tool.preview(ed)
	var first: Dictionary=stack.layers[1]
	tool.quad=src
	tool.preview(ed)
	var exact: bool=stack.layers[1].heights==l.heights
	tool.quad=scaled
	tool.clip=true
	tool.preview(ed)
	check("元画像から再計算・拡張と切り抜き",exact and first.size==Vector2i(8,8) and stack.layers[1].size==Vector2i(4,4))
	tool.cancel(ed)
	check("取消で元のデータ",stack.layers[1]==l)
	for tool_name in ["unified","transform3d","handles"]:
		ed._height_ui.select_tool(tool_name)
		tool.begin(ed)
		tool.prior=tool.base.duplicate()
		if tool_name=="unified":
			tool.held=8
			tool.anchor=Vector2(2,2)
			tool.update_drag(ed,Vector2(4,3),false,false)
			check("統合変形で枠全体を移動",tool.quad[0]==Vector2(2,1))
		elif tool_name=="transform3d":
			tool.parameters["Z回転"]=90.0
			tool.from_numbers()
			check("3DのZ軸90度回転",tool.quad[0].distance_to(Vector2(4,0))<0.001)
		else:
			tool.pins=PackedVector2Array([Vector2.ZERO,Vector2(4,0)])
			tool.moved=tool.pins.duplicate()
			tool.held=1
			tool.update_drag(ed,Vector2(8,0),false,false)
			check("ハンドル2点で原点を固定して2倍",tool.quad[2].distance_to(Vector2(8,8))<0.001)
		tool.cancel(ed)
	var mask:=EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
	mask.set_value(Vector2i(1,0),0.5)
	ed.apply_selection(mask,"試験")
	tool.clip=false
	for mode in [1,2]:
		tool.target=mode
		tool.begin(ed)
		for i in 4: tool.quad[i]+=Vector2(2,1)
		tool.preview(ed)
		tool.commit(ed)
		check("選択した中身を新層に" if mode==1 else "選択の形だけ移す",stack.layers.size()==3 and stack.layers[2].offset==Vector2i(3,1) if mode==1 else ed.selection_mask.value(Vector2i(3,1))==0.5)
		ed.undo()
		check("履歴で選択とレイヤーを戻す",stack.layers.size()==2 and ed.selection_mask.value(Vector2i(1,0))==0.5)
	ed.queue_free()
	await settle()
	print("変形道具の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng!=0))
