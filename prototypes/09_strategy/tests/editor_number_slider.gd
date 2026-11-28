extends "res://tests/editor_paint_engine.gd"

func launch() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("batch-ui-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()

func pixel(c:Vector2i,kind:String) -> Vector2:
	if kind=="single":return pos_at(c)
	var pane=ed.split_view.pane(kind)
	return pane.global_position+pane.project_ground(Vector2(c)+Vector2.ONE*0.5)

func finish(title:String) -> void:
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("%s：成功 %d、失敗 %d"%[title,ok,ng])
	quit(int(ng!=0))

func _initialize() -> void:
	await launch()
	ed.set_mode("height")
	ed._height_ui.select_tool("brush")
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single": ed.split_view.activate_kind(kind)
		await settle()
		var knob=panel_control("PaintOpacity")
		await accessible(knob)
		var area:Rect2=knob.bar.get_global_rect()
		var a:=area.position+area.size*Vector2(.22,.2)
		var b:=area.position+area.size*Vector2(.65,.2)
		mouse(a,true);drag_event(a,b);mouse(b,false)
		check(kind+" 上半分の位置",absf(knob.value-65)<2)
		var fine: Array[float]=[]
		for shifted in [false,true]:
			knob.value=20
			a=area.position+area.size*Vector2(.22,.8)
			b=area.position+area.size*Vector2(.72,.8)
			mouse(a,true)
			var event:=InputEventMouseMotion.new()
			event.position=b;event.global_position=b;event.relative=b-a;event.shift_pressed=shifted;event.button_mask=MOUSE_BUTTON_MASK_LEFT
			root.push_input(event,true);mouse(b,false)
			fine.append(knob.value-20)
		check(kind+" 微調整",fine[0]>3 and fine[0]<7 and fine[1]>0 and fine[1]<fine[0])
		await tap(area.get_center())
		check(kind+" 数字を入力できる",knob.get_line_edit().has_focus())
		knob.get_line_edit().text="12.5";await key(KEY_ENTER)
		check(kind+" 確定",is_equal_approx(knob.value,12.5))
		var wheel:=InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.pressed=true;wheel.position=area.get_center();root.push_input(wheel,true);wheel.pressed=false;root.push_input(wheel,true)
		check(kind+" ホイール",is_equal_approx(knob.value,13.5))
		for i in [1,2,3]:
			var bp:Vector2=knob.strip.get_child(i).get_global_rect().get_center()
			await tap(bp)
			check(kind+" 増減・初期化 "+str(i),is_equal_approx(knob.value,[0,12.5,13.5,knob.initial][i]))
	var mask:=EditorSelectionMask.new(Vector2i(16,16))
	mask.set_value(Vector2i(8,8),1)
	var ops=preload("res://scripts/editor/selection_operations.gd")
	check("小数半径で選択率が変わる",ops.transform(mask,"feather",2.5).values!=ops.transform(mask,"feather",3).values)
	await click_control("BrushShapeChoice")
	await number("PaintBlur",12.5)
	check("筆先に12.5%が渡る",is_equal_approx(ed._height_ui.paint_options().hardness,.875))
	var old:=0
	for f in DirAccess.get_files_at("res://scripts/editor"):
		if f.ends_with(".gd"):
			var code:=FileAccess.get_file_as_string("res://scripts/editor/"+f)
			old+=code.count("SpinBox.new()")+code.count("HSlider.new()")
	check("遅れて開く窓も含め旧部品の作成は0",old==0)
	for field in ed.find_children("*","SpinBox",true,false):
		check("表示部品 "+field.name,field.get_script()==preload("res://scripts/editor/number_slider.gd"))
	await finish("数字のスライダー")
