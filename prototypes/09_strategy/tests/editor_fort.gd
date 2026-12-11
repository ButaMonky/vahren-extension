# 実際の道具の入力経路で砦の建設・門幅・移動・保存を確認する。
extends SceneTree

var ed
var fort
var selection
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label_text: String) -> void:
	if ok: print("OK ", label_text)
	else:
		failures += 1
		push_error(label_text)


func select_key(code: Key):
	for i in ed.tools.size():
		if ed.tools[i].key == code:
			ed._select_tool(i)
			return ed.tools[i]
	return null


func stroke(a: Vector2i, b: Vector2i) -> void:
	ed._hover=a
	ed._begin_stroke()
	ed._hover=b
	ed._end_stroke()


func count(id: String) -> int:
	var n := 0
	for ob in ed.map.objects:
		if ob.id == id: n += 1
	return n


func state() -> String:
	return ed.BattleMap.dict_to_text(ed.map.to_dict())


func walk(a: Vector2i,b: Vector2i) -> bool:
	var path: PackedVector2Array = ed.map.find_path(a,b,"walk")
	return not path.is_empty() and Vector2i(path[-1].floor()) == b


func run() -> void:
	ed=load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 3: await process_frame
	var a := Vector2i(4,4)
	var b := Vector2i(15,14)
	var size := b-a+Vector2i.ONE
	for side in 4:
		ed._open_dict(ed.BattleMap.blank_dict(32,32))
		fort=select_key(KEY_K)
		fort.side=side
		fort.gate_width=2
		fort.wall_height=24
		stroke(b,a)
		var r := Rect2i(a,size)
		var dims: Vector2i = fort._dimensions(r)
		var outside: Vector2i = fort._cell(r,dims.x/2,dims.y)
		var yard: Vector2i = fort._cell(r,dims.x/2,5)
		var top: Vector2i = fort._cell(r,dims.x/2,0)
		check(count("wall_tower")==4 and count("stairs_stone")==3 and count("gate_wood")==2,"方位%dの配置数" % side)
		check(walk(outside,yard) and walk(yard,top),"方位%dの門と階段の歩行経路" % side)
		check(not ed.map.can_step(fort._cell(r,0,-1),fort._cell(r,0,0),"walk"),"外から角塔へ直登できない")
	fort.side=3
	var gate: Vector2i = fort._cell(Rect2i(a,size),size.y/2,size.x-1)
	var initial := state()
	fort.mode=fort.Mode.GATE_WIDTH
	fort.gate_width=4
	stroke(gate,gate)
	check(count("gate_wood")==4,"門を2から4マスに拡張")
	var expanded := state()
	ed.undo()
	check(state()==initial,"門の変更を一手で復元")
	ed.redo()
	fort.gate_width=1
	stroke(gate,gate)
	check(count("gate_wood")==1,"門を1マスに縮小")
	ed.undo()
	check(state()==expanded,"拡張後の砦を復元")
	fort.mode=fort.Mode.BUILD
	stroke(a,b)
	check(state()==expanded,"建物がある敷地に重ねて作らない")
	stroke(Vector2i(24,24),Vector2i(25,25))
	check(state()==expanded,"狭い敷地では何も変更しない")
	ed.begin_edit()
	ed.set_cell(Vector2i(17,5),"rock",12,1)
	ed.place_object("flag_blue",a)
	ed.place_object("torch",Vector2i(26,19))
	ed.end_edit()
	var before_move := state()
	selection=select_key(KEY_C)
	stroke(a,b)
	selection._start_move()
	stroke(Vector2i(29,30),Vector2i(29,30))
	check(state()==before_move,"地図をはみ出す移動を拒否")
	stroke(Vector2i(18,14),Vector2i(18,14))
	check(state()==before_move,"移動先の別の建物を保護")
	var dest := a+Vector2i(3,1)
	stroke(dest,dest)
	check(ed.map.terrain[ed.map.idx(dest)]=="fort_06" and ed.map.h_at(dest)==ed.map.h_at(a+Vector2i(4,1)),"重なる矩形を移動")
	check(ed.map.terrain.count("rock")==1 and ed.map.terrain[ed.map.idx(Vector2i(14,4))]=="rock" and ed.map.h_at(Vector2i(14,4))==12 and ed.map.edge[ed.map.idx(Vector2i(14,4))]==1,"移動先の地面を保持")
	var flag_at := Vector2i(-1,-1)
	for ob in ed.map.objects:
		if ob.id=="flag_blue": flag_at=Vector2i(ob.x,ob.y)
	check(flag_at==dest and ed.map.obj_add[ed.map.idx(dest)]>0,"積んだ旗と塔を一緒に移動")
	var moved := state()
	ed.undo()
	check(state()==before_move,"重なる移動を一手で完全復元")
	ed.redo()
	check(state()==moved,"移動をやり直して完全一致")
	ed._save("user://fort_regression.json")
	# #808 から、名前のない地図は保存したファイル名を地図の名前にする。名前以外は移動後と同じであることを確かめる。
	check(ed.map.name=="fort_regression","名前のない地図は保存したファイル名を名前にする")
	var saved := state()
	ed.map.name="新しい地図"
	check(state()==moved,"保存しても名前以外は移動後のまま")
	ed.map.name="fort_regression"
	ed._open_dict(ed.DataLoader.load_json("user://fort_regression.json"))
	check(state()==saved,"移動後の保存・再読込で全項目一致")
	ed._open_path("res://data/maps/fort_workshop.json")
	check(walk(Vector2i(16,27),Vector2i(16,12)) and walk(Vector2i(16,12),Vector2i(17,7)),"見本の浅瀬から門・中庭・城壁上へ到達")
	fort=select_key(KEY_K)
	fort.mode=fort.Mode.WALL_LINE
	var walls := count("wall_stone")
	stroke(Vector2i(10,7),Vector2i(10,2))
	stroke(Vector2i(10,2),Vector2i(14,2))
	check(count("wall_stone")==walls+9,"角塔から直線2本をつないで折れた外壁を作る")
	var before_cross := state()
	stroke(Vector2i(16,20),Vector2i(16,16))
	check(state()==before_cross,"直線が既存の門を塞がない")
	print("砦の試験　失敗 ",failures," 件")
	quit(1 if failures else 0)
