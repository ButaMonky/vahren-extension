extends "height_adjust.gd"
const NAME := "ノイズで描く"
const Easy:=preload("noise_easy.gd")
const STYLES := ["パーリン","フラクタル","リッジ","ボロノイ F1","ボロノイ F2","ボロノイ F2−F1","ドメインワープ"]
const PRESETS := [{"kind":1,"scale":48,"octaves":3},{"kind":2,"scale":30,"octaves":5},{"kind":5,"scale":12,"octaves":2},{"kind":6,"scale":32,"warp":6}]
var generated: Array[Dictionary]
var target_index: int
var parts_ui
# この窓の直前の模様と高さだけを保持し、合成設定を変えた下見で再利用する。
var field_settings:Array=[]
var cached_field:=PackedFloat32Array()
var height_settings:Array=[]
var cached_sheet:Dictionary={}

static func show_noise(editor,options: Dictionary={},immediate:=false) -> void:
	if editor.map==null: return
	var dialog=load("res://scripts/editor/height_noise.gd").new()
	editor.add_child(dialog)
	if immediate and options.is_empty():
		options=Easy.preset_options(Easy.INITIAL_PRESET,Easy.defaults(Easy.INITIAL_PRESET))
	dialog.setup(editor,NAME,options,immediate)

func choice(caption: String,labels: Array,key: String,initial: int) -> OptionButton:
	var row:=HBoxContainer.new()
	panel.add_child(row)
	row.add_child(ed.make_label(caption))
	var field:=OptionButton.new()
	for text in labels: field.add_item(text)
	field.select(int(opts.get(key,initial)))
	row.add_child(field)
	field.item_selected.connect(func(i):
		opts[key]=i
		schedule()
		if key=="target":easy.redraw.call_deferred())
	return field

var easy
var advanced:CheckButton

# 親の表示領域に合わせ、開いた後もウィンドウの大きさを変更できるようにする。
func setup(editor,kind:String,options:Dictionary,immediate:bool) -> void:
	super.setup(editor,kind,options,immediate)
	if not immediate:
		unresizable=false
		fit_dialog()
		ed.get_window().size_changed.connect(fit_dialog)

# レイヤー作成画面は中身に応じて希望寸法を切り替える。
func preferred_size() -> Vector2i:
	return Vector2i(1140,850)

# 埋め込みの子窓は親の描画座標を、独立した子窓は親の実寸を使う。
func fit_dialog() -> void:
	if not visible:return
	var owner_window:Window=ed.get_window()
	var available:=owner_window.size.min(Vector2i(owner_window.get_visible_rect().size))
	if not is_embedded():available=available.min(DisplayServer.screen_get_usable_rect(owner_window.current_screen).size)
	var fitted:=preferred_size().min((available-Vector2i(40,72)).max(Vector2i(1,1)))
	popup_centered(fitted)

func build() -> void:
	var outer:=panel
	outer.remove_child(chart)
	advanced=CheckButton.new()
	advanced.text="くわしく";advanced.tooltip_text="オフ：かんたん　オン：部品を積む"
	var modes:=HBoxContainer.new();outer.add_child(modes);modes.add_child(ed.make_label("かんたん"));modes.add_child(advanced)
	var body:=VBoxContainer.new()
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if opts.get("creating",false):
		outer.add_child(body)
	else:
		var scroll:=ScrollContainer.new()
		scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		outer.add_child(scroll);scroll.add_child(body)
	easy=Easy.new();body.add_child(easy)
	var detail:=VBoxContainer.new();body.add_child(detail);detail.hide()
	panel=detail
	parts_ui=preload("noise_parts.gd").new();detail.add_child(parts_ui);parts_ui.setup(self)
	detail.add_child(chart);chart.changed.connect(schedule)
	spin("最低（基準との差）","low",opts.get("low",0),-255,255).name="NoiseLow"
	spin("最高（基準との差）","high",opts.get("high",255),-255,255).name="NoiseHigh"
	var seed_box:=spin("種","seed",1,0,2147483647)
	seed_box.value_changed.connect(func(_v):parts_ui.schedule())
	easy.setup(self)
	advanced.toggled.connect(func(on):
		easy.visible=not on;detail.visible=on
		if on:
			detail.find_child("NoiseLow",true,false).set_value_no_signal(opts.get("low",0))
			detail.find_child("NoiseHigh",true,false).set_value_no_signal(opts.get("high",255))
			seed_box.set_value_no_signal(opts.get("seed",1))
			parts_ui.refresh(false)
		else:easy.redraw())
	panel=outer
	if not opts.get("creating",false):
		choice("かかる先",["新しいレイヤー","選んでいるレイヤー"],"target",0)
		choice("描画モード",ed.layer_ops.MODE_NAMES,"blend",3)
		spin("不透明度（%）","opacity",100,0,100,.1)
	opts.selection_only=opts.get("selection_only",true)
	toggle("選択範囲の中だけ","selection_only")

func choose_preset(next:Dictionary) -> void:
	finish(false)
	show_noise(ed,next)

# 模様の設定と、高さ・選択範囲の設定を別々に見て、必要な部分だけを作り直す。
func _update_pixels(area:Rect2i,parts:Array,sea:float,curve:Dictionary) -> bool:
	var field_key:Array=[area,parts,int(opts.get("seed",1))]
	if parts.is_empty():
		for key in ["kind","scale","lacunarity","persistence","warp","octaves"]:
			field_key.append(opts.get(key))
	var new_field:=field_key!=field_settings
	if new_field:
		if not parts.is_empty():
			if not is_instance_valid(parts_ui):
				parts_ui=preload("noise_parts.gd").new();add_child(parts_ui);parts_ui.setup(self)
			parts_ui.parts=parts
			cached_field=parts_ui.final_field(area.size,area.size)
		else:
			var settings:=opts.duplicate()
			if not settings.has("scale"):settings.scale=48
			cached_field=ed.layer_stack.compositor().noise_field(area,settings)
		# 部品の設定は画面上で直接書き換わるため、計算後の状態を控える。
		field_settings=field_key.duplicate(true)
	var limited:bool=opts.get("selection_only",true) and ed.selection_mask.active
	var lower:float=opts.get("low",-16)
	var upper:float=opts.get("high",32)
	var height_key:Array=[sea,lower,upper,curve,chart.curve.periods()]
	if limited:height_key.append_array([ed.selection_mask,ed.selection_mask.revision])
	var new_heights:=new_field or height_key!=height_settings
	if new_heights:
		cached_sheet=ed.layer_stack.sheet("",area.size)
		var values:PackedFloat32Array=cached_sheet.heights
		var linear:bool=chart.curve.handles.is_empty() and chart.curve.periods()==1.0 and chart.curve.nodes==PackedVector2Array([Vector2.ZERO,Vector2.ONE])
		for i in cached_field.size():
			var t:float=cached_field[i] if linear else chart.curve.sample(cached_field[i])
			values[i]=clampf(sea+lerpf(lower,upper,t),0,255)
		cached_sheet.heights=values
		var weights:PackedFloat32Array=cached_sheet.influence
		if not limited:weights.fill(1.0)
		elif area==Rect2i(Vector2i.ZERO,ed.selection_mask.dimensions):
			weights=ed.selection_mask.values.duplicate()
		else:
			for i in weights.size():
				weights[i]=ed.selection_weight(area.position+Vector2i(i%area.size.x,i/area.size.x))
		cached_sheet.influence=weights
		height_settings=height_key
	return new_heights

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
	var parts:Array=opts.get("parts",[])
	var sea:float=ed._height_ui.sea_level()
	var curve:Dictionary=chart.curve.to_dict()
	var new_heights:=_update_pixels(area,parts,sea,curve)
	var noise:=cached_sheet.duplicate()
	noise.name=opts.get("layer_name","ノイズ")
	noise.offset=area.position
	noise.mode=stack.modes[int(opts.get("blend",3))]
	noise.opacity=float(opts.get("opacity",100))/100
	var ink:PackedFloat32Array=noise.influence
	var h:PackedFloat32Array=noise.heights
	if not parts.is_empty():
		noise.noise_recipe=opts.duplicate(true)
		for key in ["target","creating","rebuild","layer_size"]:noise.noise_recipe.erase(key)
		noise.noise_recipe.curve=curve
	var next_index:=index+1 if new_layer and not opts.get("rebuild",false) else index
	var same_slot:bool=target_index==next_index and target_index<stack.layers.size() and is_same(stack.layers[target_index],result)
	generated=source.duplicate()
	if opts.get("rebuild",false):
		result=old.duplicate()
		for key in ["heights","influence","noise_recipe"]:result[key]=noise[key]
		target_index=index
		generated[index]=result
	elif new_layer:
		result=noise
		target_index=index+1
		generated.insert(target_index,result)
	else:
		target_index=index
		result=old.duplicate()
		var merged:PackedFloat32Array=old.heights.duplicate()
		var weights:PackedFloat32Array=old.influence.duplicate()
		var mode:String=noise.mode
		var opacity:float=noise.opacity
		for i in h.size():
			var base:=merged[i]
			var dst:=h[i]
			match mode:
				"lighten": dst=maxf(base,dst)
				"darken": dst=minf(base,dst)
				"add": dst=base+dst-sea
				"subtract": dst=base-dst+sea
				"multiply": dst=sea+(base-sea)*(1+(dst-sea)/32.0)
			var alpha: float=ink[i]*opacity
			merged[i]=clampf(lerpf(base,dst,alpha),0,255)
			if index>0: weights[i]+=alpha*(1-weights[i])
		result.heights=merged
		result.influence=weights
		generated[index]=result
	stack._structure(ed,generated,target_index,area,not new_layer and old.has_terrain,same_slot)
	# 連続した下見は対象行だけが変わる。ほかのレイヤーの絵はそのまま使う。
	if same_slot and (new_heights or not new_layer):stack.layer_preview.emit(result)

func finish(apply: bool) -> void:
	if not active: return
	if apply and (queued or result.is_empty()): refresh()
	active=false
	var area:=Rect2i(0,0,ed.map.width,ed.map.height)
	var terrain_changed:bool=int(opts.get("target",0))!=0 and source[index].has_terrain
	if not apply:ed.layer_stack._structure(ed,source,index,area,terrain_changed)
	elif not generated.is_empty():
		ed.push_custom(NAME,ed.layer_stack._structure.bind(ed,source,index,area,terrain_changed),ed.layer_stack._structure.bind(ed,generated,target_index,area,terrain_changed))
		opts.curve=chart.curve.to_dict()
		ed.last_height_filter={"name":NAME,"options":opts.duplicate(true)}
	queue_free()
