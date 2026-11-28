extends "height_noise.gd"

var content:=OptionButton.new()
var layer_name:=LineEdit.new()
var blend:=OptionButton.new()
var alpha:=preload("number_slider.gd").new()
var width:=preload("number_slider.gd").new()
var height_box:=preload("number_slider.gd").new()
var form:VBoxContainer
var noise_scroll:=ScrollContainer.new()

func build() -> void:
	form=panel
	form.remove_child(chart)
	var fields:=HFlowContainer.new()
	form.add_child(fields)
	layer_name.text="レイヤー %d"%source.size()
	for name_text in ed.layer_ops.MODE_NAMES:blend.add_item(name_text)
	for name_text in ["空","基準の高さで埋める","描画の高さで埋める","背景の高さで埋める","ノイズ"]:content.add_item(name_text)
	alpha.step=.1
	alpha.max_value=100
	alpha.value=100
	for field in [width,height_box]:
		field.min_value=1;field.max_value=4096
	width.value=ed.map.width;height_box.value=ed.map.height
	for pair in [["名前",layer_name],["モード",blend],["不透明度（%）",alpha],["中身",content],["幅",width],["高さ",height_box]]:
		var row:=HBoxContainer.new()
		row.custom_minimum_size.x=236
		row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		fields.add_child(row)
		row.add_child(ed.make_label(pair[0]))
		pair[1].size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(pair[1])
	content.item_selected.connect(func(i):
		noise_scroll.visible=i==4
		if i==4: blend.select(3)
		else:ed.layer_stack._structure(ed,source,index,Rect2i(0,0,ed.map.width,ed.map.height))
		schedule();fit_dialog())
	blend.item_selected.connect(func(_i):schedule())
	layer_name.text_changed.connect(func(_t):schedule())
	alpha.value_changed.connect(func(_v):schedule())
	for field in [width,height_box]:field.value_changed.connect(_dimensions_changed)
	form.add_child(noise_scroll)
	noise_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	noise_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	noise_scroll.hide()
	panel=VBoxContainer.new()
	noise_scroll.add_child(panel)
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.add_child(chart)
	opts.creating=true
	super.build()

# ノイズを選ぶと一覧と二つの下見を並べる広さを確保する。
func preferred_size() -> Vector2i:
	return Vector2i(1180,860) if content.selected==4 else Vector2i(780,205)

# 幅と高さは地図へ適用する値と二つの下見に同時に伝える。
func _dimensions_changed(_value:float) -> void:
	opts.layer_size=Vector2i(int(width.value),int(height_box.value))
	schedule()
	if content.selected==4 and is_instance_valid(easy):easy.redraw.call_deferred()

func choose_preset(next:Dictionary) -> void:
	for child in panel.get_children():
		if child!=chart:panel.remove_child(child);child.queue_free()
	opts=next
	opts.creating=true
	if chart.changed.is_connected(schedule):chart.changed.disconnect(schedule)
	super.build()
	schedule()

func refresh() -> void:
	queued=false
	if not active or content.selected!=4:return
	opts.layer_size=Vector2i(int(width.value),int(height_box.value))
	opts.layer_name=layer_name.text
	opts.blend=blend.selected
	opts.opacity=alpha.value
	super.refresh()

func finish(apply:bool) -> void:
	if not active:return
	if content.selected==4:
		super.finish(apply)
		return
	active=false
	if apply:ed.layer_ops.create(ed,layer_name.text,Vector2i(int(width.value),int(height_box.value)),content.selected,blend.selected,alpha.value/100.0)
	queue_free()
