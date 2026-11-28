extends "res://tests/editor_paint_engine.gd"
const Adjust := preload("res://scripts/editor/height_adjust.gd")
func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("adjust-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var c:=preload("res://scripts/common/curve01.gd").new()
	c.configure(PackedVector2Array([Vector2.ZERO,Vector2(0.5,0.75),Vector2.ONE]),PackedByteArray([0,0,0]))
	check("レベルとトーンカーブ",is_equal_approx(Adjust.mapped("レベル",60,{"in_low":10,"in_high":110,"out_high":200},c,64,0,255),100) and is_equal_approx(Adjust.mapped("トーンカーブ",127.5,{},c,64,0,255),191.25))
	check("しきい値・段差・反転",Adjust.mapped("しきい値",90,{"threshold":95,"lower":12},c,64,0,255)==12 and Adjust.mapped(Adjust.MENU[3],49,{"by_step":true,"step":16},c,64,0,255)==48 and Adjust.mapped("反転",90,{},c,64,0,255)==38)
	var s=ed.layer_stack
	var l: Dictionary=s.sheet("試験",Vector2i(3,1))
	l.heights.fill(100)
	l.influence.fill(1)
	s.insert(ed,l,1,"試験")
	var m:=EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
	m.set_value(Vector2i.ZERO,1)
	m.set_value(Vector2i(1,0),0.5)
	ed.apply_selection(m,"選択")
	check("度数分布は選択内の2マス",Adjust.histogram(l,ed)[100]==2)
	Adjust.open(ed,"しきい値",{"threshold":50,"upper":200},true)
	check("選択の中・半分・外",s.layers[1].heights==PackedFloat32Array([200,150,100]))
	ed.undo()
	var ev:=InputEventKey.new()
	ev.pressed=true
	ev.ctrl_pressed=true
	ev.keycode=KEY_F
	ed.set_mode("height")
	ed._unhandled_input(ev)
	check("Ctrl+Fで同じ設定を再適用",s.layers[1].heights==PackedFloat32Array([200,150,100]))
	var paint=ed.paint_input.extra
	paint._start=Vector2.ZERO
	paint._position=Vector2(2,0)
	paint._background=200
	paint._options={"target":0,"gradient_shape":"linear","repeat_mode":"none","reverse":false,"gradient_curve":c}
	check("グラデーションの中点に共通曲線を適用",is_equal_approx(paint._gradient_target(Vector2(1,0)),150))
	ed.queue_free()
	await settle()
	print("高さ調整の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng!=0))
