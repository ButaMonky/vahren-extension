extends "height_adjust.gd"

var ground:=PackedInt32Array()
var width:=0
var terrain_ids: Array=[]
var target_index:=0
var longitudinal=preload("curve_editor.gd").new()
var station_label:=Label.new()
var height_controls:=VBoxContainer.new()
var edited_profiles:Dictionary={}
var footprint_key:Array=[]
# 各セルに、中心線までの距離と、その距離を与えた測点番号を保存する。
var nearest_station:Dictionary[Vector2i,Vector2]={}
var stations:=PackedVector2Array()

func selected_line() -> Dictionary:
	var lines:Array=ed.path_tool.active().get("lines",[])
	return {} if lines.is_empty() else lines[clampi(ed.path_tool.line_index,0,lines.size()-1)]

func load_profile() -> void:
	var line:=selected_line()
	if line.is_empty():return
	var relative:bool=opts.get("relative",false)
	var key:="relative_height" if relative else "absolute_height"
	longitudinal.precision.relative=relative
	longitudinal.curve=preload("path_model.gd").profile(line,level_at,relative)
	if edited_profiles.has(key):longitudinal.curve.from_dict(edited_profiles[key])
	station_label.text="始点 0 ～ 終点 %.1f マス　高さ %s"%[preload("path_model.gd").curve(line).get_baked_length(),"−255 ～ +255" if relative else "0 ～ 255"]
	longitudinal.update_curve()


static func show_for(editor,height_mode:=false) -> void:
	if editor.path_tool.active().is_empty() or editor.layer_stack.locked(editor): return
	var d=load("res://scripts/editor/path_carve.gd").new()
	editor.add_child(d)
	d.ground=editor.map.heights.duplicate()
	d.width=editor.map.width
	d.setup(editor,"パスで高さを決める" if height_mode else "パスに沿って彫る",{"new":true,"road":not height_mode,"mode":3 if height_mode else 0},false)
	if height_mode:
		editor.set_bottom_panel(editor._section)
		editor._section._choose_mode("path")
		d.fit_height_form()
		editor.get_window().size_changed.connect(d.fit_height_form)


func choice(caption: String,names: Array,key: String) -> OptionButton:
	var row:=HBoxContainer.new()
	panel.add_child(row)
	row.add_child(ed.make_label(caption))
	var menu:=OptionButton.new()
	for item in names: menu.add_item(item)
	row.add_child(menu)
	menu.item_selected.connect(func(i): opts[key]=i; schedule())
	return menu

func preset(i: int) -> void:
	var shapes: Array=[
		[Vector2(0,1),Vector2(0.6,0.85),Vector2(1,0)],
		[Vector2(0,1),Vector2(1,0)],
		[Vector2(0,1),Vector2(0.999,1),Vector2(1,0)],
		[Vector2(0,1),Vector2(0.6,1),Vector2(1,0)]]
	var points:=PackedVector2Array(shapes[i])
	var flags:=PackedByteArray()
	flags.resize(points.size())
	if action=="パスで高さを決める":
		chart.curve.handles.clear()
		if i==2:
			# 路面の内側は一定。縁には水平な取っ手のベジェを使い、あとから自由に編集できる。
			points=PackedVector2Array([Vector2(0,1),Vector2(1,0)])
			flags=PackedByteArray([1,1])
	chart.curve.configure(points,flags)
	if action=="パスで高さを決める" and i==2:
		chart.curve.set_control(0,1,Vector2(1.0/3.0,1))
		chart.curve.set_control(1,-1,Vector2(2.0/3.0,0))
	chart.update_curve()
	schedule()

func build() -> void:
	if action=="パスで高さを決める":height_form();return
	var profiles:=choice("断面",["U 字","V 字","平ら（道）","台形"],"profile")
	profiles.item_selected.connect(preset)
	preset(0)
	chart.changed.connect(schedule)
	spin("幅（マス）","width",6,1,128)
	spin("深さ／高さ","depth",-8,-255,255)
	spin("縁をなじませる幅","soft",1,0,64,0.1)
	var height_mode:=choice("高さの決め方",["地面に沿う","平らにならす","下流へ下げる","曲線で決める（縦断）"],"mode")
	var drop:=spin("下がる量の最小値","drop",1,1,255)
	drop.get_parent().hide()
	panel.add_child(height_controls)
	build_longitudinal()
	height_controls.hide()
	height_mode.item_selected.connect(func(i):
		drop.get_parent().visible=i==2
		height_controls.visible=i==3
		if i==3:load_profile())
	if opts.get("mode",0)==3:
		height_mode.select(3);height_controls.show();load_profile()
	toggle("道の段差をなめらかにする","road")
	build_terrain()
	toggle("新しいレイヤーに作る","new")

func build_longitudinal() -> void:
	height_controls.add_child(station_label)
	height_controls.add_child(longitudinal)
	var relative:=OptionButton.new()
	relative.add_item("絶対");relative.add_item("相対")
	height_controls.add_child(relative)
	relative.item_selected.connect(func(i):opts.relative=bool(i);load_profile();schedule())
	longitudinal.changed.connect(func():
		edited_profiles["relative_height" if opts.get("relative",false) else "absolute_height"]=longitudinal.curve.to_dict()
		schedule())
	var align:=Button.new()
	align.text="パスの点の位置に曲線の点を合わせる"
	height_controls.add_child(align)
	align.pressed.connect(func():
		var line:=selected_line()
		for i in line.get("nodes",[]).size():
			var t:=preload("path_model.gd").station(line,i)
			preload("path_model.gd").profile_point(longitudinal.curve,t,longitudinal.curve.sample(t))
		longitudinal.update_curve())

func build_terrain() -> void:
	toggle("地形も塗る","paint")
	terrain_ids=ed.terrain_ids()
	var selector:=choice("地形",terrain_ids,"terrain")
	var terrain_width:=spin("地形を塗る幅","terrain_width",2,1,128)
	var paint:CheckButton=panel.get_child(selector.get_parent().get_index()-1)
	selector.get_parent().hide()
	terrain_width.get_parent().hide()
	paint.toggled.connect(func(v): selector.get_parent().visible=v; terrain_width.get_parent().visible=v)

func heading(text:String) -> void:
	var label:=Label.new();label.text=text;label.add_theme_font_size_override("font_size",18)
	panel.add_child(label)

# 縦断は画面の下部に置き、上に地図の下見を残す。
func fit_height_form() -> void:
	if not visible: return
	var parent_window:Window=ed.get_window()
	var available:=Vector2i(parent_window.get_visible_rect().size) if is_embedded() else parent_window.size
	var margin:=Vector2i(10,12)
	size=Vector2i(maxi(1,available.x-2*margin.x), mini(420,maxi(1,roundi(available.y*0.46))))
	position=Vector2i(margin.x,available.y-size.y-margin.y)
	if not is_embedded(): position+=parent_window.position

func height_form() -> void:
	var outer:=panel
	outer.remove_child(chart)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical=Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var columns:=HBoxContainer.new()
	columns.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",18)
	scroll.add_child(columns)
	panel=VBoxContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	columns.add_child(panel)
	heading("中心の高さ（縦断）")
	longitudinal.height_waves=true
	panel.add_child(height_controls)
	build_longitudinal()
	load_profile()
	panel=VBoxContainer.new()
	columns.add_child(panel)
	heading("断面の形")
	var profiles:=choice("形",["U 字","V 字","平ら（道）","台形"],"profile")
	profiles.item_selected.connect(preset)
	heading("幅とぼかし")
	spin("中心から左右の幅（マス）","width",6,1,128)
	spin("左右の縁のぼかし（マス）","soft",1,0,64,.1)
	toggle("新しいレイヤーに作る","new")
	var edit_shape:=CheckButton.new()
	edit_shape.text="断面の曲線を編集"
	panel.add_child(edit_shape)
	panel.add_child(chart)
	chart.hide()
	edit_shape.toggled.connect(chart.set_visible)
	preset(0)
	chart.changed.connect(schedule)
	panel=outer
	ed.path_tool.profile_window=self

func level_at(p: Vector2) -> int:
	var c:=Vector2i(p.floor()).clamp(Vector2i.ZERO,Vector2i(width-1,ground.size()/width-1))
	return ground[c.y*width+c.x]

func refresh() -> void:
	queued=false
	if not active: return
	var s=ed.layer_stack
	var fresh:=bool(opts.get("new",true))
	var height_only := action=="パスで高さを決める"
	var flat_road := height_only and int(opts.get("profile",0))==2
	var layer_name := "川" if opts.get("depth",-8)<0 else "土手"
	if flat_road: layer_name="道"
	var next_index:=index+1 if fresh else index
	var same_slot:bool=height_only and target_index==next_index and target_index<s.layers.size() and is_same(s.layers[target_index],result)
	result=s.sheet(layer_name,Vector2i(width,ground.size()/width)) if fresh else source[index].duplicate(true)
	if height_only:
		preview_profile(fresh)
	else:
		preview_carve(fresh)
	var items:=source.duplicate()
	target_index=next_index
	if fresh: items.insert(target_index,result)
	else: items[index]=result
	s._structure(ed,items,target_index,s.area(result),not height_only,same_slot)
	if same_slot:s.layer_preview.emit(result)

# 同じ道筋と幅なら、縦断や縁のぼかしを変えても各マスに最も近い測点は変わらない。
func cache_stations(line:Dictionary,extent:float,bounds:Rect2i) -> void:
	var key:=[line.nodes,line.closed,line.get("pattern",{}),extent,bounds]
	if key==footprint_key:return
	footprint_key=key.duplicate(true)
	nearest_station.clear()
	stations.clear()
	var curve:=preload("path_model.gd").curve(line)
	var length:=curve.get_baked_length()
	if length<0.01:return
	var samples:=maxi(1,ceili(length*2))
	var reach:=ceili(extent)
	for j in range(samples+1):
		var pos:=curve.sample_baked(length*(float(j)/samples))
		stations.append(pos)
		var start:=Vector2i(pos.floor())-Vector2i(reach,reach)
		var area:=Rect2i(start,Vector2i.ONE*(2*reach+1)).intersection(bounds)
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var cell:=Vector2i(x,y)
				var distance:=pos.distance_to(Vector2(cell)+Vector2.ONE*0.5)
				if distance<=extent and distance<nearest_station.get(cell,Vector2(INF,0)).x:
					nearest_station[cell]=Vector2(distance,j)

func preview_profile(fresh:bool) -> void:
	var line:=selected_line()
	if line.is_empty():return
	var extent:=float(opts.get("width",6))
	var bounds:=Rect2i(result.offset,result.size).intersection(Rect2i(0,0,width,ground.size()/width))
	cache_stations(line,extent,bounds)
	var heights:=PackedFloat64Array()
	heights.resize(stations.size())
	var relative:=bool(opts.get("relative",false))
	for j in stations.size():
		var v:float=longitudinal.curve.sample(float(j)/(stations.size()-1))
		heights[j]=clampf(level_at(stations[j])+v*510-255 if relative else v*255,0,255)
	var feather:=minf(extent,float(opts.get("soft",1)))
	for cell in nearest_station:
		var weight:float=ed.selection_weight(cell)
		if weight<=0:continue
		var hit:=nearest_station[cell]
		if feather>0:
			weight*=chart.curve.sample(clampf((hit.x-extent+feather)/feather,0,1))
		var k:int=ed.layer_stack.local_index(result,cell)
		var desired:=heights[int(hit.y)]
		result.heights[k]=desired if fresh else lerpf(source[index].heights[k],desired,weight)
		if not result.influence.is_empty() and result.terrain[k]=="":
			var initial:float=0 if fresh else source[index].influence[k]
			result.influence[k]=lerpf(initial,1,weight)

func preview_carve(fresh:bool) -> void:
	var s=ed.layer_stack
	var radius:=float(opts.get("width",6))*0.5
	var soft:=float(opts.get("soft",1))
	var closest:Dictionary={}
	var current:=selected_line()
	var lines:Array=ed.path_tool.active().get("lines",[])
	for line in lines:
		var curve:=preload("path_model.gd").curve(line)
		var length:=curve.get_baked_length()
		if length<0.01: continue
		var first:=level_at(curve.sample_baked(0))
		var final:=level_at(curve.sample_baked(length))
		var last_height:=float(first)
		var relative:bool=opts.get("relative",false)
		var profile_curve=longitudinal.curve if is_same(line,current) else preload("path_model.gd").profile(line,level_at,relative)
		var samples:=maxi(1,ceili(length*2))
		for j in range(samples+1):
			var t:=float(j)/samples
			var pos:=curve.sample_baked(length*t)
			var h:=float(level_at(pos))
			var mode:=int(opts.get("mode",0))
			if mode==1: h=lerpf(first,final,t)
			if mode==2: h=minf(last_height,lerpf(first,mini(final,first-int(opts.get("drop",1))),t))
			if mode==3:
				var v:float=profile_curve.sample(t)
				h=h+v*510-255 if relative else v*255
			if opts.get("road",true) and j>0:
				var limit:=float(ed.map.movement_limits("foot").x)*length/samples
				h=clampf(h,last_height-limit,last_height+limit)
			last_height=h
			var extent:=float(opts.get("width",6)) if mode==3 else radius+soft
			var reach:=ceili(radius+soft)
			for y in range(floori(pos.y)-reach,floori(pos.y)+reach+1):
				for x in range(floori(pos.x)-reach,floori(pos.x)+reach+1):
					var c:=Vector2i(x,y)
					var k:int=s.local_index(result,c)
					if k<0 or not ed.map.in_bounds(c): continue
					var distance:=pos.distance_to(Vector2(c)+Vector2.ONE*0.5)
					if distance>extent or distance>=float(closest.get(c,INF)): continue
					closest[c]=distance
					var weight:float=ed.selection_weight(c)
					if weight<=0: continue
					var desired:=h
					if mode==3:
						var feather:=minf(extent,soft)
						if feather>0:
							var edge:=clampf((distance-extent+feather)/feather,0,1)
							weight*=chart.curve.sample(edge)
					else:
						desired+=float(opts.get("depth",-8))*chart.curve.sample(clampf(distance/radius,0,1))
						if soft>0: weight*=1-smoothstep(radius,radius+soft,distance)
					desired=clampf(desired,0,255)
					var base:float=ground[c.y*width+c.x] if fresh else source[index].heights[k]
					result.heights[k]=desired if fresh else lerpf(base,desired,weight)
					if not result.influence.is_empty():
						var initial:float=0 if fresh else source[index].influence[k]
						result.influence[k]=lerpf(initial,1,weight)
					if opts.get("paint",false) and distance<=float(opts.get("terrain_width",2))*0.5 and weight>=0.5:
						result.terrain[k]=terrain_ids[int(opts.get("terrain",0))]
						result.has_terrain=true

func finish(apply: bool) -> void:
	if not active:return
	if apply and (queued or result.is_empty()): refresh()
	active=false
	var s=ed.layer_stack
	var items: Array[Dictionary]=s.layers.duplicate()
	var r:Rect2i=s.area(source[0])
	s._structure(ed,source,index,r)
	if apply and opts.get("mode",0)==3:
		var line:=selected_line()
		if not line.is_empty():
			var old:Array=ed.path_tool.paths().duplicate(true)
			line.merge(edited_profiles,true)
			ed.path_tool.finish(old)
	if apply:s.structure_edit(ed,items,target_index,r,action)
	queue_free()
