# 高さの調整は作業中のレイヤーに適用する。下見ごとに開始時の値からやり直す。
extends ConfirmationDialog
const Curve01 := preload("repeat_curve.gd")
const Chart := preload("curve_editor.gd")
const MENU := ["レベル","トーンカーブ","しきい値","段差（ポスタリゼーション）","反転"]

var ed
var action: String
var opts := {}
var source: Array[Dictionary]
var index: int
var active:=false
var queued:=false
var panel:=VBoxContainer.new()
var chart=Chart.new()
var counts:=PackedInt32Array()
var low:=0
var high:=255
var result: Dictionary

static func histogram(layer: Dictionary,editor) -> PackedInt32Array:
	var bins:=PackedInt32Array()
	bins.resize(256)
	var size: Vector2i=layer.size
	for i in layer.heights.size():
		if not layer.influence.is_empty() and layer.influence[i]<=0: continue
		var cell: Vector2i=layer.offset+Vector2i(i%size.x,i/size.x)
		if editor.selection_mask.active and editor.selection_weight(cell)<=0: continue
		bins[clampi(roundi(layer.heights[i]),0,255)]+=1
	return bins

static func mapped(name_text: String,h: float,o: Dictionary,curve,sea: float,lo: int,hi: int) -> float:
	match name_text:
		"レベル":
			var t:=clampf((h-float(o.get("in_low",0)))/maxf(0.0001,o.get("in_high",255)-o.get("in_low",0)),0,1)
			return lerpf(o.get("out_low",0),o.get("out_high",255),pow(t,1.0/maxf(0.01,o.get("gamma",1))))
		"トーンカーブ":
			var a:=lo if o.get("local",false) else 0
			var b:=hi if o.get("local",false) else 255
			return lerpf(a,b,curve.sample(clampf((h-a)/maxf(1,b-a),0,1)))
		"しきい値": return o.get("upper",255) if h>=o.get("threshold",128) else o.get("lower",0)
		"段差（ポスタリゼーション）":
			var step:=maxf(1,o.get("step",16)) if o.get("by_step",false) else 255.0/maxf(1,o.get("levels",4)-1)
			var t:=h/step
			var blend: float=o.get("soft",0)
			if blend<=0: return clampf(roundf(t)*step,0,255)
			return clampf((floorf(t)+smoothstep(0.5-blend/2,0.5+blend/2,fposmod(t,1)))*step,0,255)
		"反転": return clampf((float(lo+hi)/2 if o.get("local",false) else sea)*2-h,0,255)
	return h

static func open(editor,kind: String,options: Dictionary={},immediate:=false) -> void:
	if editor.map==null or editor.layer_stack.locked(editor): return
	var dialog=load("res://scripts/editor/height_adjust.gd").new()
	editor.add_child(dialog)
	dialog.setup(editor,kind,options,immediate)

func setup(editor,kind: String,options: Dictionary,immediate: bool) -> void:
	ed=editor
	action=kind
	opts=options.duplicate(true)
	title=kind
	exclusive=true
	var s=ed.layer_stack
	s.sync_background()
	source=s.layers.duplicate()
	index=s.selected
	counts=histogram(source[index],ed)
	while low<255 and not counts[low]: low+=1
	while high>low and not counts[high]: high-=1
	chart.histogram=counts
	if opts.has("curve"): chart.curve.from_dict(opts.curve)
	add_child(panel)
	panel.add_child(chart)
	active=true
	if immediate:
		finish(true)
		return
	build()
	confirmed.connect(finish.bind(true))
	canceled.connect(finish.bind(false))
	close_requested.connect(finish.bind(false))
	refresh()
	popup_centered()

func build() -> void:
	chart.visible=action in ["レベル","トーンカーブ"]
	if action=="レベル":
		chart.canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
		chart.get_child(2).hide()
		chart.readout.hide()
	chart.changed.connect(schedule)
	match action:
		"レベル":
			var a:=spin("入力の下","in_low",0,0,255)
			var b:=spin("入力の上","in_high",255,0,255)
			spin("真ん中のガンマ","gamma",1,0.05,8,0.05)
			spin("出力の下","out_low",0,0,255)
			spin("出力の上","out_high",255,0,255)
			button("自動",func(): a.value=low; b.value=high)
		"トーンカーブ": toggle("今の最低〜最高の範囲","local")
		"しきい値":
			spin("しきい値","threshold",128,0,255)
			spin("下の高さ","lower",0,0,255)
			spin("上の高さ","upper",255,0,255)
		"段差（ポスタリゼーション）":
			toggle("段の高さで指定","by_step")
			spin("段の数","levels",4,2,256)
			spin("段の高さ","step",16,1,255)
			spin("縁をなめらかに","soft",0,0,1,0.05)
		"反転": toggle("今の真ん中を中心にする","local")
	button("設定を保存",save_preset)
	button("設定を開く",read_preset)

func spin(caption: String,key: String,initial: float,minimum: float,maximum: float,step:=1.0) -> SpinBox:
	var row:=HBoxContainer.new()
	panel.add_child(row)
	row.add_child(ed.make_label(caption))
	var field:=preload("number_slider.gd").new()
	field.min_value=minimum
	field.max_value=maximum
	field.step=step
	field.value=opts.get(key,initial)
	row.add_child(field)
	field.value_changed.connect(func(v): opts[key]=v; schedule())
	return field

func toggle(caption: String,key: String) -> void:
	var field:=CheckButton.new()
	panel.add_child(field)
	field.text=caption
	field.button_pressed=opts.get(key,false)
	field.toggled.connect(func(v): opts[key]=v; schedule())

func button(caption: String,callback: Callable) -> void:
	var b:=Button.new()
	b.text=caption
	panel.add_child(b)
	b.pressed.connect(callback)

func save_preset() -> void:
	var f:=FileAccess.open("user://adjust-%d.json"%MENU.find(action),FileAccess.WRITE)
	if f:
		opts.curve=chart.curve.to_dict()
		f.store_string(JSON.stringify(opts))

func read_preset() -> void:
	var path:="user://adjust-%d.json"%MENU.find(action)
	if not FileAccess.file_exists(path): return
	var saved=JSON.parse_string(FileAccess.get_file_as_string(path))
	if saved is Dictionary:
		finish(false)
		open(ed,action,saved)

func schedule() -> void:
	if not queued:
		queued=true
		refresh.call_deferred()

func refresh() -> void:
	queued=false
	if not active: return
	var old: Dictionary=source[index]
	result=old.duplicate()
	var heights: PackedFloat32Array=old.heights.duplicate()
	var sea: float=ed._height_ui.sea_level()
	for i in heights.size():
		var c: Vector2i=old.offset+Vector2i(i%old.size.x,i/old.size.x)
		var w: float=ed.selection_weight(c) if ed.selection_mask.active else 1.0
		if w>0: heights[i]=lerpf(heights[i],mapped(action,heights[i],opts,chart.curve,sea,low,high),w)
	result.heights=heights
	var items:=source.duplicate()
	items[index]=result
	ed.layer_stack._structure(ed,items,index,ed.layer_stack.area(result))

func finish(apply: bool) -> void:
	if not active: return
	if apply and (queued or result.is_empty()): refresh()
	active=false
	var s=ed.layer_stack
	var area: Rect2i=s.area(source[index])
	s._structure(ed,source,index,area)
	if apply:
		var items:=source.duplicate()
		items[index]=result
		s.structure_edit(ed,items,index,area,action)
		opts.curve=chart.curve.to_dict()
		ed.last_height_filter={"name":action,"options":opts.duplicate(true)}
	queue_free()
