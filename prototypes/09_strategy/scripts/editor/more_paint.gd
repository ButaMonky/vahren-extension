extends RefCounted

const IDS:=["stamp","heal","smudge","dodge"]
var align:=0
var merged:=true
var terrain:=false
var rate:=0.5
var exposure:=0.1
var band:=1
var burn:=false
var source:=Vector2i(-1,-1)
var aligned:=false
var origin:=Vector2i.ZERO
var offset:=Vector2i.ZERO
var dragging:=false
var previous:=Vector2.ZERO
var remaining:=0.0
var last_cell:=Vector2i.ZERO
var reservoir: Dictionary={}
var options: Dictionary
var layer: Dictionary
var initial: Dictionary
var surface:=PackedInt32Array()
var ground: Array
var stamp:=PackedByteArray()
var stamp_width:=0
var changed:=Rect2i()
var incremental:=true
var low:=0
var high:=0
var from_doc: WeakRef

func controls(ed,box: Container) -> void:
	var id:String=ed._height_ui.selected_id
	for entry in [["大きさ","diameter",1,512,ed.brush_diameter],["ぼかし（%）","hardness",0,100,(1-ed._height_ui._paint.hardness)*100],["不透明度（%）","opacity",0,100,ed._height_ui._paint.opacity*100],["間隔（%）","spacing",1,1000,ed._height_ui._paint.spacing]]:
		var field:SpinBox=ed._spin(entry[2],entry[3],entry[4])
		if entry[1] in ["opacity","hardness"]: field.step=.1; field.value=entry[4]
		ed._height_ui._row(box,entry[0],field)
		var key:String=entry[1]
		field.value_changed.connect(func(v):
			if key=="diameter": ed.set_brush_diameter(int(v))
			elif key=="hardness":ed._height_ui._paint.hardness=1.0-v/100.0
			else: ed._height_ui._paint[key]=v if key=="spacing" else v/100.0)
	if id in ["stamp","heal"]:
		box.add_child(ed.make_note("Ctrl＋クリックで写す元を決めます。"))
		choice(ed,box,"位置合わせ",["なし","あり","固定"],"align")
		toggle(box,"見えている結果から写す","merged")
		if id=="stamp": toggle(box,"地形も写す","terrain")
	elif id=="smudge": percent(ed,box,"割合","rate")
	else:
		toggle(box,"ストローク中の重ね塗り","incremental")
		choice(ed,box,"対象",["低い所","中くらい","高い所"],"band")
		toggle(box,"焼き込み（Ctrlで入れ替え）","burn")
		percent(ed,box,"露光量","exposure")

func choice(ed,box,label: String,names: Array,key: String) -> void:
	var menu:=OptionButton.new()
	for n in names: menu.add_item(n)
	menu.select(get(key))
	ed._height_ui._row(box,label,menu)
	menu.item_selected.connect(func(i): set(key,i))

func toggle(box: Container,title: String,key: String) -> void:
	var b:=CheckButton.new()
	b.text=title
	b.button_pressed=get(key)
	box.add_child(b)
	b.toggled.connect(func(v):set(key,v))

func percent(ed,box,title: String,key: String) -> void:
	var v:SpinBox=ed._spin(0,100,get(key)*100)
	v.step=.1
	v.value=get(key)*100
	ed._height_ui._row(box,title,v)
	v.value_changed.connect(func(n): set(key,n/100.0))

func start(ed,c: Vector2i,id: String,ctrl: bool) -> void:
	if id in ["stamp","heal"]:
		if ctrl: source=c; aligned=false; from_doc=weakref(ed.docs[ed.doc_i]); return
		if source.x<0 or not from_doc or from_doc.get_ref()!=ed.docs[ed.doc_i]: ed._message("Ctrl＋クリックで写す元を指定してください"); return
	if ed.layer_stack.locked(ed): return
	ed.layer_stack.sync_background()
	layer=ed.layer_stack.layers[ed.layer_stack.selected]
	if ed.layer_stack.groups.group_id(layer)!="": return
	initial=layer.duplicate(true)
	surface=ed.map.heights.duplicate()
	ground=ed.map.terrain.duplicate()
	low=surface[0]; high=low
	if id=="dodge":
		for v in surface: low=mini(low,v); high=maxi(high,v)
	if align!=1 or not aligned: offset=source-c; aligned=true
	options=ed._height_ui.paint_options().duplicate()
	options.target=255
	options.tool="brush"
	options.mode="normal"
	stamp_width=ceili(float(options.diameter)*maxf(1,float(options.get("aspect",1))))*2+3
	var zero:=PackedInt32Array()
	zero.resize(stamp_width*stamp_width)
	var engine: Object=ClassDB.instantiate("PaintNative")
	engine.begin(Vector2i(stamp_width,stamp_width),zero,0,PackedFloat32Array(),options)
	engine.dab(Vector2.ONE*(stamp_width/2+0.5))
	stamp=engine.get_height_bytes(Rect2i(0,0,stamp_width,stamp_width))
	dragging=true; previous=Vector2(c); origin=c; last_cell=c; remaining=0
	reservoir.clear()
	changed=Rect2i()
	dab(ed,c,id,ctrl)

func sample(ed,c: Vector2i) -> Array:
	if not ed.map.in_bounds(c):return []
	if merged:return [surface[ed.map.idx(c)],ground[ed.map.idx(c)],1.0]
	var i:int=ed.layer_stack.local_index(initial,c)
	if i<0:return []
	return [initial.heights[i],initial.terrain[i],1.0 if initial.influence.is_empty() else initial.influence[i]]

func dab(ed,center: Vector2i,id: String,ctrl: bool) -> void:
	var cells: Array=[]
	var sum_src:=0.0
	var sum_dst:=0.0
	var total:=0.0
	var area:=Rect2i()
	var src:=source if align==2 else center+offset
	for y in stamp_width:
		for x in stamp_width:
			var strength:=stamp[y*stamp_width+x]/255.0
			if strength<=0:continue
			var delta:=Vector2i(x-stamp_width/2,y-stamp_width/2)
			var c:=center+delta
			var i:int=ed.layer_stack.local_index(layer,c)
			if i<0 or not ed.map.in_bounds(c):continue
			strength*=ed.selection_weight(c)
			if strength<=0:continue
			var value:float=initial.heights[i] if id=="dodge" and not incremental else layer.heights[i]
			var incoming:=sample(ed,src+delta) if id in ["stamp","heal"] else []
			if id in ["stamp","heal"] and incoming.is_empty():continue
			if id=="heal": sum_src+=incoming[0]*strength; sum_dst+=value*strength; total+=strength
			cells.append([c,i,delta,strength,incoming,value])
	for entry in cells:
		var c:Vector2i=entry[0]
		var i:int=entry[1]
		var delta:Vector2i=entry[2]
		var weight:float=entry[3]
		var incoming:Array=entry[4]
		var old:float=entry[5]
		var next:=old
		var coverage:=1.0
		match id:
			"stamp","heal":
				next=incoming[0]+((sum_dst-sum_src)/maxf(total,0.0001) if id=="heal" else 0.0)
				coverage=incoming[2]
				if id=="stamp" and terrain and weight>=0.5: layer.terrain[i]=incoming[1]; layer.has_terrain=true
			"smudge":
				next=reservoir.get(delta,old)
				reservoir[delta]=lerpf(old,next,rate)
				weight*=rate
			"dodge":
				var range_id:=mini(2,floori(3.0*(surface[ed.map.idx(c)]-low)/maxi(1,high-low+1)))
				if band!=range_id:continue
				next+=255*exposure*(-1 if burn!=ctrl else 1)
		layer.heights[i]=clampf(lerpf(old,next,weight),0,255)
		if not layer.influence.is_empty():layer.influence[i]=lerpf(layer.influence[i],coverage,weight)
		area=area.merge(Rect2i(c,Vector2i.ONE)) if area.has_area() else Rect2i(c,Vector2i.ONE)
	if area.has_area():
		ed.layer_stack.compose(ed,area,terrain)
		changed=changed.merge(area) if changed.has_area() else area
	last_cell=center

func motion(ed,p: Vector2,id: String,ctrl: bool) -> void:
	var length:=previous.distance_to(p)
	if length<=0:return
	var step:=maxf(0.01,options.diameter*options.spacing/100.0)
	var d:=step-remaining
	while d<=length:
		var c:=Vector2i(previous.lerp(p,d/length).round())
		if c!=last_cell:dab(ed,c,id,ctrl)
		d+=step
	remaining=fposmod(remaining+length,step)
	previous=p

func pointer(ed,event: InputEvent) -> bool:
	if not event is InputEventMouse:return false
	var world:Vector2=ed.get_canvas_transform().affine_inverse()*event.position
	var c:Vector2i=ed.ground_cell_at(world)
	var id:String=ed._height_ui.selected_id
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and ed.map.in_bounds(c):start(ed,c,id,event.ctrl_pressed)
		elif dragging:finish(ed,id)
		return true
	if dragging and event is InputEventMouseMotion:
		if ed.map.in_bounds(c):motion(ed,Vector2(c),id,event.ctrl_pressed)
		return true
	return false

func finish(ed,id: String) -> void:
	dragging=false
	if changed.has_area():
		var r:=Rect2i(changed.position-Vector2i(layer.offset),changed.size)
		var s=ed.layer_stack
		s.record_patch(ed,layer,r,s.snapshot_rect(initial,r),s.snapshot_rect(layer,r),ed._height_ui.Catalog.NAMES[id])
	initial={}; layer={}; surface=PackedInt32Array(); ground=[]
