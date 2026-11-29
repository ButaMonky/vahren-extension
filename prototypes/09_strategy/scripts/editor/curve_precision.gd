extends RefCounted

var chart
var fields
var editor
var relative:=false
var range_override:Variant=null
var handle:=1
var previous:=Vector2.ZERO
var filtered:=Vector2.ZERO
var anchor:=Vector2.ZERO
var slow:=false
var bypass:=false
var hover:Label

func setup(host) -> void:
	chart=host;editor=host
	while editor!=null and not editor.has_method("screen_at_ground"):editor=editor.get_parent()
	var button:=CheckButton.new();button.text="数値と点の表";host.add_child(button)
	fields=preload("point_fields.gd").new();host.add_child(fields);fields.setup(true,true);fields.hide()
	button.toggled.connect(func(on):fields.visible=on;refresh())
	fields.picked.connect(func(i):chart.selected=i;chart.drag_part=0;_mark_selected();refresh();chart.canvas.queue_redraw())
	fields.edited.connect(edit)
	fields.row_changed.connect(func(i,k,v):chart.selected=i;edit(k,v))
	fields.table_button.toggled.connect(func(_on):refresh())
	hover=Label.new();hover.mouse_filter=Control.MOUSE_FILTER_IGNORE;hover.hide();chart.canvas.add_child(hover)
	hover.add_theme_constant_override("outline_size",3)
	chart.canvas.focus_mode=Control.FOCUS_CLICK
	host.changed.connect(refresh)

func span() -> float:return maxf(1.,chart.curve.span_cells)
func sea() -> int:return editor._height_ui.sea_level() if editor!=null else 0
func limits() -> Vector2:
	if chart.tracks!=null:return chart.tracks.range_for(chart)
	if range_override is Vector2:return range_override
	return Vector2(-255,255) if relative else Vector2(0,255)

func height(v:float) -> float:
	var r:=limits()
	return lerpf(r.x,r.y,v)

func norm(h:float) -> float:
	var r:=limits()
	return clampf(inverse_lerp(r.x,r.y,h),0,1) if r.y>r.x else 0.0

func _display_offset() -> float:
	return 0.0 if chart.tracks!=null or relative else float(sea())

func _mark_selected() -> void:
	if chart.tracks!=null and chart.selected>=0:
		chart.tracks.select_station(chart.curve.nodes[chart.selected].x)

func _track_caption() -> String:
	match chart.tracks.id_for(chart):
		"width":return "片幅（マス）"
		"soft":return "ぼかし（マス）"
	return "地面との高低差" if relative else "絶対高度"

func refresh() -> void:
	if not is_instance_valid(fields) or not fields.visible:return
	var c=chart.curve
	chart.selected=clampi(chart.selected,0,c.nodes.size()-1)
	var i:int=chart.selected
	var p:Vector2=c.nodes[i]
	if i==c.nodes.size()-1:handle=-1
	elif i==0:handle=1
	elif chart.drag_part!=0:handle=chart.drag_part
	var d:Vector2=(c.control(i,handle)-p)*Vector2(span(),limits().y-limits().x)
	fields.show_values({"x":p.x*span(),"y":p.y,"h":height(p.y)-_display_offset(),"length":d.length(),"angle":rad_to_deg(d.angle())},height(p.y)+(sea() if relative else 0))
	if chart.tracks!=null:fields.set_value_caption(_track_caption(),"%s　%s"%[_track_caption(),String.num(height(p.y),2)])
	var rows:=[]
	if fields.table.visible:
		for j in c.nodes.size():rows.append([c.nodes[j].x*span(),c.nodes[j].y,height(c.nodes[j].y)-_display_offset(),bool(c.smooth[j])])
		fields.rows(rows,i)

func edit(k:String,v:float) -> void:
	var c=chart.curve;var i:int=clampi(chart.selected,0,c.nodes.size()-1)
	var pts:PackedVector2Array=c.nodes.duplicate();var flags:PackedByteArray=c.smooth.duplicate()
	var p:=pts[i]
	match k:
		"x":
			if i==0 or i==pts.size()-1:return
			pts[i].x=clampf(v/span(),pts[i-1].x+.000001,pts[i+1].x-.000001)
		"y":pts[i].y=clampf(v,0,1)
		"h","h_absolute":
			var h:=v
			if chart.tracks==null:
				h+=((0 if relative else sea()) if k=="h" else (-sea() if relative else 0))
			if editor!=null and (chart.tracks==null or chart.tracks.id_for(chart)=="height"):h=editor.precision.snap_height(h,bypass)
			pts[i].y=norm(h)
		"smooth":flags[i]=int(v!=0);c.handles.erase(i)
		"length","angle":
			if i==0:handle=1
			elif i==pts.size()-1:handle=-1
			var unit:=Vector2(span(),maxf(0.000001,limits().y-limits().x))
			var delta:Vector2=(c.control(i,handle)-p)*unit
			delta=Vector2.from_angle(deg_to_rad(v) if k=="angle" else delta.angle())*(maxf(0,v) if k=="length" else delta.length())
			c.set_control(i,handle,p+delta/unit)
	c.configure(pts,flags);chart.update_curve();_mark_selected()

func key(e:InputEventKey) -> bool:
	if editor!=null:
		if e.keycode==editor.precision.options.slow_key:slow=e.pressed
		if e.keycode==editor.precision.options.bypass_key:bypass=e.pressed
	if not e.pressed:return false
	var c=chart.curve
	if e.keycode==KEY_TAB:
		chart.selected=posmod(chart.selected+(-1 if e.shift_pressed else 1),c.nodes.size());_mark_selected();refresh();chart.canvas.queue_redraw();return true
	if chart.selected<0 or e.keycode not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_PAGEUP,KEY_PAGEDOWN]:return false
	var p:Vector2=c.nodes[chart.selected]
	var amount:=10. if e.shift_pressed else .1 if e.alt_pressed and e.keycode not in [KEY_PAGEUP,KEY_PAGEDOWN] else 1.
	if e.keycode in [KEY_LEFT,KEY_RIGHT]:edit("x",p.x*span()+amount*(1 if e.keycode==KEY_RIGHT else -1))
	else:edit("h",height(p.y)-_display_offset()+amount*(1 if e.keycode in [KEY_UP,KEY_PAGEUP] else -1))
	return true

func adjust(uv:Vector2,e:InputEvent) -> Vector2:
	if editor==null:return uv
	var coord:=Vector2(uv.x*span(),height(uv.y))
	if e is InputEventMouseButton and e.pressed:
		chart.canvas.grab_focus();anchor=coord;previous=coord;filtered=coord
	elif e is InputEventMouseMotion and chart.dragging:
		filtered+=(coord-previous)*(.1 if slow or e.shift_pressed else 1.);previous=coord
		var other:Array=[]
		for i in chart.curve.nodes.size():
			if i!=chart.selected:other.append(Vector2(chart.curve.nodes[i].x*span(),height(chart.curve.nodes[i].y)))
		coord=editor.precision.snap(filtered,anchor,other,[],8.*span()/maxf(1.,chart.plot_rect().size.x if chart.tracks!=null else chart.canvas.size.x),e.ctrl_pressed or bypass)
		if chart.tracks==null or chart.tracks.id_for(chart)=="height":coord.y=editor.precision.snap_height(coord.y,e.ctrl_pressed or bypass)
		uv=Vector2(clampf(coord.x/span(),0,1),norm(coord.y))
	var near:bool=chart.dragging
	if not near:
		for p in chart.curve.nodes:
			if chart._pos(p).distance_to(e.position)<9:near=true;break
	hover.visible=near and editor.precision.options.labels
	if hover.visible:
		hover.position=e.position+Vector2(9,9)
		if chart.tracks!=null:
			hover.text="距離 %.1f マス　%s %s"%[coord.x,_track_caption(),String.num(coord.y,2)]
		else:hover.text="X %.1f　Y %.2f　高さ %+d〔%d〕 %s"%[coord.x,uv.y,roundi(coord.y)-(0 if relative else sea()),roundi(coord.y)+(sea() if relative else 0),editor.precision.mark]
	return uv
