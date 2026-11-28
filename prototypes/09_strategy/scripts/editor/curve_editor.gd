extends VBoxContainer
signal changed
var curve := preload("repeat_curve.gd").new()
var histogram := PackedInt32Array()
var readout:=Label.new()
var canvas:=Control.new()
var precision:=preload("curve_precision.gd").new()
var selected:=-1
var drag_part:=0
var dragging:=false
var repeat_controls:=HBoxContainer.new()
var preset_path:="user://height-curve.json"
var height_waves:=false

func _ready() -> void:
	canvas.custom_minimum_size=Vector2(256,144)
	canvas.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(canvas)
	canvas.draw.connect(_draw_chart)
	canvas.gui_input.connect(_input_chart)
	add_child(readout)
	var bar:=HBoxContainer.new()
	add_child(bar)
	var choices:=OptionButton.new()
	for name_text in ["直線","ゆるやか","急","S字","階段4段"]: choices.add_item(name_text)
	if height_waves:
		for name_text in ["ベジェ","サイン波","コサイン波","三角波"]: choices.add_item(name_text)
		choices.tooltip_text="縦断の形。波の振れ幅は上下16から始め、点を動かして調整できます。"
		choices.select(-1)
		choices.text="縦断の形を選ぶ"
	bar.add_child(choices)
	choices.item_selected.connect(func(i):
		if height_waves and (i==0 or i>=5):
			curve.set_height_shape(choices.get_item_text(i),precision.relative)
		else: curve.preset(i)
		selected=-1
		update_curve())
	for writing in [true,false]:
		var b:=Button.new()
		b.text="曲線を保存" if writing else "曲線を開く"
		bar.add_child(b)
		b.pressed.connect(func():
			if writing:
				var file:=FileAccess.open(preset_path,FileAccess.WRITE)
				if file: file.store_string(JSON.stringify(curve.to_dict()))
			elif FileAccess.file_exists(preset_path):
				var data=JSON.parse_string(FileAccess.get_file_as_string(preset_path))
				if data is Dictionary and curve.from_dict(data): update_curve())
	var repeat_button:=CheckButton.new()
	repeat_button.text="くり返し";bar.add_child(repeat_button)
	add_child(repeat_controls);repeat_controls.visible=false
	repeat_button.toggled.connect(func(v):repeat_controls.visible=v)
	var count:=preload("number_slider.gd").new();count.prefix="回数";count.min_value=1;count.max_value=256;count.value=curve.cycles;repeat_controls.add_child(count)
	var span:=preload("number_slider.gd").new();span.prefix="長さ";span.suffix="マス";span.max_value=4096;span.step=.1;span.value=curve.length_cells;span.tooltip_text="0 は回数指定";repeat_controls.add_child(span)
	var mirrors:=CheckButton.new();mirrors.text="鏡映し";mirrors.button_pressed=curve.mirror;repeat_controls.add_child(mirrors)
	var stack:=CheckButton.new();stack.text="終点から続ける";stack.button_pressed=curve.accumulate;repeat_controls.add_child(stack)
	count.value_changed.connect(func(v):curve.cycles=int(v);update_curve())
	span.value_changed.connect(func(v):curve.length_cells=v;update_curve())
	mirrors.toggled.connect(func(v):curve.mirror=v;update_curve())
	stack.toggled.connect(func(v):curve.accumulate=v;update_curve())
	var expand:=Button.new();expand.text="くり返しを広げる";repeat_controls.add_child(expand)
	expand.pressed.connect(func():curve.expand_repeats();count.set_value_no_signal(1);span.set_value_no_signal(0);mirrors.set_pressed_no_signal(false);stack.set_pressed_no_signal(false);selected=-1;update_curve())
	precision.setup(self)
	_coord(0)

func update_curve() -> void:
	canvas.queue_redraw()
	changed.emit()

func _coord(x: float) -> void:
	readout.text="%.3f → %.3f"%[x,curve.sample(x)]

func _pos(v: Vector2) -> Vector2:
	return Vector2(v.x,1-v.y)*canvas.size

func _draw_chart() -> void:
	var s:=canvas.size
	canvas.draw_rect(Rect2(Vector2.ZERO,s),Color("#232936"))
	if not histogram.is_empty():
		var peak:=1
		for count in histogram: peak=maxi(peak,count)
		for i in histogram.size():
			var h:=s.y*histogram[i]/peak
			canvas.draw_rect(Rect2(i*s.x/histogram.size(),s.y-h,s.x/histogram.size()+0.5,h),Color("#546478"))
	for i in range(1,4):
		canvas.draw_line(Vector2(s.x*i/4,0),Vector2(s.x*i/4,s.y),Color.DIM_GRAY)
		canvas.draw_line(Vector2(0,s.y*i/4),Vector2(s.x,s.y*i/4),Color.DIM_GRAY)
	var path:=PackedVector2Array()
	for i in 129: path.append(_pos(Vector2(i/128.0,curve.sample(i/128.0))))
	canvas.draw_polyline(path,Color.WHITE,2,true)
	if curve.periods()!=1:
		var base:=PackedVector2Array()
		for i in 129:base.append(_pos(Vector2(i/128.,curve.unit_sample(i/128.))))
		canvas.draw_polyline(base,Color.SKY_BLUE,1)
	if selected>=0 and selected<curve.nodes.size():
		for side in [-1,1]:
			if selected+side<0 or selected+side>=curve.nodes.size():continue
			var grip:=_pos(curve.control(selected,side))
			canvas.draw_line(_pos(curve.nodes[selected]),grip,Color.GOLD)
			canvas.draw_circle(grip,4,Color.GOLD)
	for i in [0,curve.nodes.size()-1]:
		if i==selected or curve.nodes.size()<2:continue
		var end:=_pos(curve.control(i,1 if i==0 else -1))
		canvas.draw_line(_pos(curve.nodes[i]),end,Color.GOLD);canvas.draw_circle(end,4,Color.GOLD)
	for p in curve.nodes: canvas.draw_circle(_pos(p),4,Color.SKY_BLUE)

func _input_chart(ev: InputEvent) -> void:
	if ev is InputEventKey:
		if precision.key(ev):canvas.accept_event()
		return
	if not(ev is InputEventMouseButton or ev is InputEventMouseMotion): return
	var uv: Vector2=(ev.position/canvas.size).clamp(Vector2.ZERO,Vector2.ONE)
	uv.y=1-uv.y
	uv=precision.adjust(uv,ev)
	_coord(uv.x)
	var pts:=curve.nodes.duplicate()
	var flags:=curve.smooth.duplicate()
	if ev is InputEventMouseButton:
		if not ev.pressed:
			dragging=false
			return
		dragging=ev.button_index==MOUSE_BUTTON_LEFT
		drag_part=0
		if dragging and selected>=0 and selected<pts.size():
			for side in [-1,1]:
				if selected+side>=0 and selected+side<pts.size() and _pos(curve.control(selected,side)).distance_to(ev.position)<7:
					drag_part=side;return
		if dragging and pts.size()>1:
			for i in [0,pts.size()-1]:
				var side:=1 if i==0 else -1
				if _pos(curve.control(i,side)).distance_to(ev.position)<7:selected=i;drag_part=side;return
		selected=-1
		for i in pts.size():
			if _pos(pts[i]).distance_to(ev.position)<9:
				selected=i
				break
		if ev.button_index==MOUSE_BUTTON_RIGHT:
			if selected>0 and selected<pts.size()-1:
				pts.remove_at(selected)
				flags.remove_at(selected)
			selected=-1
		elif ev.button_index==MOUSE_BUTTON_LEFT:
			if selected>=0 and ev.double_click: flags[selected]=1-flags[selected];curve.handles.erase(selected)
			elif selected<0 and uv.x>0 and uv.x<1:
				selected=0
				while pts[selected].x<uv.x: selected+=1
				pts.insert(selected,uv)
				flags.insert(selected,1)
	elif selected>=0 and dragging:
		if drag_part!=0:
			curve.set_control(selected,drag_part,uv);update_curve();return
		if selected==0 or selected==pts.size()-1: uv.x=pts[selected].x
		else: uv.x=clampf(uv.x,pts[selected-1].x+0.000001,pts[selected+1].x-0.000001)
		pts[selected]=uv
	else: return
	if curve.configure(pts,flags): update_curve()
