extends VBoxContainer
const Parts:=preload("noise_parts.gd")
const FIELDS:=[["広さ","scale",2,192,32,1,"大きくすると山が大きく、少なくなります。"],["高さ","height",1,255,96,1,"一番高い所の、基準からの高さを決めます。"],["でこぼこ","detail",0,100,32,.1,"増やすと細かな起伏が重なります。"],["とがり","sharp",0,100,40,.1,"増やすと山頂が細く尖ります。"],["ゆがみ","warp",0,40,6,.1,"増やすと尾根や谷が曲がります。"],["種","seed",0,999999,1,1,"同じ設定で山や谷の位置だけを変えます。"]]
var host
var title:="なだらかな丘"
var knobs:={}
var buttons:={}
var top:=TextureRect.new()
var iso:=TextureRect.new()
var syncing:=false
var pending:=false

func defaults(preset:String) -> Dictionary:
	var i:=Parts.PRESETS.keys().find(preset)
	return {"scale":[44,32,48,17,26,31,34,14,25,42,36,60][i],"height":[55,172,90,78,140,110,70,92,85,126,78,26][i],"detail":[22,35,12,18,25,8,10,48,8,18,5,14][i],"sharp":[26,68,33,35,55,25,44,45,42,60,24,20][i],"warp":[2,10,3,4,5,2,6,3,1,9,2,2][i],"seed":1}

func recipe(preset:String,values:Dictionary) -> Array:
	var stages:Array=[]
	for op in Parts.PRESETS[preset]:stages.append({"op":op,"scale":values.scale})
	if preset=="群島":stages[1].amount=.42
	if preset=="岩場":stages[1].blend=8
	stages.append({"op":1,"scale":maxf(1,values.scale*.17),"seed":97,"blend":8,"alpha":values.detail/100.})
	stages.append({"op":29,"scale":values.scale*.55,"warp":values.warp})
	var peak:float=values.height/255.
	var exponent:float=lerpf(.55,2.8,values.sharp/100.)
	var points:=[]
	for x:float in [0.,.2,.4,.6,.8,1.]:points.append([x,peak*pow(x,exponent),true])
	stages.append({"op":18,"curve":{"points":points}})
	return stages

func sample(stages:Array,dims:Vector2i,world:Vector2i,seed_value:int) -> PackedFloat32Array:
	return host.ed.layer_stack.compositor().noise_stages(dims,world,host.parts_ui.prepared(stages),seed_value).back()

func gray(values:PackedFloat32Array,dims:Vector2i) -> ImageTexture:
	var bytes:=PackedByteArray();bytes.resize(values.size())
	for i in bytes.size():bytes[i]=roundi(255*clampf(values[i],0,1))
	return ImageTexture.create_from_image(Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_L8,bytes))

func relief(values:PackedFloat32Array,n:int) -> ImageTexture:
	var img:=Image.create_empty(n*2+2,n+46,false,Image.FORMAT_RGB8);img.fill(Color("#222831"))
	for y in n:
		for x in n:
			var v:=values[y*n+x]
			var shade:=clampf(.48+v*.35+(v-values[y*n+maxi(0,x-1)])*4,.12,1.)
			var px:=n+x-y;var py:=43+(x+y)/2-roundi(v*40)
			var col:=Color(shade*.8,shade*.91,shade)
			for k in range(py,44+(x+y)/2):img.set_pixel(px,k,col.darkened(.25))
			img.set_pixel(px,py,col);img.set_pixel(px+1,py,col)
	return ImageTexture.create_from_image(img)

func setup(dialog) -> void:
	host=dialog
	var grid:=GridContainer.new();grid.columns=6;add_child(grid)
	for preset:String in Parts.PRESETS:
		var b:=Button.new();b.text=preset;b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
		b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER;b.toggle_mode=true
		b.icon=gray(sample(recipe(preset,defaults(preset)),Vector2i(54,38),Vector2i(96,80),1),Vector2i(54,38))
		grid.add_child(b);buttons[preset]=b;b.pressed.connect(choose.bind(preset))
	var views:=HBoxContainer.new();add_child(views)
	for view in [top,iso]:
		view.custom_minimum_size=Vector2(230,128);view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;view.size_flags_horizontal=Control.SIZE_EXPAND_FILL;views.add_child(view)
	for spec in FIELDS:
		var knob:=preload("number_slider.gd").new()
		knob.prefix=spec[0];knob.min_value=spec[2];knob.max_value=spec[3];knob.step=spec[5];knob.value=spec[4];add_child(knob)
		knobs[spec[1]]=knob
		knob.bar.tooltip_text=spec[6]
		var preview:=defaults(title)
		preview[spec[1]]=spec[3]
		knob.bar.picture=gray(sample(recipe(title,preview),Vector2i(64,40),Vector2i(96,80),int(preview.seed)),Vector2i(64,40))
		knob.value_changed.connect(func(_v): if not syncing: change())
	var dice:=Button.new();dice.text="種をさいころで選ぶ";add_child(dice);dice.pressed.connect(func():knobs.seed.value=randi_range(0,999999))
	if host.opts.has("parts") and not host.opts.parts.is_empty():
		var saved:Dictionary=host.opts.get("easy_values",defaults(title))
		title=host.opts.get("easy_title",title);set_values(saved);redraw()
	else:choose(title)

func set_values(values:Dictionary) -> void:
	syncing=true
	for key in knobs:knobs[key].set_value_no_signal(values[key]);knobs[key].bar.queue_redraw()
	syncing=false
	for name_text in buttons:buttons[name_text].set_pressed_no_signal(name_text==title)

func choose(preset:String) -> void:
	title=preset;set_values(defaults(preset));change()

func change() -> void:
	var values:={}
	for key in knobs:values[key]=knobs[key].value
	host.opts.easy_values=values;host.opts.easy_title=title;host.opts.seed=int(values.seed)
	host.opts.low=0;host.opts.high=255
	host.parts_ui.parts=recipe(title,values);host.opts.parts=host.parts_ui.parts
	host.schedule()
	if not pending:pending=true;redraw.call_deferred()

func redraw() -> void:
	pending=false
	if not is_instance_valid(host) or not host.active or host.parts_ui.parts.is_empty():return
	var shape:=Vector2i(96,96);var world:Vector2i=host.opts.get("layer_size",Vector2i(host.ed.map.width,host.ed.map.height))
	var values:=sample(host.parts_ui.parts,shape,world,int(host.opts.get("seed",1)))
	top.texture=gray(values,shape);iso.texture=relief(values,shape.x)
