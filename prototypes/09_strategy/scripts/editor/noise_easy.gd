extends VBoxContainer
const Parts:=preload("noise_parts.gd")
const FIELDS:=[["広さ","scale",2,192,32,1,"大きくすると山が大きく、少なくなります。"],["高さ","height",1,255,96,1,"一番高い所の、基準からの高さを決めます。"],["でこぼこ","detail",0,100,32,.1,"増やすと細かな起伏が重なります。"],["とがり","sharp",0,100,40,.1,"増やすと山頂が細く尖ります。"],["ゆがみ","warp",0,40,6,.1,"増やすと尾根や谷が曲がります。"],["種","seed",0,999999,1,1,"同じ設定で山や谷の位置だけを変えます。"]]
var host
const INITIAL_PRESET:="なだらかな丘"
var title:=INITIAL_PRESET
var knobs:={}
var buttons:={}
var top:=TextureRect.new()
var iso:=TextureRect.new()
var syncing:=false
var pending:=false
var gallery:=HFlowContainer.new()
const THUMB := Vector2i(104,62)
var category_buttons:={}
var category:="平野・丘陵"
var gallery_world:=Vector2i.ZERO
# 広さ、高さ、でこぼこ、とがり、ゆがみの順。各分類に地形の初期値をまとめる。
const GROUPS := {
	"平野・丘陵":{
		"なだらかな丘":[44,55,22,26,2], "平原の起伏":[60,26,14,20,2], "砂丘":[34,70,10,44,6],
		"段々畑":[36,78,5,24,2], "すり鉢盆地":[52,105,14,32,4], "風紋":[32,48,3,36,3],
		"円形の棚田":[36,106,3,22,2], "礫原":[12,38,12,35,0], "傾いた台地":[40,112,7,32,2],
		"湿地の窪み":[18,34,7,24,3], "岩の散る草原":[19,80,10,38,2], "片裾の丘":[45,148,8,25,2],
	},
	"山岳・岩地":{
		"山脈":[32,172,35,68,10], "台地（メサ）":[31,110,8,25,2], "岩場":[14,92,48,45,3],
		"クレーター":[25,85,8,42,1], "カルデラ":[50,180,16,42,6], "溶岩の岩棚":[18,138,10,40,3],
		"分水嶺":[26,155,20,58,4], "孤立峰":[42,220,12,64,2], "柱状節理":[11,140,4,33,1],
		"二重火口":[44,155,8,40,2], "溶岩ドーム":[28,175,10,34,3], "断層崖":[38,132,9,34,3],
	},
	"水辺・谷":{
		"島":[48,90,12,33,3], "群島":[17,78,18,35,4], "峡谷":[26,140,25,55,5],
		"川の流れる谷":[42,126,18,60,9], "海岸段丘":[46,115,6,34,5], "環礁":[38,84,9,36,8],
		"砂州の海岸":[44,64,5,36,4], "湖心島":[38,102,8,29,4], "入り江":[27,108,9,40,8],
		"蛇行河川":[46,90,5,32,6], "網状の谷":[24,106,12,48,5], "干潟の水路":[34,42,5,36,4],
	},
}

# 地形を含む分類を探し、保存済みの地形も該当するページで開く。
static func group_for(preset:String) -> String:
	for group:String in GROUPS:
		if GROUPS[group].has(preset):return group
	return "平野・丘陵"

static func defaults(preset:String) -> Dictionary:
	var v:Array=GROUPS[group_for(preset)][preset]
	return {"scale":v[0],"height":v[1],"detail":v[2],"sharp":v[3],"warp":v[4],"seed":1}

static func recipe(preset:String,values:Dictionary) -> Array:
	var stages:=Parts.preset_stages(preset)
	for stage in stages:stage.scale=values.scale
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

func relief(values:PackedFloat32Array,dims:Vector2i) -> ImageTexture:
	var n:=96
	var img:=Image.create_empty(n*2+2,n+46,false,Image.FORMAT_RGB8);img.fill(Color("#222831"))
	for y in n:
		var row:=mini(dims.y-1,y*dims.y/n)*dims.x
		var previous:=values[row]
		for x in n:
			var v:=values[row+mini(dims.x-1,x*dims.x/n)]
			var shade:=clampf(.48+v*.35+(v-previous)*4,.12,1.)
			previous=v
			var px:=n+x-y;var py:=43+(x+y)/2-roundi(v*40)
			var col:=Color(shade*.8,shade*.91,shade)
			img.fill_rect(Rect2i(px,py,1,44+(x+y)/2-py),col.darkened(.25))
			img.set_pixel(px,py,col);img.set_pixel(px+1,py,col)
	return ImageTexture.create_from_image(img)

func setup(dialog) -> void:
	host=dialog
	var views:=HFlowContainer.new();add_child(views)
	for view:TextureRect in [top,iso]:
		var box:=VBoxContainer.new()
		box.custom_minimum_size.x=205;box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		views.add_child(box)
		box.add_child(host.ed.make_label("真上から" if view==top else "斜めから"))
		view.custom_minimum_size.y=146;view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;box.add_child(view)
	var categories:=HFlowContainer.new()
	add_child(categories)
	add_child(gallery)
	for group:String in GROUPS:
		var tab:=Button.new()
		tab.text=group
		tab.toggle_mode=true
		categories.add_child(tab)
		category_buttons[group]=tab
		tab.pressed.connect(show_category.bind(group))
		for preset:String in GROUPS[group]:
			var b:=Button.new()
			b.text=preset
			b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
			b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
			b.toggle_mode=true
			gallery.add_child(b)
			buttons[preset]=b
			b.pressed.connect(choose.bind(preset))
	var controls:=HFlowContainer.new();add_child(controls)
	for spec in FIELDS:
		var knob:=preload("number_slider.gd").new()
		knob.prefix=spec[0];knob.min_value=spec[2];knob.max_value=spec[3];knob.step=spec[5];knob.value=spec[4]
		knob.custom_minimum_size.x=212;controls.add_child(knob)
		knobs[spec[1]]=knob
		knob.bar.tooltip_text=spec[6]
		var preview:=defaults(title)
		preview[spec[1]]=spec[3]
		knob.bar.picture=gray(sample(recipe(title,preview),Vector2i(64,40),Vector2i(96,80),int(preview.seed)),Vector2i(64,40))
		knob.value_changed.connect(func(_v): if not syncing: change())
	var dice:=Button.new();dice.text="種をさいころで選ぶ";controls.add_child(dice);dice.pressed.connect(func():knobs.seed.value=randi_range(0,999999))
	if host.opts.has("parts") and not host.opts.parts.is_empty():
		var saved:Dictionary=host.opts.get("easy_values",defaults(title))
		title=host.opts.get("easy_title",title);set_values(saved);redraw()
	else:choose(title)
	show_category(group_for(title))
	visibility_changed.connect(refresh_gallery)

# 分類を切り替えても地形の選択や編集中の値はそのまま使う。
func show_category(group:String) -> void:
	category=group
	for group_name:String in category_buttons:
		category_buttons[group_name].set_pressed_no_signal(group_name==group)
	for preset:String in buttons:
		buttons[preset].visible=GROUPS[group].has(preset)
	refresh_gallery()

# 下見と同じ地図の広さで、表示中の分類だけ見本を作る。
func refresh_gallery() -> void:
	if not is_visible_in_tree() or not is_instance_valid(host) or not host.active:return
	var world:Vector2i=preview_world()
	if gallery_world!=world:
		for button:Button in buttons.values():button.icon=null
		gallery_world=world
	var dims:=world.min(THUMB)
	for preset:String in GROUPS[category]:
		var button:Button=buttons[preset]
		if button.icon!=null:continue
		var values:=sample(recipe(preset,defaults(preset)),dims,world,1)
		button.icon=contrast_thumbnail(values,dims)

# 今回描くレイヤーの広さを下見と一覧で共有する。
func preview_world() -> Vector2i:
	if int(host.opts.get("target",0))!=0:return host.source[host.index].size
	return host.opts.get("layer_size",Vector2i(host.ed.map.width,host.ed.map.height))

# 低い丘の見本にも濃淡をつけ、一覧で形を読めるようにする。
static func contrast_thumbnail(values:PackedFloat32Array,dims:Vector2i) -> ImageTexture:
	var low_height:=1.0
	var high_height:=0.0
	for value in values:
		low_height=minf(low_height,value)
		high_height=maxf(high_height,value)
	var span:=maxf(.001,high_height-low_height)
	var bytes:=PackedByteArray();bytes.resize(values.size())
	for i in bytes.size():bytes[i]=roundi(26+200*(values[i]-low_height)/span)
	var img:=Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_L8,bytes)
	if dims!=THUMB:img.resize(THUMB.x,THUMB.y,Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)

func set_values(values:Dictionary) -> void:
	syncing=true
	for key in knobs:knobs[key].set_value_no_signal(values[key]);knobs[key].bar.queue_redraw()
	syncing=false
	for name_text in buttons:buttons[name_text].set_pressed_no_signal(name_text==title)

func choose(preset:String) -> void:
	title=preset;set_values(defaults(preset));change()

# 下見を開かずに適用する場合も、同じ地形の部品、種、高さの範囲を渡す。
static func preset_options(preset:String,values:Dictionary) -> Dictionary:
	return {"easy_values":values,"easy_title":preset,"seed":int(values.seed),
		"low":0,"high":255,"parts":recipe(preset,values)}

func change() -> void:
	var values:={}
	for key in knobs:values[key]=knobs[key].value
	host.opts.merge(preset_options(title,values),true)
	host.parts_ui.parts=host.opts.parts
	host.schedule()
	if not pending:pending=true;redraw.call_deferred()

func redraw() -> void:
	pending=false
	if not is_instance_valid(host) or not host.active or host.parts_ui.parts.is_empty():return
	refresh_gallery()
	var world:=preview_world()
	var shape:=world.min(Vector2i(96,96))
	var values:PackedFloat32Array=host.parts_ui.final_field(shape,world)
	top.texture=gray(values,shape);iso.texture=relief(values,shape)
