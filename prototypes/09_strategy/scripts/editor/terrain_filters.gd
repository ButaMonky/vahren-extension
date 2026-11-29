extends "height_adjust.gd"
const NAMES:=["ガウスぼかし","選択的ガウスぼかし","中央値","アンシャープマスク","ノイズを加える","段差の検出","水の浸食","熱の浸食"]
const CATEGORIES:={"ぼかし各種":[0,1,2],"シャープ":[3],"エッジ強調":[5],"ノイズ":[4],"地形":[6,7]}
var id:=0
var progress:ProgressBar
var steps:=0
var running:=false
var final_result:=false
var edge_mask:EditorSelectionMask
var dest:=0

static func submenu(editor,label: String) -> void:
	var p:=PopupMenu.new()
	editor._ui.add_child(p)
	for i in CATEGORIES[label]:p.add_item(NAMES[i],i)
	p.id_pressed.connect(func(i):show_filter(editor,NAMES[i]))
	p.popup_hide.connect(p.queue_free)
	p.position=DisplayServer.mouse_get_position()
	p.popup()

static func show_filter(editor,label: String,options: Dictionary={},immediate:=false) -> void:
	if editor.doc_i<0 or editor.layer_stack.locked(editor):return
	var d=load("res://scripts/editor/terrain_filters.gd").new()
	editor.add_child(d)
	d.id=NAMES.find(label)
	d.setup(editor,label,options,immediate)

func ensure_progress() -> void:
	if progress==null:
		progress=ProgressBar.new()
		panel.add_child(progress)

func build() -> void:
	chart.hide()
	if id in [0,1,2,3,6]:spin("半径","radius",1,1,8 if id==6 else 24,0.1 if id<4 else 1.0)
	if id in [1,3,5,7]:spin("崩れる差" if id==7 else "差のしきい値","threshold",6,0,255)
	if id in [3,4]:spin("量","amount",1,0,4 if id==3 else 255,0.1)
	if id in [4,6]:spin("種","seed",1,0,2147483647)
	if id==5:toggle("選択範囲を作る","selection")
	if id==6:
		spin("雨粒の数","drops",50000,1,1000000)
		for pair in [["削る強さ","erosion",0.25],["積もる強さ","deposition",0.25],["蒸発","evaporation",0.06],["慣性","inertia",0.25]]:spin(pair[0],pair[1],pair[2],0,1,0.01)
	if id==7:spin("回数","steps",64,1,512)
	if id>=6:
		toggle("選んでいるレイヤーにかける（オフで加算レイヤー）","current")
		ensure_progress()
	button("プリセットを保存",save_preset)
	button("プリセットを開く",read_preset)

func save_preset() -> void:
	var f:=FileAccess.open("user://height-filter-%d.json"%id,FileAccess.WRITE)
	if f:f.store_string(JSON.stringify(opts))

func read_preset() -> void:
	var file:="user://height-filter-%d.json"%id
	if not FileAccess.file_exists(file):return
	var saved=JSON.parse_string(FileAccess.get_file_as_string(file))
	if saved is Dictionary:
		var editor=ed
		var kind:=action
		finish(false)
		show_filter(editor,kind,saved)

func apply_values(values: PackedFloat32Array) -> void:
	var s=ed.layer_stack
	var l:Dictionary=source[index]
	var new_layer:bool=id==5 or (id>=6 and not opts.get("current",false))
	result=s.sheet(action,l.size) if new_layer else l.duplicate(true)
	result.offset=l.offset
	if id>=6 and new_layer: result.mode="add"
	edge_mask=EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height)) if id==5 else null
	for i in values.size():
		var p:Vector2i=l.offset+Vector2i(i%l.size.x,i/l.size.x)
		var weight:float=ed.selection_weight(p)
		if not ed.map.in_bounds(p):weight=0
		if not l.influence.is_empty():weight*=l.influence[i]
		if id==5:
			result.heights[i]=l.heights[i]
			result.influence[i]=values[i]*weight
			edge_mask.set_value(p,result.influence[i])
		elif new_layer:
			result.heights[i]=ed.map.sea+values[i]-l.heights[i]
			result.influence[i]=weight
		else: result.heights[i]=lerpf(l.heights[i],values[i],weight)
	var items:=source.duplicate()
	dest=index+1 if new_layer else index
	if new_layer:items.insert(dest,result)
	else:items[index]=result
	s._structure(ed,items,dest,s.area(result))

func refresh() -> void:
	queued=false
	if not active or running:return
	var l:Dictionary=source[index]
	var count:=mini(500,int(opts.get("drops",50000))) if id==6 else mini(6,int(opts.get("steps",64)))
	var engine=ed.layer_stack.compositor()
	var radius:=float(opts.get("radius",1))
	var lower:=opts.duplicate()
	lower.radius=floori(radius)
	var values:PackedFloat32Array=engine.filter_heights(id,l.size,l.heights,lower,0,count)
	if id<4 and radius>lower.radius:
		var upper:=opts.duplicate()
		upper.radius=ceili(radius)
		var next:PackedFloat32Array=engine.filter_heights(id,l.size,l.heights,upper,0,count)
		for i in values.size(): values[i]=lerpf(values[i],next[i],radius-lower.radius)
	apply_values(values)

func finish(apply: bool) -> void:
	if not active:return
	if apply and running:return
	var s=ed.layer_stack
	var l:Dictionary=source[index]
	if apply and id>=6:
		running=true
		ensure_progress()
		popup_centered()
		get_ok_button().disabled=true
		var values:PackedFloat32Array=l.heights
		var count:=int(opts.get("drops",50000)) if id==6 else int(opts.get("steps",64))
		var block:=1024 if id==6 else 4
		for i in range(0,count,block):
			if not active:return
			values=s.compositor().filter_heights(id,l.size,values,opts,i,mini(block,count-i))
			progress.value=100.0*mini(count,i+block)/count
			await get_tree().process_frame
			if not is_instance_valid(ed) or not active:return
		apply_values(values)
	elif apply and (result.is_empty() or queued): refresh()
	active=false
	var items:Array[Dictionary]=s.layers.duplicate()
	s._structure(ed,source,index,s.area(l))
	if apply:
		if id==5 and opts.get("selection",false):ed.apply_selection(edge_mask,action)
		else:s.structure_edit(ed,items,dest,s.area(l),action)
		ed.last_height_filter={"name":action,"options":opts.duplicate(true)}
	queue_free()
