extends Control

const BAND:=20.0
const SNAP_PX:=8.0
var ed
var rulers:=true
var shown:=true
var snap_enabled:=true
var axis:=-1
var index:=-1
var cursor:=0.0
var previous: Array=[]
var last_state:=[]

func setup(editor) -> void:
	ed=editor
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents=true
	z_index=8

func items() -> Array:
	return ed.docs[ed.doc_i].guides if ed.doc_i>=0 else []

func bounds() -> Rect2:
	if ed.doc_i<0 or ed.mode not in ["height","terrain"]: return Rect2()
	if ed.split_view.enabled: return ed.split_view.area("top")
	return ed._map_space.get_global_rect() if ed.view_mode=="top" else Rect2()

func screen(c: Vector2) -> Vector2:
	if ed.split_view.enabled:
		var pane=ed.split_view.pane("top")
		return pane.global_position+pane.project(c,0)
	return ed.get_canvas_transform()*(c*ed.TOP_CELL)

func ground(p: Vector2) -> Vector2:
	if ed.split_view.enabled:
		var pane=ed.split_view.pane("top")
		return pane.ground(p-pane.global_position)
	return (ed.get_canvas_transform().affine_inverse()*p)/ed.TOP_CELL

func snap(p: Vector2) -> Vector2:
	if not snap_enabled or not bounds().has_point(p): return p
	var result:=p
	var best:=Vector2(SNAP_PX+0.001,SNAP_PX+0.001)
	for g in items():
		var a:=int(g[0])
		var v:=screen(Vector2.ONE*float(g[1]))[a]
		var distance:=absf(v-p[a])
		if distance<best[a]: best[a]=distance; result[a]=v
	return result

func needs_snap(shift: bool) -> bool:
	var tool: String=ed._height_ui.selected_id
	return tool in ed._height_ui.Catalog.ACTIVE_SELECTION or tool in ed.transform_tools.IDS or tool=="move" or (shift and tool in ed.paint_input.TARGET_TOOLS)

# 表示した線までの画面上の距離で、ズームや投影にかかわらず同じ幅でつかめるようにする。
func hit_guide(p:Vector2) -> int:
	if not shown or ed.doc_i<0 or ed.mode not in ["height","terrain"] or items().is_empty():return -1
	var kind:String=ed.split_view.kind_at(p) if ed.split_view.enabled else ed.view_mode
	if kind=="" or not ed._map_space.get_global_rect().has_point(p):return -1
	var pane=ed.split_view.pane(kind) if ed.split_view.enabled else null
	var area:Rect2i=Rect2i()
	if kind=="iso":area=pane.visible_map_bounds() if pane!=null else ed.display._bounds(ed)
	var best:=SNAP_PX
	var picked:=-1
	for i in items().size():
		var g:Array=items()[i]
		var a:=int(g[0])
		var distance:float
		if kind=="top":
			distance=absf(screen(Vector2.ONE*float(g[1]))[a]-p[a])
		else:
			if not area.has_area():continue
			var ends:=projected_ends(g,area)
			var first:Vector2=ed.screen_at_ground(ends[0]) if pane==null else pane.global_position+pane.project_ground(ends[0])
			var last:Vector2=ed.screen_at_ground(ends[1]) if pane==null else pane.global_position+pane.project_ground(ends[1])
			distance=p.distance_to(Geometry2D.get_closest_point_to_segment(p,first,last))
		if distance<=best:
			best=distance;picked=i
	return picked

# 描画と操作で同じガイドの両端を使う。
func projected_ends(g:Array,area:Rect2i) -> PackedVector2Array:
	var a:=Vector2(area.position);var b:=Vector2(area.end)
	a[int(g[0])]=g[1];b[int(g[0])]=g[1]
	return PackedVector2Array([a,b])

func _process(_delta: float) -> void:
	if not ed or not ed.is_node_ready(): return
	var r:=bounds()
	var state:=[r,screen(Vector2.ZERO) if r.has_area() else Vector2.ZERO,screen(Vector2.ONE) if r.has_area() else Vector2.ZERO,rulers,shown,ed.doc_i]
	if ed.map!=null and ed.mode in ["height","terrain"] and ed.view_mode=="iso" and not ed.split_view.enabled:
		state.append_array([ed.get_canvas_transform(),ed._hover,ed.revision])
	if state!=last_state: last_state=state; queue_redraw()

func _draw() -> void:
	if not ed or not ed.is_node_ready(): return
	var r:=bounds()
	if not r.has_area():
		if ed.doc_i>=0 and ed.mode in ["height","terrain"] and ed.view_mode=="iso" and not ed.split_view.enabled:
			var area:Rect2i=ed.display._bounds(ed)
			draw_projected(self,func(p):return ed.screen_at_ground(p)-global_position,area,ed.camera.zoom.x)
		return
	var lo:=r.position-global_position
	var hi:=r.end-global_position
	if rulers:
		draw_rect(Rect2(lo,Vector2(r.size.x,BAND)),Color("#30323a"))
		draw_rect(Rect2(lo,Vector2(BAND,r.size.y)),Color("#30323a"))
	for a in 2:
		if rulers:
			var start:=ground(r.position)[a]
			var finish:=ground(r.end)[a]
			var cell_px:=absf(screen(Vector2.ONE)[a]-screen(Vector2.ZERO)[a])
			var step:=1
			while cell_px*step<42: step*=2
			for n in range(floori(start/step)*step,ceili(finish)+1,step):
				var v:=screen(Vector2.ONE*n)[a]-global_position[a]
				if v<lo[a]+BAND or v>hi[a]: continue
				var p:=Vector2(v,lo.y+BAND) if a==0 else Vector2(lo.x+BAND,v)
				draw_line(p,p-(Vector2.DOWN if a==0 else Vector2.RIGHT)*4,Color.SILVER)
				draw_string(ThemeDB.fallback_font,p+Vector2(2,-5) if a==0 else p+Vector2(-19,-2),str(n),HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color.WHITE)
		if shown:
			var guides:=items().duplicate()
			if axis>=0: guides.append([axis,cursor])
			for g in guides:
				if int(g[0])!=a: continue
				var v:=screen(Vector2.ONE*float(g[1]))[a]-global_position[a]
				if v<lo[a] or v>hi[a]: continue
				var p:=Vector2(v,lo.y+BAND*int(rulers)) if a==0 else Vector2(lo.x+BAND*int(rulers),v)
				draw_line(p,Vector2(v,hi.y) if a==0 else Vector2(hi.x,v),Color("#65cbdc"),1)

func input(event) -> bool:
	if not event is InputEventMouse: return false
	var r:=bounds()
	if not r.has_area(): axis=-1; return false
	var p:Vector2=event.position
	if axis>=0:
		if event is InputEventMouseMotion:
			cursor=roundf(ground(p)[axis])
			queue_redraw()
			return true
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			var next:=previous.duplicate(true)
			if index>=0: next.remove_at(index)
			if r.has_point(p) and (not rulers or (p.x-r.position.x>=BAND and p.y-r.position.y>=BAND)):
				next.append([axis,roundi(ground(p)[axis])])
			axis=-1
			edit(next)
			queue_redraw()
			return true
		return false
	if not r.has_point(p) or not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed: return false
	var hovered:Control=ed.get_viewport().gui_get_hovered_control()
	if hovered and hovered!=ed._map_space and not ed._map_space.is_ancestor_of(hovered): return false
	index=-1
	if rulers and p.y-r.position.y<BAND: axis=1
	elif rulers and p.x-r.position.x<BAND: axis=0
	elif shown and ed._height_ui.selected_id=="move":
		index=hit_guide(p)
		if index>=0:axis=int(items()[index][0])
	if axis<0: return false
	previous=items().duplicate(true)
	cursor=ground(p)[axis]
	return true

func assign(ref: WeakRef,values: Array) -> void:
	var doc=ref.get_ref()
	if not doc: return
	doc.guides=values.duplicate(true)
	queue_redraw()

func edit(next: Array) -> void:
	if ed.doc_i<0 or next==items(): return
	var doc:=weakref(ed.docs[ed.doc_i]) as WeakRef
	var undo:=assign.bind(doc,items().duplicate(true))
	assign(doc,next)
	ed.push_custom("ガイド",undo,assign.bind(doc,next))

func dialog() -> void:
	var d:=ConfirmationDialog.new()
	d.title="新しいガイド"
	var row:=HBoxContainer.new()
	d.add_child(row)
	var which:=OptionButton.new()
	which.add_item("縦")
	which.add_item("横")
	row.add_child(which)
	var number:SpinBox=ed._spin(0,maxi(ed.map.width,ed.map.height),0)
	row.add_child(number)
	d.confirmed.connect(func(): edit(items()+[[which.selected,int(number.value)]]))
	d.visibility_changed.connect(func(): if not d.visible: d.queue_free())
	ed._ui.add_child(d)
	d.popup_centered()

func menu() -> void:
	if ed.doc_i<0: return
	var popup:=PopupMenu.new()
	for label in ["新しいガイド（数字で）","地図の真ん中に","すべて消す"]: popup.add_item(label)
	popup.index_pressed.connect(func(i):
		if i==0: dialog()
		elif i==1: edit(items()+[[0,ed.map.width/2],[1,ed.map.height/2]])
		else: edit([]))
	ed._ui.add_child(popup)
	popup.popup_hide.connect(popup.queue_free)
	popup.position=DisplayServer.mouse_get_position()
	popup.popup()

# 斜め画面の定規はマスの二つの軸に沿わせる。
func draw_projected(node:CanvasItem,project:Callable,area:Rect2i,zoom:float) -> void:
	if not area.has_area():return
	var base:=Vector2(area.position)
	if ed.map.in_bounds(ed._hover):base=Vector2(ed._hover)
	else:base=Vector2(area.get_center())
	for axis_id in 2:
		if shown:
			for g in items():
				if int(g[0])!=axis_id:continue
				var ends:=projected_ends(g,area)
				node.draw_line(project.call(ends[0]),project.call(ends[1]),Color("#65cbdc"),1)
		if rulers:
			var spacing:=maxi(1,ceili(2/maxf(.01,zoom)))
			for k in range(-2,3):
				var cell:=base
				cell[axis_id]+=k*spacing
				if not area.has_point(Vector2i(cell)):continue
				var pos:Vector2=project.call(cell)
				node.draw_line(pos,pos+Vector2(0,-4),Color.SILVER,1)
				# 数字は、今さわっているマスの座標だけを「x 22」「y 15」と軸の名前つきで出す（#812）。
				# 前は前後のマスの番号も並べていて、何の数字か分からず筆の丸の上でちらついた。
				if k==0:
					var at:=pos+(Vector2(16,-18) if axis_id==0 else Vector2(16,-5))
					var text:=projected_label(axis_id,int(cell[axis_id]))
					node.draw_string_outline(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,11,3,Color(0,0,0,0.8))
					node.draw_string(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,11,AXIS_COLORS[axis_id])


const AXIS_COLORS:=[Color("#ff9e8a"),Color("#8fd0ff")]

# 斜め画面の定規の数字：どちらの軸の何マス目か。
static func projected_label(axis_id:int,value:int) -> String:
	return "%s %d"%["x" if axis_id==0 else "y",value]
