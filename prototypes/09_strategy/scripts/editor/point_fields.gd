extends VBoxContainer

signal edited(key:String,value:float)
signal picked(index:int)
signal row_changed(index:int,key:String,value:float)
var fields:Dictionary={}
var table:Tree
var table_button:CheckButton
var height_label:=Label.new()
var value_caption: Label
var last_rows:Array=[]
var syncing:=false

func setup(can_list:bool,handles:bool) -> void:
	var bar:=HFlowContainer.new();add_child(bar)
	for pair in [["x","X"],["y","Y"],["h","高さ"],["length","取っ手長"],["angle","角度"]]:
		if pair[0] in ["length","angle"] and not handles:continue
		var row:=HBoxContainer.new();bar.add_child(row)
		var label:=Label.new();label.text=pair[1];row.add_child(label)
		if pair[0]=="h": value_caption=label
		var knob:=preload("number_slider.gd").new()
		knob.min_value=-4096;knob.max_value=4096;knob.step=.001
		if pair[0]=="length": knob.min_value=0
		knob.name="Point_"+pair[0];row.add_child(knob)
		var input:=knob.formatted_input()
		knob.value_changed.connect(func(v): if not syncing: edited.emit(pair[0],v))
		fields[pair[0]]=input
		input.text_changed.connect(func(s):
			if syncing:return
			var raw:String=s.strip_edges().trim_prefix("〔").trim_suffix("〕")
			if raw.is_valid_float():edited.emit(pair[0]+"_absolute" if pair[0]=="h" and s.begins_with("〔") else pair[0],float(raw)))
		input.text_submitted.connect(func(_s):input.release_focus())
	add_child(height_label)
	if not can_list:return
	table=Tree.new();table_button=CheckButton.new();table_button.text="点の表";add_child(table_button);add_child(table)
	table.visible=false;table.columns=5;table.hide_root=true;table.column_titles_visible=true;table.custom_minimum_size=Vector2(230,125)
	for i in 5:table.set_column_title(i,["番号","X","Y","高さ","なめらか/角"][i])
	table_button.toggled.connect(func(v):table.visible=v;last_rows=[])
	table.item_selected.connect(func():
		if not syncing and table.get_selected()!=null:picked.emit.call_deferred(table.get_selected().get_metadata(0)))
	table.item_edited.connect(func():
		var item:=table.get_edited();var col:=table.get_edited_column()
		if col==4:row_changed.emit.call_deferred(item.get_metadata(0),"smooth",float(item.is_checked(4)))
		elif col in [1,2,3]:
			var raw:=item.get_text(col)
			if raw.is_valid_float():row_changed.emit.call_deferred(item.get_metadata(0),["","x","y","h"][col],float(raw))
		last_rows=[])

func show_values(values:Dictionary,absolute:float) -> void:
	syncing=true
	for key in fields:
		var field:LineEdit=fields[key];field.get_parent().get_parent().visible=values.has(key)
		if values.has(key) and not field.has_focus():field.text=String.num(values[key],3);field.get_parent().set_value_no_signal(values[key]);field.get_parent().bar.queue_redraw()
	height_label.text=("高さ %+d〔%d〕"%[roundi(values.h),roundi(absolute)]) if values.has("h") else ""
	syncing=false

# 縦断編集では、入力欄と表に選択中の量と単位を使う。
func set_value_caption(caption:String,readout:String) -> void:
	value_caption.text=caption
	height_label.text=readout
	if table:table.set_column_title(3,caption)

func rows(data:Array,index:int) -> void:
	if not table.visible or not table.is_inside_tree():return
	syncing=true
	if data!=last_rows:
		table.clear();var top:=table.create_item()
		for i in data.size():
			var item:=table.create_item(top);item.set_metadata(0,i);item.set_text(0,str(i+1))
			for j in 3:item.set_text(j+1,String.num(data[i][j],3));item.set_editable(j+1,true)
			item.set_cell_mode(4,TreeItem.CELL_MODE_CHECK);item.set_checked(4,bool(data[i][3]));item.set_editable(4,true)
		last_rows=data.duplicate(true)
	if table.get_root()!=null and index>=0 and index<table.get_root().get_child_count():
		var active:=table.get_root().get_child(index)
		if table.get_selected()!=active:active.select(0)
	syncing=false
