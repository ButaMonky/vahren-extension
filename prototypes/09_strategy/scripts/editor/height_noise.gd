extends "height_adjust.gd"
const NAME := "ノイズで描く"
const STYLES := ["パーリン","フラクタル","リッジ","ボロノイ F1","ボロノイ F2","ボロノイ F2−F1","ドメインワープ"]
const PRESETS := [{"kind":1,"scale":48,"octaves":3},{"kind":2,"scale":30,"octaves":5},{"kind":5,"scale":12,"octaves":2},{"kind":6,"scale":32,"warp":6}]
var generated: Array[Dictionary]
var target_index: int

static func show_noise(editor,options: Dictionary={},immediate:=false) -> void:
	if editor.map==null: return
	var dialog=load("res://scripts/editor/height_noise.gd").new()
	editor.add_child(dialog)
	dialog.setup(editor,NAME,options,immediate)

func choice(caption: String,labels: Array,key: String,initial: int) -> OptionButton:
	var row:=HBoxContainer.new()
	panel.add_child(row)
	row.add_child(ed.make_label(caption))
	var field:=OptionButton.new()
	for text in labels: field.add_item(text)
	field.select(int(opts.get(key,initial)))
	row.add_child(field)
	field.item_selected.connect(func(i): opts[key]=i; schedule())
	return field

func build() -> void:
	chart.histogram.clear()
	chart.changed.connect(schedule)
	var preset:=OptionButton.new()
	for text in ["なだらかな丘","山脈","岩場","砂丘"]: preset.add_item(text)
	panel.add_child(preset)
	preset.select(opts.get("preset",0))
	preset.item_selected.connect(func(i):
		var next: Dictionary=PRESETS[i].duplicate()
		next.preset=i
		next.seed=opts.get("seed",1)
		choose_preset(next))
	choice("種類",STYLES,"kind",1)
	var field:=spin("種","seed",1,0,2147483647)
	button("さいころ",func(): field.value=randi()&0x7fffffff)
	spin("大きさ（マス）","scale",48,1,4096)
	spin("重ねる回数","octaves",3,1,8)
	spin("細かくなる倍率","lacunarity",2,1,3,0.1)
	spin("弱くなる割合","persistence",0.5,0,1,0.05)
	spin("ワープの強さ","warp",2,0,16,0.1)
	spin("最低（基準との差）","low",-16,-255,255)
	spin("最高（基準との差）","high",32,-255,255)
	if not opts.get("creating",false):
		choice("描画モード",ed.layer_ops.MODE_NAMES,"blend",3)
		spin("不透明度（%）","opacity",100,0,100)
		choice("かかる先",["新しいレイヤー","選んでいるレイヤー"],"target",0)

func choose_preset(next:Dictionary) -> void:
	finish(false)
	show_noise(ed,next)

func refresh() -> void:
	queued=false
	if not active: return
	var stack=ed.layer_stack
	var old: Dictionary=source[index]
	var new_layer: bool=int(opts.get("target",0))==0
	if not new_layer and old.lock_content:
		ed._message("中身に鍵がかかっています")
		get_ok_button().disabled=true
		stack._structure(ed,source,index,Rect2i(0,0,ed.map.width,ed.map.height))
		generated.clear()
		return
	get_ok_button().disabled=false
	var area:=Rect2i(Vector2i.ZERO,opts.get("layer_size",Vector2i(ed.map.width,ed.map.height))) if new_layer else Rect2i(old.offset,old.size)
	var settings:=opts.duplicate()
	if not settings.has("scale"): settings.scale=48
	var field: PackedFloat32Array=stack.compositor().noise_field(area,settings)
	var noise: Dictionary=stack.sheet(opts.get("layer_name","ノイズ"),area.size)
	noise.offset=area.position
	noise.mode=stack.modes[int(opts.get("blend",3))]
	noise.opacity=float(opts.get("opacity",100))/100
	var sea: float=ed._height_ui.sea_level()
	var ink: PackedFloat32Array=noise.influence
	var h: PackedFloat32Array=noise.heights
	for i in field.size():
		var t: float=chart.curve.sample(field[i])
		h[i]=clampf(sea+lerpf(opts.get("low",-16),opts.get("high",32),t),0,255)
		ink[i]=ed.selection_weight(area.position+Vector2i(i%area.size.x,i/area.size.x)) if ed.selection_mask.active else 1.0
	noise.heights=h
	noise.influence=ink
	generated=source.duplicate()
	if new_layer:
		result=noise
		target_index=index+1
		generated.insert(target_index,result)
	else:
		target_index=index
		result=old.duplicate(true)
		for i in h.size():
			var base: float=old.heights[i]
			var dst:=h[i]
			match noise.mode:
				"lighten": dst=maxf(base,dst)
				"darken": dst=minf(base,dst)
				"add": dst=base+dst-sea
				"subtract": dst=base-dst+sea
				"multiply": dst=sea+(base-sea)*(1+(dst-sea)/32.0)
			var alpha: float=ink[i]*noise.opacity
			result.heights[i]=clampf(lerpf(base,dst,alpha),0,255)
			if index>0: result.influence[i]=old.influence[i]+alpha*(1-old.influence[i])
		generated[index]=result
	stack._structure(ed,generated,target_index,area)

func finish(apply: bool) -> void:
	if not active: return
	if apply and (queued or result.is_empty()): refresh()
	active=false
	var area:=Rect2i(0,0,ed.map.width,ed.map.height)
	ed.layer_stack._structure(ed,source,index,area)
	if apply and not generated.is_empty():
		ed.layer_stack.structure_edit(ed,generated,target_index,area,NAME)
		opts.curve=chart.curve.to_dict()
		ed.last_height_filter={"name":NAME,"options":opts.duplicate(true)}
	queue_free()
