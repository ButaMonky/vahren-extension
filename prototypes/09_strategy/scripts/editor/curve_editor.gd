extends VBoxContainer
signal changed
var curve := preload("../common/curve01.gd").new()
var histogram := PackedInt32Array()
var readout:=Label.new()
var canvas:=Control.new()
var selected:=-1
var preset_path:="user://height-curve.json"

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
	bar.add_child(choices)
	choices.item_selected.connect(func(i): curve.preset(i); update_curve())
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
	for p in curve.nodes: canvas.draw_circle(_pos(p),4,Color.SKY_BLUE)

func _input_chart(ev: InputEvent) -> void:
	if not(ev is InputEventMouseButton or ev is InputEventMouseMotion): return
	var uv: Vector2=(ev.position/canvas.size).clamp(Vector2.ZERO,Vector2.ONE)
	uv.y=1-uv.y
	_coord(uv.x)
	var pts:=curve.nodes.duplicate()
	var flags:=curve.smooth.duplicate()
	if ev is InputEventMouseButton:
		if not ev.pressed:
			selected=-1
			return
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
			if selected>=0 and ev.double_click: flags[selected]=1-flags[selected]
			elif selected<0 and uv.x>0 and uv.x<1:
				selected=0
				while pts[selected].x<uv.x: selected+=1
				pts.insert(selected,uv)
				flags.insert(selected,1)
	elif selected>=0:
		if selected==0 or selected==pts.size()-1: uv.x=pts[selected].x
		else: uv.x=clampf(uv.x,pts[selected-1].x+0.000001,pts[selected+1].x-0.000001)
		pts[selected]=uv
	else: return
	if curve.configure(pts,flags): update_curve()
