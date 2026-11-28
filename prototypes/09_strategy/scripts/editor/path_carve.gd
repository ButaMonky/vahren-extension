extends "height_adjust.gd"

var ground:=PackedInt32Array()
var width:=0
var terrain_ids: Array=[]
var target_index:=0

static func show_for(editor) -> void:
	if editor.path_tool.active().is_empty() or editor.layer_stack.locked(editor): return
	var d=load("res://scripts/editor/path_carve.gd").new()
	editor.add_child(d)
	d.ground=editor.map.heights.duplicate()
	d.width=editor.map.width
	d.setup(editor,"パスに沿って彫る",{"new":true,"road":true},false)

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
	chart.curve.configure(points,flags)
	chart.update_curve()
	schedule()

func build() -> void:
	var profiles:=choice("断面",["U 字","V 字","平ら（道）","台形"],"profile")
	profiles.item_selected.connect(preset)
	preset(0)
	chart.changed.connect(schedule)
	spin("幅（マス）","width",6,1,128)
	spin("深さ／高さ","depth",-8,-255,255)
	spin("縁をなじませる幅","soft",1,0,64)
	var height_mode:=choice("高さの決め方",["地面に沿う","平らにならす","下流へ下げる"],"mode")
	var drop:=spin("下がる量の最小値","drop",1,1,255)
	drop.get_parent().hide()
	height_mode.item_selected.connect(func(i): drop.get_parent().visible=i==2)
	toggle("道の段差をなめらかにする","road")
	toggle("地形も塗る","paint")
	terrain_ids=ed.terrain_ids()
	var selector:=choice("地形",terrain_ids,"terrain")
	var terrain_width:=spin("地形を塗る幅","terrain_width",2,1,128)
	var paint:CheckButton=panel.get_child(selector.get_parent().get_index()-1)
	selector.get_parent().hide()
	terrain_width.get_parent().hide()
	paint.toggled.connect(func(v): selector.get_parent().visible=v; terrain_width.get_parent().visible=v)
	toggle("新しいレイヤーに作る","new")

func level_at(p: Vector2) -> int:
	var c:=Vector2i(p.floor()).clamp(Vector2i.ZERO,Vector2i(width-1,ground.size()/width-1))
	return ground[c.y*width+c.x]

func refresh() -> void:
	queued=false
	if not active: return
	var s=ed.layer_stack
	var fresh:=bool(opts.get("new",true))
	result=s.sheet("川" if opts.get("depth",-8)<0 else "土手",Vector2i(width,ground.size()/width)) if fresh else source[index].duplicate(true)
	var radius:=float(opts.get("width",6))*0.5
	var soft:=float(opts.get("soft",1))
	var closest:Dictionary={}
	for line in ed.path_tool.active().get("lines",[]):
		var curve:=preload("path_model.gd").curve(line)
		var length:=curve.get_baked_length()
		if length<0.01: continue
		var first:=level_at(curve.sample_baked(0))
		var final:=level_at(curve.sample_baked(length))
		var last_height:=float(first)
		var samples:=maxi(1,ceili(length*2))
		for j in range(samples+1):
			var t:=float(j)/samples
			var pos:=curve.sample_baked(length*t)
			var h:=float(level_at(pos))
			var mode:=int(opts.get("mode",0))
			if mode==1: h=lerpf(first,final,t)
			if mode==2: h=minf(last_height,lerpf(first,mini(final,first-int(opts.get("drop",1))),t))
			if opts.get("road",true) and j>0:
				var limit:=float(ed.map.movement_limits("foot").x)*length/samples
				h=clampf(h,last_height-limit,last_height+limit)
			last_height=h
			var reach:=ceili(radius+soft)
			for y in range(floori(pos.y)-reach,floori(pos.y)+reach+1):
				for x in range(floori(pos.x)-reach,floori(pos.x)+reach+1):
					var c:=Vector2i(x,y)
					var k:int=s.local_index(result,c)
					if k<0 or not ed.map.in_bounds(c): continue
					var distance:=pos.distance_to(Vector2(c)+Vector2.ONE*0.5)
					if distance>radius+soft or distance>=float(closest.get(c,INF)): continue
					closest[c]=distance
					var weight:float=ed.selection_weight(c)
					if weight<=0: continue
					var factor:float=chart.curve.sample(clampf(distance/radius,0,1))
					if soft>0: weight*=1-smoothstep(radius,radius+soft,distance)
					var base:float=ground[c.y*width+c.x] if fresh else source[index].heights[k]
					var desired:=clampf(h+float(opts.get("depth",-8))*factor,0,255)
					result.heights[k]=desired if fresh else lerpf(base,desired,weight)
					if not result.influence.is_empty():
						var initial:float=0 if fresh else source[index].influence[k]
						result.influence[k]=lerpf(initial,1,weight)
					if opts.get("paint",false) and distance<=float(opts.get("terrain_width",2))*0.5 and weight>=0.5:
						result.terrain[k]=terrain_ids[int(opts.get("terrain",0))]
						result.has_terrain=true
	var items:=source.duplicate()
	target_index=index+1 if fresh else index
	if fresh: items.insert(target_index,result)
	else: items[index]=result
	s._structure(ed,items,target_index,s.area(result))

func finish(apply: bool) -> void:
	if not active:return
	if apply and (queued or result.is_empty()): refresh()
	active=false
	var s=ed.layer_stack
	var items: Array[Dictionary]=s.layers.duplicate()
	var r:Rect2i=s.area(source[0])
	s._structure(ed,source,index,r)
	if apply:s.structure_edit(ed,items,target_index,r,action)
	queue_free()
