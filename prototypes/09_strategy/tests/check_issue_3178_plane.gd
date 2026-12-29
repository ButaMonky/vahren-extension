extends "res://tests/check_issue_3146_reflection.gd"

const Structure := preload("res://scripts/reflection_structure.gd")


# 2本の柱の間が空洞でも、梁は右下がりのまま映る。
func run():
	var gate := Image.create_empty(80,64,false,Image.FORMAT_RGBA8)
	for x in 80:
		var base := 60 - absi(x-64)/2
		gate.fill_rect(Rect2i(x,base-26,1,6), Color.RED)
		if x<13 or x>=58:
			gate.fill_rect(Rect2i(x,base-20,1,20), Color.BLUE)
	var props := {"cells":[[0,0],[3,0]]}
	var cols := Structure.columns(gate,props,0.5,0)
	check(cols.size()==80 and absf(cols[40].r-cols[16].r-12)<0.6,"開口部も柱の角度を保つ")
	gate.flip_x()
	var reverse := Structure.columns(gate,{"cells":[[0,0],[0,3]]},0.5,0)
	check(reverse.size()==80 and absf(reverse[39].r-reverse[63].r-12)<0.6,"逆向きの柵")
	gate.flip_x()
	check(Structure.columns(gate,{},0.5,0).is_empty(),"足場不明の絵は推測しない")
	var deck := Image.create_empty(256,168,false,Image.FORMAT_RGBA8)
	for x in 256:
		var inset := absi(128-x)/2
		deck.fill_rect(Rect2i(x,20+inset,1,136-2*inset),Color.GREEN)
		deck.fill_rect(Rect2i(x,150-inset,1,6),Color.BLUE)
	for dx: int in [0,112]:
		for i in range(8,128):
			var top := 70-i/2+dx/2
			var pillar := i%20<7
			deck.fill_rect(Rect2i(i+dx,top-(4 if pillar else 0),1,19 if pillar else 4),Color.RED)
	var cells := []
	for x in 8:
		for y in 8: cells.append([x,y])
	var profile := Structure.columns(deck,{"cells":cells,"walkable":true},0.5,5)
	var marked := 0
	for c in profile:
		if c.a>c.b and c.b>=5: marked+=1
	check(marked>50 and marked<160,"床の上にある手前の欄干だけを認識")
	var tall := Image.create_empty(256,240,false,Image.FORMAT_RGBA8)
	tall.blit_rect(deck,Rect2i(0,0,256,168),Vector2i(0,72))
	check(Structure.columns(tall,{"cells":cells},0.5,5).is_empty(),"上余白だけでは塔と判定しない")
	for x in range(8,114):
		tall.fill_rect(Rect2i(x,70-x/2,1,6),Color.RED)
	var tower := Structure.columns(tall,{"cells":cells},0.5,5)
	check(tower.size()==256 and tower[12].a>0 and tower[220].a==0,"跳ね橋の梁を片側だけに投影")
	var keys := PackedInt32Array()
	for i in 256: keys.append(i)
	vp.size = Vector2i(128,128)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(layer)
	m.heights.resize(256)
	m.width=16
	m.height=16
	m.terrain.resize(256)
	m.terrain.fill("mirror")
	m.terrain_defs={"mirror":{},"river":{},"ice":{},"polished":{}}
	m.object_defs={"gate":props}
	var view := Battle.new()
	var mm := view._make_multimesh(1)
	view.free()
	mm.visible_instance_count=1
	mm.set_instance_transform_2d(0,Transform2D(Vector2(80,0),Vector2(0,64),Vector2(24,8)))
	mm.set_instance_custom_data(0,Color(0,0,1,1))
	mm.set_instance_color(0,Color(50.0/255,0,0.25,1))
	state={"sim":{"map":m},"_atlas":ImageTexture.create_from_image(gate),"_sprite_mm":mm,
		"_terrain_window":Rect2(0,0,128,128),"off":Vector2(64,3),"ts":{"tile_w":32,"tile_h":16},
		"renderer":{"DEPTH_BIAS":16.0},"_reflection_uv":[Vector4(0,0,1,1)],
		"_reflection_feet":[Vector2(64,60)],"_obj_slot":{"gate":0},"_obj_img":{"gate":gate}}
	depth(0)
	layer.setup(state)
	for kind in ["mirror","river","ice","polished"]:
		m.terrain.fill(kind)
		var edits := []
		for i in keys: edits.append(Vector2i(i%16,i/16))
		layer.changed(edits)
		var frame := await shot()
		for x in [16,40]:
			var at := Vector2i(24+x,8+60-absi(x-64)/2)
			check(frame.get_pixelv(at+Vector2i(0,21)).r>0.01,kind+" 梁 "+str(x))
			check(frame.get_pixelv(at+Vector2i(0,7)).a==0,kind+" 開口 "+str(x))
		check(frame.get_pixel(88,74).b>0.01,kind+" 柱")
	m.object_defs={"deck":{"cells":cells,"walkable":true,"height":4}}
	state._obj_img={"deck":deck}
	state._obj_slot={"deck":0}
	state._reflection_feet=[Vector2(128,156)]
	state._atlas=ImageTexture.create_from_image(deck)
	mm.set_instance_transform_2d(0,Transform2D(Vector2(128,0),Vector2(0,84),Vector2.ZERO))
	m.terrain.fill("mirror")
	var all_cells := []
	for i in keys: all_cells.append(Vector2i(i%16,i/16))
	layer.changed(all_cells)
	var reflected := await shot()
	var rgb := Vector3i.ZERO
	for y in 128:
		for x in 128:
			var c := reflected.get_pixel(x,y)
			if c.r>0.1: rgb.x+=1
			if c.g>0.1: rgb.y+=1
			if c.b>0.1: rgb.z+=1
	print("rail/deck/side ",rgb)
	check(rgb.x>30 and rgb.y==0 and rgb.z>100,"欄干と側面は映し、床の上面を除外")
	state._obj_img={"deck":tall}
	state._reflection_feet=[Vector2(128,228)]
	state._atlas=ImageTexture.create_from_image(tall)
	mm.set_instance_transform_2d(0,Transform2D(Vector2(96,0),Vector2(0,90),Vector2(16,0)))
	var raised := await shot()
	rgb=Vector3i.ZERO
	for y in 128:
		for x in 128:
			var c := raised.get_pixel(x,y)
			if c.r>0.1: rgb.x+=1
			if c.g>0.1: rgb.y+=1
			if c.b>0.1: rgb.z+=1
	print("beam/deck/side ",rgb)
	check(rgb.x>10 and rgb.y==0 and rgb.z>50,"跳ね橋の梁と側面だけを映す")
	print("3178 failures=",failures)
	quit(int(failures>0))
