extends RefCounted

const Model:=preload("path_model.gd")
const ROOT:="res://assets/editor_icons/cursors/"
const HOTSPOT:=Vector2(2,2)
var current:="arrow"
var textures:={}
var pos:=Vector2(-100,-100)
var ctrl:=false
var shift:=false
var alt:=false
var refresh_key:Array=[]
var viewport_pos := Vector2.INF

# 絵を持たない形（Godot の標準の十字・移動）。docs/editor-cursor-rules.md の「点を打つ道具＝十字」など。
const SYSTEM_SHAPES := {"cross": Input.CURSOR_CROSS, "move": Input.CURSOR_MOVE}

func apply(id:String) -> void:
	if id==current:return
	current=id
	if id=="arrow" or SYSTEM_SHAPES.has(id):
		Input.set_custom_mouse_cursor(null)
		Input.set_default_cursor_shape(SYSTEM_SHAPES.get(id, Input.CURSOR_ARROW))
		return
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if not textures.has(id):
		var path := ROOT+id+".svg"
		var image := Image.new()
		# Windows のポインターへ直接渡し、切り替える度に GPU の読戻しを待つのを避ける。
		if not FileAccess.file_exists(path) or image.load_svg_from_string(FileAccess.get_file_as_string(path)) != OK:
			image = (load(path) as Texture2D).get_image()
		textures[id] = image
	var hotspot:Vector2={"path-node":Vector2(12,4),"path-handle":Vector2(16,16)}.get(id,HOTSPOT)
	Input.set_custom_mouse_cursor(textures[id],Input.CURSOR_ARROW,hotspot)

func event(ed,e:InputEvent) -> void:
	if e is InputEventMouse:pos=e.position
	if e is InputEventWithModifiers:
		ctrl=e.ctrl_pressed;shift=e.shift_pressed;alt=e.alt_pressed
		if e is InputEventKey:
			if e.keycode==KEY_CTRL:ctrl=e.pressed
			if e.keycode==KEY_SHIFT:shift=e.pressed
			if e.keycode==KEY_ALT:alt=e.pressed
		refresh_key.clear()
		update(ed)

# フォーカス復帰やワープで移動イベントが省略されても、次のクリック前にカーソルを切り替える。
func poll(ed) -> void:
	var at: Vector2 = ed.get_viewport().get_mouse_position()
	if at != viewport_pos:
		viewport_pos = at
		pos = at
	update(ed)

func update(ed) -> void:
	if ed.map != null and ed.mode == "object" and ed.tool_i == ed._tool_numbers.get("tool_object",-1):
		var tool = ed.tools[ed.tool_i]
		if tool.mode == tool.Mode.SELECT:
			var hit: bool = tool.object_selection.hover(ed,pos)
			apply("section-hand" if hit and ed._height_ui.settings.tool_cursors else "arrow")
			refresh_key.clear()
			return
		# 置く・消す・並べる型は十字、動かす型は移動の矢印（地図の上で、マスの中のときだけ）。
		apply(object_tool_cursor(ed, tool) if ed._height_ui.settings.tool_cursors else "arrow")
		refresh_key.clear()
		return
	if ed.map==null or ed.mode not in ["height","terrain"] or ed._height_ui==null or not ed._height_ui.settings.tool_cursors:
		apply("arrow");refresh_key.clear();return
	var id:String=ed._height_ui.selected_id
	var stack=ed.layer_stack
	if stack.layers.is_empty():apply("arrow");return
	var state:=[pos,ctrl,shift,alt,id,ed.map,ed.revision,ed.view_mode,ed.camera.position,ed.camera.zoom,stack.selected,stack.layers[stack.selected].lock_content,ed.selection_ui.mode,ed.selection_ui.rect,ed.split_view.enabled,ed.get_viewport().gui_get_hovered_control()]
	if id in ed.path_tool.TOOL_IDS:
		var path=ed.path_tool
		state.append_array([path.selected,path.line_index,path.tool_mode,path.drag,path.active().get("visible",false)])
	if state==refresh_key:return
	refresh_key=state
	apply(resolve(ed,id))

func object_tool_cursor(ed, tool) -> String:
	if not ed._map_space.get_global_rect().has_point(pos): return "arrow"
	# 地図が動きを受け取ると欄の「乗せた物」が古いままのことがあるので、本当にその上にあるかも確かめる。
	var over = ed.get_viewport().gui_get_hovered_control()
	if over and over != ed._map_space and not ed._map_space.is_ancestor_of(over) and over.get_global_rect().has_point(pos): return "arrow"
	if ed.minimap.visible and ed.minimap.get_global_rect().has_point(pos): return "arrow"
	var cell: Vector2i
	if ed.split_view.enabled:
		var kind: String = ed.split_view.kind_at(pos)
		if kind == "": return "arrow"
		var pane = ed.split_view.pane(kind)
		cell = pane.pick(pos - pane.global_position)
	else:
		cell = ed.ground_cell_at(ed.get_canvas_transform().affine_inverse() * pos)
	if not ed.map.in_bounds(cell): return "arrow"
	return "move" if tool.mode == tool.Mode.MOVE else "cross"

func resolve(ed,id:String) -> String:
	var section=ed._section
	if section.is_visible_in_tree() and section.get_global_rect().has_point(pos):
		if section._occupied_plot_index(pos-section.global_position)>=0:return "section-hand"
		return "arrow"
	if not ed._map_space.get_global_rect().has_point(pos):return "arrow"
	var over=ed.get_viewport().gui_get_hovered_control()
	if over and over!=ed._map_space and not ed._map_space.is_ancestor_of(over):return "arrow"
	if ed.minimap.visible and ed.minimap.get_global_rect().has_point(pos):return "arrow"
	var pane=null
	var cell:Vector2i
	if ed.split_view.enabled:
		var kind:String=ed.split_view.kind_at(pos)
		if kind=="":return "arrow"
		pane=ed.split_view.pane(kind)
		cell=pane.pick(pos-pane.global_position)
	else:cell=ed.ground_cell_at(ed.get_canvas_transform().affine_inverse()*pos)
	var project:=func(p:Vector2)->Vector2:
		return ed.screen_at_ground(p) if pane==null else pane.global_position+pane.project_ground(p)
	if section.is_visible_in_tree() and section.line_mode=="line":
		for c:Vector2i in [section.line_a,section.line_b]:
			if ed.map.in_bounds(c) and pos.distance_to(project.call(Vector2(c)+Vector2.ONE*.5))<=8:return "section-hand"
	if id=="move":
		var guide:int=ed.guides.hit_guide(pos)
		if guide>=0:return "guide-horizontal" if int(ed.guides.items()[guide][0])==0 else "guide-vertical"
	if id in ed.path_tool.TOOL_IDS:
		var path=ed.path_tool
		if path.drag=="node":return "path-node"
		if path.drag=="handle":return "path-handle"
		if path.drag=="path":return "move-hand"
		var control:Vector3i=path.visible_control_at(pos,project)
		if control.x>=0:
			if alt or path.tool_mode==2:return "move-hand"
			if ctrl and shift:return "path-delete"
			if ctrl and control.y==0 and control.z==0 and path.active().lines[control.x].nodes.size()>=3:return "path-close"
			return "path-handle" if control.z>0 else "path-node"
		if not ed.map.in_bounds(cell):return "arrow"
		if alt or path.tool_mode==2:return "move-hand"
		if path.line_index<0 or path.active().get("lines",[]).is_empty():return "path-add"
		return "path-insert" if path.on_line(path.current_line(),pos,pane) else "path-add"
	if not ed.map.in_bounds(cell):return "move-forbid" if id=="move" else "arrow"
	if ed._height_ui.gimp_selection_active:
		var ui=ed.selection_ui
		if id in ["rect","ellipse"] and ui.rect.has_area() and not (ctrl or shift or alt):
			for i in ui.DIRECTIONS.size():
				var p:=Vector2(ui.rect.position)+(Vector2(ui.DIRECTIONS[i])+Vector2.ONE)*.5*Vector2(ui.rect.size)
				if pos.distance_to(project.call(p))<8:return "select-"+["nw","vertical","ne","horizontal","nw","vertical","ne","horizontal"][i]
		if (alt or (id in ["rect","ellipse"] and ui.rect.has_point(cell) and not ctrl and not shift and ui.mode=="replace")) and ed.selection_weight(cell)>0 and ed.selection_mask.active:return "select-move"
		return "select-"+("intersect" if shift and ctrl else "add" if shift else "subtract" if ctrl else ui.mode)
	if id=="move":
		var mode:int=ed.layer_ops.move_mode
		if shift:mode=0 if mode==1 else 1
		if alt or mode==2:return "move-hand" if ed.selection_mask.active and ed.selection_weight(cell)>0 else "move-forbid"
		var k:int=ed.layer_ops.hit(ed,cell) if mode==0 else ed.layer_stack.selected
		return "move-hand" if k>0 and not ed.layer_stack.layers[k].lock_position else "move-forbid"
	if id in ed.transform_tools.IDS:
		var tr=ed.transform_tools
		if id=="unified" and tr.quad.size()==4:
			for i in 4:
				if pos.distance_to(project.call(tr.quad[i]))<15:return "transform-scale"
				if pos.distance_to(project.call(tr.quad[i].lerp(tr.quad[(i+1)%4],.5)))<15:return "transform-shear"
			return "transform-move" if Geometry2D.is_point_in_polygon(Vector2(cell)+Vector2.ONE*.5,tr.quad) else "transform-rotate"
		return "transform-"+str({"unified":"scale","rotate":"rotate","scale":"scale","shear":"shear","flip":"scale","perspective":"perspective","transform3d":"rotate","handles":"pin"}[id])
	if id=="edge_slope":return "paint-brush" if ed.edge_slope.method==1 else "edge-edge"
	if id in ["footprint","mask","fix"]:return "paint-brush"
	if id in ["ramp","terrace","ruler","shape"]:return "paint-line"
	if id=="scissors":return "select-replace"
	if id=="pick":return "paint-dropper"
	if id in ed.paint_input.TARGET_TOOLS or id in ed.more_paint.IDS or id=="eraser":
		if ed.layer_stack.layers[ed.layer_stack.selected].lock_content:return "paint-forbid"
		return "paint-dropper" if ctrl else "paint-line" if shift else "paint-brush"
	return "arrow"

static func path_hit(line:Dictionary,at:Vector2,project:Callable,handles:bool) -> Vector2i:
	var result:=Vector2i(-1,0)
	var best:=9.
	for i in line.nodes.size():
		var n:Array=line.nodes[i]
		for part in ([0,2,4] if handles else [0]):
			var p:=Model.grip(line,i,part) if part else Model.point(n)
			var d:=at.distance_to(project.call(p))
			# 細い取っ手の周りには、線上へ点を挿入する余地を残す。
			if d<best and (part==0 or d<=5.):result=Vector2i(i,part);best=d
	return result
