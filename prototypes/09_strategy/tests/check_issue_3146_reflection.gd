# --script res://tests/check_issue_3146_reflection.gd（画面あり）
extends SceneTree

const Reflection := preload("res://scripts/surface_reflections.gd")
const Battle := preload("res://scripts/battle_view.gd")
var vp := SubViewport.new()
var layer := Reflection.new()
var m := preload("res://scripts/battle_map.gd").new()
var state := {}
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		failures += 1
		print("NG ",label)

func depth(bank: int):
	var z := Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
	for y in 128:
		var value := 16.0+(y-3+0.5+(bank if y<=60 else 0))/8.0
		for x in 128:
			z.set_pixel(x,y,Color(floor(value)/255.0,value-floor(value),1))
	state.depth_tex = ImageTexture.create_from_image(z)

func shot(dt := 0.0) -> Image:
	layer.sync(dt)
	await RenderingServer.frame_post_draw
	return vp.get_texture().get_image()

func run():
	vp.size = Vector2i(128,128)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(layer)
	m.heights.resize(256)
	m.width = 16
	m.height = 16
	m.terrain.resize(256)
	m.terrain.fill("mirror")
	m.terrain_defs = {"mirror":{},"water":{"reflection":"none"},"ice":{},"polished":{},"river":{}}
	var view := Battle.new()
	var mm := view._make_multimesh(1)
	view.free()
	mm.visible_instance_count = 1
	mm.set_instance_transform_2d(0,Transform2D(Vector2(40,0),Vector2(0,40),Vector2(44,20)))
	mm.set_instance_custom_data(0,Color(0,0,1,1))
	mm.set_instance_color(0,Color(50.0/255,0,0,1))
	var im := Image.create_empty(40,40,false,Image.FORMAT_RGBA8)
	im.fill(Color.GREEN)
	im.fill_rect(Rect2i(0,30,40,10),Color.RED)
	state = {"sim":{"map":m},"_atlas":ImageTexture.create_from_image(im),"_sprite_mm":mm,
		"_terrain_window":Rect2(0,0,128,128),"off":Vector2(64,3),"ts":{"tile_w":32,"tile_h":16},
		"renderer":{"DEPTH_BIAS":16.0},"_reflection_uv":[Vector4(0,0,1,1)],
		"_reflection_feet":[Vector2(20,40)],"_obj_slot":{},"_obj_img":{}}
	depth(0)
	layer.setup(state)
	var flat := await shot()
	print("flat ",flat.get_used_rect())
	check(flat.get_pixel(64,60).r>0.4 and flat.get_pixel(64,72).g>0.4 and flat.get_pixel(64,59).a==0,"鏡の根元と上下")
	m.heights[51] = 2
	layer.changed([Vector2i(3,3)])
	depth(4)
	var high := await shot()
	check(high.get_pixel(64,67).a==0 and high.get_pixel(64,68).r>0.4 and high.get_pixel(64,74).r>0.4,"段差4pxで8px移動")
	depth(0)
	state._terrain_window.position = Vector2(200,200)
	check((await shot()).get_used_rect().size==Vector2i.ZERO,"窓外")
	state._terrain_window.position = Vector2.ZERO
	check((await shot(1.0)).get_data()==flat.get_data(),"再入")
	for kind in ["water","ice","polished","river","mirror"]:
		var edits := []
		m.terrain.fill(kind)
		for i in 256: edits.append(Vector2i(i%16,i>>4))
		layer.changed(edits)
		var a := await shot()
		var b := await shot(0.83)
		check(a.get_used_rect().has_area()==(kind!="water"),"明示無効と地形変更 "+kind)
		check((a.get_data()!=b.get_data())==(kind=="river"),"水だけ時間変化 "+kind)
	mm.set_instance_color(0,Color(0,0,0,0))
	check(not (await shot()).get_used_rect().has_area(),"遮蔽された兵")
	mm.set_instance_color(0,Color(0,0,0.5,1))
	check(not (await shot()).get_used_rect().has_area(),"足元影")
	mm.set_instance_color(0,Color(0,0,0.25,1))
	check(not (await shot()).get_used_rect().has_area(),"遮蔽された建物")
	mm.set_instance_color(0,Color(50.0/255,0,0.25,1))
	for x in 40:
		for y in 40:
			if y>=40-absf(x-19.5)*0.5: im.set_pixel(x,y,Color.TRANSPARENT)
	state._atlas = ImageTexture.create_from_image(im)
	state._obj_slot = {"house":0}
	state._obj_img = {"house":im}
	var house := await shot()
	print("HOUSE ",layer._reflection_base(im,Vector2(20,40),0.5),house.get_used_rect(),house.get_pixel(47,54),house.get_pixel(64,54),house.get_pixel(80,54))
	check(house.get_pixel(47,54).a>0 and house.get_pixel(64,54).a==0 and house.get_pixel(80,54).a>0,"まとめ絵差替えと左右の壁")
	# 緑の天板は映さず、赤い側面だけが手前に接する。
	var deck := Image.create_empty(64,40,false,Image.FORMAT_RGBA8)
	deck.fill(Color.GREEN)
	deck.fill_rect(Rect2i(0,36,64,4),Color.RED)
	var footprint := [[0,0],[0,1],[1,0],[1,1]]
	var props := {"cells":footprint,"walkable":true,"height":2}
	check(layer._deck_band(deck,props)>0 and layer._deck_band(deck,{"cells":footprint})==0,"歩行床と建物の分離")
	m.object_defs = {"platform":props}
	state._obj_slot = {"platform":0}
	state._obj_img = {"platform":deck}
	state._reflection_feet = [Vector2(32,40)]
	state._atlas = ImageTexture.create_from_image(deck)
	mm.set_instance_transform_2d(0,Transform2D(Vector2(64,0),Vector2(0,40),Vector2(32,20)))
	var reflection := await shot()
	check(reflection.get_pixel(64,60).r>0.4 and reflection.get_used_rect().end.y<=63,"側面の厚み")
	var green := 0
	for x in 128:
		for y in 128:
			if reflection.get_pixel(x,y).g>0.01: green+=1
	check(green==0,"天板の映り込みなし")
	props.anim = "floating"
	state._obj_slot = {"@anim/floating/1":0}
	state._obj_img = {"@anim/floating/1":deck}
	state._atlas = ImageTexture.create_from_image(deck)
	check((await shot()).get_data()==reflection.get_data(),"揺れる床のコマも同じ側面")
	m.terrain_defs.mirror.reflection = "none"
	layer.changed([Vector2i(3,3)])
	check(not (await shot()).get_used_rect().has_area(),"反射定義の差替え")
	var defs={"terrain_defs":{"shared":{"name":"水面"},"other":{"reflection":"ICE"}}}
	for i in 256:
		var label=["ice","none","polished","water","mirror","","marble","砂利"][i%8]
		defs.terrain_defs.shared.reflection=label
		defs.terrain_defs.other.name=str(i)
		if i%3==0: defs.terrain_defs.other.erase("reflection")
		if i%5==0: defs.terrain_defs.other.reflection="mirror"
		if i%7==0: defs.terrain_defs.shared.erase("reflection")
		if i%11==0: defs.terrain_defs["stone"]={"name":"氷"}
		if i%13==0: defs.terrain_defs.erase("stone")
		check(layer._current_materials(defs)==layer._classifications(defs),"素材の追加・編集・削除 %d"%i)
		check(layer._reflection_kinds.size()<=3*defs.terrain_defs.size(),"分類表の上限 %d"%i)
	print("3146 failures=",failures)
	quit(int(failures>0))
