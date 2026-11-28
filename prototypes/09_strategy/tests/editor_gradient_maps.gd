# 白黒の帯の257標本と地図の実高度を、単画面・真上・斜めの入力で確かめる。
extends "res://tests/editor_paint_tools.gd"

const Maps := preload("res://scripts/editor/gradient_maps.gd")
const STRIP_BEGIN := Vector2i(10,12)
const STRIP_END := Vector2i(18,12)

func _initialize() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("gradient-maps-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await defaults(KEY_G,false,"gradient")
	var picker:=panel_control("GradientMap") as OptionButton
	var unique:Dictionary={}
	var valid:=picker.item_count==Maps.MAPS.size()+1
	for i in range(1,picker.item_count):
		var data:=Maps.table(i)
		unique[data.to_byte_array().hex_encode()]=true
		var spec:Array=Maps.MAPS[i-1][1]
		valid=valid and data.size()==257 and data[0]==spec[0] and data[256]==spec[-1] and picker.get_item_icon(i)!=null
	check("40種類・各257標本・両端の高さと白黒見本",valid and unique.size()==Maps.MAPS.size() and unique.size()>=40)
	var ramp:=Maps.table(1)
	var full:=true
	for i in 257:full=full and ramp[i]==i
	check("直線の帯で両端を含む0から256の全標本に届く",full)
	var stairs:=index_of(picker.get_popup(),"四段の階段")
	await press_item(picker.get_popup(),stairs)
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single":ed.split_view.activate_kind(kind)
		await settle()
		await stroke_check(kind,[0,85,170,255])
	if not shown("GradientReverse"):await click_control("PaintDetails")
	await switched("GradientReverse",true)
	await stroke_check("iso",[255,170,85,0])
	await switched("GradientReverse",false)
	ed.split_view.set_enabled(false)
	await settle()
	await press_item(picker.get_popup(),0)
	await stroke_check("single",[104,74,54,24])
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("高さグラデーションの帯：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng!=0))

# 通常画面と分割画面の同じマスをマウス位置へ変換する。
func strip_pixel(kind:String,cell:Vector2i) -> Vector2:
	if kind=="single":return pos_at(cell)
	var pane=ed.split_view.pane(kind)
	return pane.global_position+pane.project_ground(Vector2(cell)+Vector2(.5,.5))

# 押している間は白黒の下見だけが変わり、離した後で同じ高さが地図に載る。
func stroke_check(kind:String,expected:Array) -> void:
	var a:=strip_pixel(kind,STRIP_BEGIN)
	var b:=strip_pixel(kind,STRIP_END)
	await motion(a,root.get_mouse_position())
	var original:PackedInt32Array=ed.map.heights.duplicate()
	mouse(a,true)
	drag_event(a,b)
	await settle()
	await RenderingServer.frame_post_draw
	var image:ImageTexture=ed.paint_input.extra._gradient_image
	var samples:=[]
	if image!=null:
		var preview:=image.get_image()
		for dx in [0,3,5,8]:samples.append(roundi(255*preview.get_pixel(STRIP_BEGIN.x+dx,STRIP_BEGIN.y).r))
	check(kind+"・ドラッグ中の下見が指定の高度で地図は未確定",samples==expected and original==ed.map.heights)
	mouse(b,false)
	await settle()
	samples.clear()
	for dx in [0,3,5,8]:samples.append(ed.map.h_at(STRIP_BEGIN+Vector2i(dx,0)))
	check(kind+"・確定した高度が白黒の帯と一致",samples==expected)
	await key(KEY_Z,true)
