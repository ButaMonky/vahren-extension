# 左右の表示面。地図の高さ・地形画像を共有し、投影とカメラだけを個別に持つ。
extends Control

const MapBrush := preload("map_brush.gd")
const TopView := preload("top_view.gd")
const SHADER := preload("split_canvas.gdshader")
const OBJECT_EDGE_DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const OBJECT_EDGE_CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN, Vector2i.ZERO]
const OBJECT_EDGE_COLOR := Color("#e5e1c9")
var editor
var projection := "top"
var map_center := Vector2.ZERO
var zoom_value := 1.0
var active := false
var overlay_items := {}
var _ground := MultiMeshInstance2D.new()
var _auto_layer := preload("auto_objects_layer.gd").new()
var _marks := Node2D.new()
var _placed_objects := Node2D.new()
var _batch := MultiMesh.new()
var _runs:=MultiMesh.new()
var _run_update:=-1
var _material := ShaderMaterial.new()
var _source
var _world_center := Vector2.ZERO
var _area := Rect2i()
var _slice := Rect2i()
var _display := -1
var _grid := false
var _selected_texture: ImageTexture
var _show_selection := false
var _selection_bounds := Rect2i()
var _objects_key := []
var _object_runs: Array[Node2D] = []
var _animated_objects: Array[Dictionary] = []
var _scenery_frames := PackedStringArray()
var _animated_scenery: Array[Dictionary] = []
var _outline_zoom := 0.0
var _outline_points := PackedVector2Array()
var _brush_key := []
var _brush_paths: Array[PackedVector2Array] = []


func setup(ed, kind: String) -> void:
	editor = ed
	projection = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_material.shader = SHADER
	_batch.transform_format = MultiMesh.TRANSFORM_2D
	_runs.transform_format=MultiMesh.TRANSFORM_2D
	_runs.use_custom_data=true
	_ground.material = _material
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_ground)
	add_child(_auto_layer)
	add_child(_placed_objects)
	_placed_objects.draw.connect(_draw_objects)
	add_child(_marks)
	_marks.draw.connect(_draw_marks)


func set_camera(center: Vector2, zoom: float) -> void:
	map_center = center
	zoom_value = maxf(0.00001,zoom)


func set_active(on: bool) -> void:
	active = on


# 既存の世界原点はカメラ中心との差で相殺される。
func _world(p: Vector2, height: float) -> Vector2:
	if projection == "top": return p * editor.TOP_CELL
	return Vector2((p.x-p.y)*editor.tileset.tile_w*0.5,(p.x+p.y)*editor.tileset.tile_h*0.5-height*editor.view.step)


func _unproject(world: Vector2, height: float) -> Vector2:
	if projection == "top": return world / editor.TOP_CELL
	var difference := world.x / (float(editor.tileset.tile_w)*0.5)
	var total := (world.y+height*float(editor.view.step)) / (float(editor.tileset.tile_h)*0.5)
	return Vector2(total+difference,total-difference)*0.5


func project(point: Vector2, height: float) -> Vector2:
	return size*0.5 + (_world(point,height) - _world_center)*zoom_value


func _height(point: Vector2) -> float:
	if projection == "top": return 0.0
	var c := Vector2i(point.floor()).clamp(Vector2i.ZERO,Vector2i(editor.map.width-1,editor.map.height-1))
	return 0.0 if editor.map.is_void(c) else editor.map.h_at(c)


func project_ground(point: Vector2) -> Vector2:
	return project(point,_height(point))


# 大きな筆の輪郭も一列で投影し、斜めのときは各頂点の足場の高さを反映する。
func project_ground_line(points: PackedVector2Array) -> PackedVector2Array:
	var origin := size*0.5 - _world_center*zoom_value
	if projection == "top":
		var scale_xy: float = editor.TOP_CELL*zoom_value
		return Transform2D(Vector2(scale_xy,0),Vector2(0,scale_xy),origin) * points
	var half_x: float = editor.tileset.tile_w*0.5*zoom_value
	var half_y: float = editor.tileset.tile_h*0.5*zoom_value
	var line := Transform2D(Vector2(half_x,half_y),Vector2(-half_x,half_y),origin) * points
	var elevation: float = editor.view.step*zoom_value
	var heights: PackedInt32Array = editor.map.heights
	var holes: PackedByteArray = editor.map.void_cells
	var w: int = editor.map.width
	var h: int = editor.map.height
	for n in points.size():
		var i := clampi(floori(points[n].y),0,h-1)*w + clampi(floori(points[n].x),0,w-1)
		if holes.is_empty() or holes[i] == 0: line[n].y -= heights[i]*elevation
	return line


# 下見・ものさしからは通常画面と同じ地面投影の窓口を使う。
func _g(x: float, y: float) -> Vector2:
	return project_ground(Vector2(x,y))


# 正面から手前の地形を順に調べ、天面と崖を描いたのと同じマスへ戻す。
func ground_plane(local_px:Vector2) -> Vector2:
	return _unproject(_world_center+(local_px-size*.5)/zoom_value,0.0)

func ground(local_px: Vector2) -> Vector2:
	if editor == null or editor.map == null: return Vector2(-1,-1)
	var world := _world_center + (local_px-size*0.5)/zoom_value
	var floor_point := _unproject(world,0.0)
	if projection == "top": return floor_point
	var map = editor.map
	var rise: float = float(editor.view.step)/editor.tileset.tile_h
	var begin := maxf(0,maxf(-floor_point.x,-floor_point.y))
	var end := minf(255.0*rise,minf(map.width-floor_point.x,map.height-floor_point.y))
	var pos := floor_point + Vector2.ONE*end
	var cell := Vector2i(ceili(pos.x)-1,ceili(pos.y)-1)
	while end >= begin and map.in_bounds(cell):
		var back := maxf(begin,maxf(cell.x-floor_point.x,cell.y-floor_point.y))
		var surface: float = _height(Vector2(cell))*rise
		if surface+0.00001 >= back:
			var at := floor_point+Vector2.ONE*clampf(surface,back,end)
			return at.clamp(Vector2(cell),Vector2(cell+Vector2i.ONE)-Vector2(0.0001,0.0001))
		if back <= begin: break
		if cell.x-floor_point.x >= back: cell.x -= 1
		if cell.y-floor_point.y >= back: cell.y -= 1
		end = back
	return Vector2(-1,-1)


func pick(local_px: Vector2) -> Vector2i:
	var c := Vector2i(ground(local_px).floor())
	return c if editor != null and editor.map != null and editor.map.in_bounds(c) else Vector2i(-1,-1)


# 各画面の四隅と最大高度から、描画が必要なマスの保守的な範囲を求める。
func _visible_cells() -> Rect2i:
	var rect := Rect2(_unproject(_world_center,0),Vector2.ZERO)
	for p in [Vector2.ZERO, Vector2(size.x,0), size, Vector2(0,size.y)]:
		var world: Vector2 = _world_center+(p-size*0.5)/zoom_value
		rect = rect.expand(_unproject(world,0))
		if projection == "iso": rect = rect.expand(_unproject(world,255))
	var first := Vector2i(rect.position.floor())-Vector2i.ONE
	var end := Vector2i(rect.end.ceil())+Vector2i.ONE
	return Rect2i(first,end-first).intersection(Rect2i(0,0,editor.map.width,editor.map.height))


func _reserve(count: int) -> void:
	if _batch.instance_count >= count: return
	var capacity: int = mini(nearest_po2(count),editor.map.width*editor.map.height)
	_batch.instance_count = capacity
	var transforms := PackedFloat32Array()
	transforms.resize(capacity*8)
	for i in capacity:
		transforms[i*8] = 1.0
		transforms[i*8+5] = 1.0
	_batch.buffer = transforms


# 変化した地図は共有画像に一度だけ反映される。各画面は参照と表示範囲を更新する。
func sync() -> void:
	if editor == null or editor.map == null or not is_visible_in_tree(): return
	var shared = editor.overview
	if shared.source != editor.map or shared.height_texture == null: return
	if _source != shared.height_texture:
		_source = shared.height_texture
		_material.set_shader_parameter("elevation",shared.height_texture)
		_objects_key.clear()
		_ground.multimesh = _batch
		_batch.mesh = shared.multimesh.mesh
		_runs.mesh=_batch.mesh
		_run_update=-1
		_batch.custom_aabb = shared.multimesh.custom_aabb
		_material.set_shader_parameter("height_shift",shared.tile_shift)
		_material.set_shader_parameter("height_columns",shared.tile_cols)
		_material.set_shader_parameter("dimensions",Vector2i(editor.map.width,editor.map.height))
		_material.set_shader_parameter("iso",projection == "iso")
		_material.set_shader_parameter("tile_half",Vector2(editor.tileset.tile_w,editor.tileset.tile_h)*0.5)
		_material.set_shader_parameter("step_px",float(editor.view.step))
		_material.set_shader_parameter("top_cell",float(editor.TOP_CELL))
		_slice = Rect2i()
		var ext := float((editor.map.width+editor.map.height+512)*editor.tileset.tile_w)
		_batch.custom_aabb = AABB(Vector3(-ext,-ext,-1),Vector3(2*ext,2*ext,2))
		_runs.custom_aabb=_batch.custom_aabb
	var top_variants: bool = editor.map.has_tile_variants and TopView.display_for(editor,true) in ["terrain","terrain_flat"] and editor._height_ui.settings.top_surface == "effective"
	_material.set_shader_parameter("top_variant_art",top_variants)
	if projection == "iso" or top_variants: shared.art.bind(_material)
	var use_blend: bool = editor.map.show_terrain_blend and TopView.display_for(editor,projection == "top") in ["terrain","terrain_flat"]
	shared.blends.bind(_material,use_blend and (projection == "iso" or editor._height_ui.settings.top_surface == "effective"))
	_material.set_shader_parameter("terrain", shared.surface_texture(editor._height_ui.settings.top_surface if projection == "top" else "effective"))
	_world_center = _world(map_center,_height(map_center))
	_ground.scale = Vector2.ONE*zoom_value
	_ground.position = size*0.5-_world_center*zoom_value
	_auto_layer.sync(editor.view, projection == "top", editor.TOP_CELL, editor.revision, _ground.position, zoom_value)
	_sync_objects()
	_area = _visible_cells()
	var draw_slice := _area if projection == "iso" else Rect2i(0,0,1,1)
	var compact:bool=projection=="iso" and editor.map.width*editor.map.height>=131072 and maxi(editor.map.width,editor.map.height)<=2048
	if compact and (draw_slice!=_slice or shared.geometry_revision!=_run_update):
		var buf:PackedFloat32Array=editor.layer_stack.compositor().terrain_runs(shared.height_bytes,Vector2i(editor.map.width,editor.map.height),draw_slice)
		var count := buf.size()/12
		# 一筆で面の数が少し増減しても表示用メモリーを使い回す。
		var capacity := _runs.instance_count
		if count > capacity or count*2 < capacity:
			capacity = ceili(float(count)/128.0)*128
			if capacity != _runs.instance_count: _runs.instance_count = capacity
		if count > 0:
			buf.resize(capacity*12)
			_runs.buffer = buf
		_runs.visible_instance_count = count
		_ground.multimesh=_runs
		_material.set_shader_parameter("compact",true)
		_run_update=shared.geometry_revision
		_slice=draw_slice
	elif not compact and (draw_slice != _slice or _ground.multimesh!=_batch):
		_ground.multimesh=_batch
		_material.set_shader_parameter("compact",false)
		_slice = draw_slice
		var count := maxi(0,_slice.get_area())
		_reserve(count)
		_batch.visible_instance_count = count
		_material.set_shader_parameter("first_cell",_slice.position)
		_material.set_shader_parameter("visible_columns",maxi(1,_slice.size.x))
	var display := maxi(0, TopView.DISPLAY_MODES.find(TopView.display_for(editor, projection == "top")))
	if display != _display:
		_display = display
		_material.set_shader_parameter("display_mode",display)
	var grid: bool = (projection!="iso" or editor.mode!="height") and editor.view.show_grid and zoom_value*editor.TOP_CELL >= 6
	if grid != _grid:
		_grid = grid
		_material.set_shader_parameter("show_grid",grid)
	_material.set_shader_parameter("show_void",editor.show_void)
	shared.bind_marks(editor,_material)
	_sync_selection()
	_marks.queue_redraw()


# 二つの画面で同じ選択画像を共有し、マスクの作り直しは一度だけ行う。
func _sync_selection() -> void:
	var mask = editor.selection_ui.display_mask(editor)
	var on: bool = mask != null and mask.active and editor.selection_tool().selection_visible
	var quick:bool=editor.mode in ["height","terrain"] and editor.selection_extras.quick()
	if quick:
		var gpu=editor.selection_extras.mask_gpu
		gpu.sync(mask);gpu.bind(_material)
		_selection_bounds=gpu.bounds();on=on and _selection_bounds.has_area()
	elif on:
		var shared = editor.overview
		var cache: Dictionary = shared.get_meta("split_selection",{})
		if cache.get("mask") != mask or cache.get("revision",-1) != mask.revision:
			var img := Image.create_from_data(mask.dimensions.x,mask.dimensions.y,false,Image.FORMAT_RF,mask.values.to_byte_array())
			cache = {"mask":mask,"revision":mask.revision,"texture":ImageTexture.create_from_image(img),"bounds":mask.bounds()}
			shared.set_meta("split_selection",cache)
		_selection_bounds = cache.bounds
		if _selected_texture != cache.texture:
			_selected_texture = cache.texture
			_material.set_shader_parameter("selection_tex",_selected_texture)
		on = _selection_bounds.has_area()
	_material.set_shader_parameter("quick_mask",editor.mode in ["height","terrain"] and editor.selection_extras.quick())
	if on != _show_selection:
		_show_selection = on
		_material.set_shader_parameter("show_selection",on)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#22262b"))


# 既存の手描き下見はローカル画素で扱い、線幅を二重に拡大しない。
var TOP_CELL: int:
	get: return editor.TOP_CELL
var edge_slope:
	get: return editor.edge_slope
var display:=preload("map_overlay.gd").new()
var _projection_state:=[]
var data:
	get:return editor.data
var revision:int:
	get:return editor.revision
var layer_stack:
	get:return editor.layer_stack
var selection_mask:
	get:return editor.selection_mask
var overview:
	get:return editor.overview
var show_void:bool:
	get:return editor.show_void
var mask:PackedByteArray:
	get:return editor.mask
func visible_map_bounds() -> Rect2i:
	return _area
func corners(c:Vector2i) -> PackedFloat32Array:
	var h:=_height(Vector2(c))
	return PackedFloat32Array([h,h,h,h])
var camera := {"zoom":Vector2.ONE}
var map:
	get: return editor.map
var view_mode: String:
	get: return projection
var brush_diameter: int:
	get: return editor.brush_diameter
var symmetry_center: Vector2:
	get: return editor.symmetry_center
var _font: Font:
	get: return editor._font

func to_screen(x: float,y: float,height: float) -> Vector2:
	return project(Vector2(x,y),height)


func _rect_points(rect: Rect2i) -> PackedVector2Array:
	return PackedVector2Array([_g(rect.position.x,rect.position.y),_g(rect.end.x,rect.position.y),
			_g(rect.end.x,rect.end.y),_g(rect.position.x,rect.end.y),_g(rect.position.x,rect.position.y)])


func _draw_marks() -> void:
	if editor == null or editor.map == null or _source == null: return
	overlay_items = {"brush":PackedVector2Array(),"selection":PackedVector2Array(),"line":PackedVector2Array(),"gradient":PackedVector2Array()}
	_draw_markers()
	if editor.mode in ["object", "region", "gimmick"] and editor.tools[editor.tool_i].has_method("draw_projected_preview"):
		editor.tools[editor.tool_i].draw_projected_preview(_marks,self)
	editor.precision.grid.draw(editor,_marks,self,editor.precision)
	editor.precision.draw_marker(_marks,self)
	display.flags=editor.display.flags
	editor.footprint.draw(self,_marks)
	editor.edge_slope.draw(self,_marks)
	editor._height_ui.surface_preview.draw(editor,_marks,self)
	editor.layer_stack.groups.draw(self,_marks)
	if editor.mode in ["height","terrain"]:
		editor._draw_symmetry_axes(_marks,self)
		var tool=editor.tools[editor.tool_i]
		if tool.has_method("draw_projected_preview") and tool.uses_shape():tool.draw_projected_preview(_marks,self)
		if editor.selection_tool().pasting:editor.selection_tool().draw_paste_preview(_marks,self)
		if editor.mode=="height" and not editor.brush_tools.enabled(editor):editor.brush_tools.target(editor,_marks,self)
		editor.path_tool.draw(_marks,self)
		editor.selection_extras.draw(_marks,self)
		if editor._height_ui.selected_id in editor.transform_tools.IDS:editor.transform_tools.draw(_marks,self)
	if projection=="iso" and editor.mode in ["height","terrain"]:
		editor.guides.draw_projected(_marks,project_ground,_area,zoom_value)

	if _show_selection:
		overlay_items.selection = _rect_points(_selection_bounds)
	if editor.mode == "height":
		var extra = editor.paint_input.extra
		if extra.active_id == "gradient" and extra._start != extra._position:
			overlay_items.gradient = PackedVector2Array([project_ground(extra._start),project_ground(extra._position)])
			extra.draw_preview(_marks,self)
		var paint = editor.paint_input
		if editor.map.in_bounds(paint.guide) and editor.map.in_bounds(paint.anchor) and paint.guide != paint.anchor:
			overlay_items.line = PackedVector2Array([
				project_ground(Vector2(paint.anchor)+Vector2(.5,.5)),project_ground(Vector2(paint.guide)+Vector2(.5,.5))])
			_marks.draw_polyline(overlay_items.line,Color.BLACK,3)
			_marks.draw_polyline(overlay_items.line,Color.WHITE,1)
	if editor.mode in ["height","terrain"]: editor.selection_ui.draw_handles(_marks,editor,self)
	if not editor._ruler.result.is_empty():
		editor._ruler.draw(_marks,self)
	elif editor.map.in_bounds(editor._hover): _draw_brush()
	if editor._section.is_visible_in_tree(): _draw_section()


# 物を地面と同じ座標系に一度描き、移動中は描画面の変換だけ更新する。
func _sync_objects() -> void:
	_placed_objects.position = _ground.position
	_placed_objects.scale = _ground.scale
	# ギミックの記録終了は、編集の番号を進めず元の高さへ戻す。
	var recording := projection == "iso" and editor._recording != null
	var key := [map.get_instance_id(), editor.revision, map.objects.size(), editor.view._atlas, recording]
	var changed := key != _objects_key
	if changed:
		_objects_key = key
		if projection == "top":
			_build_object_outlines()
		_build_animated_objects()
	for row: Dictionary in _animated_objects:
		var frame_key: String = editor.view.ob_key(row.object)
		if frame_key != row.key:
			row.key = frame_key
			row.canvas.queue_redraw()
	if not _animated_scenery.is_empty():
		var frames := PackedStringArray()
		for ob: Dictionary in _animated_scenery:
			frames.append(editor.view.ob_key(ob))
		if frames != _scenery_frames:
			_scenery_frames = frames
			_auto_layer._fixed.queue_redraw()
	# 真上の線幅はズームしても画面の1ピクセルに揃える。
	if changed or (projection == "top" and _outline_zoom != zoom_value):
		_outline_zoom = zoom_value
		_placed_objects.queue_redraw()


# 外周の線をまとめて保持し、隣に同じ物のマスがある辺を除く。
func _build_object_outlines() -> void:
	var points := PackedVector2Array()
	for ob: Dictionary in map.objects:
		if ob.def.get("scenery", false):
			continue
		var cells: Array[Vector2i] = map.object_cells(ob)
		for cell: Vector2i in cells:
			for edge in OBJECT_EDGE_DIRS.size():
				if not cells.has(cell + OBJECT_EDGE_DIRS[edge]):
					points.append(Vector2(cell + OBJECT_EDGE_CORNERS[edge]) * editor.TOP_CELL)
					points.append(Vector2(cell + OBJECT_EDGE_CORNERS[edge + 1]) * editor.TOP_CELL)
	_outline_points = points


# 動く物だけに個別の描画面を持たせる。斜めの静止絵は、前後順を守って間のまとまりに置く。
func _build_animated_objects() -> void:
	for canvas: Node2D in _object_runs:
		_placed_objects.remove_child(canvas)
		canvas.queue_free()
	_object_runs.clear()
	_animated_objects.clear()
	_animated_scenery.clear()
	_scenery_frames.clear()
	if editor.view._loop_clips.is_empty():
		return
	var has_regular := false
	for ob: Dictionary in map.objects:
		if not editor.view.object_loop_active(ob): continue
		if ob.def.get("scenery", false):
			_animated_scenery.append(ob)
		else:
			has_regular = true
			if projection == "top":
				_add_object_run([ob], true)
	if not has_regular or projection == "top":
		return
	var still: Array = []
	for ob: Dictionary in _objects_by_depth():
		if editor.view.object_loop_active(ob):
			if not still.is_empty():
				_add_object_run(still, false)
				still = []
			_add_object_run([ob], true)
		else:
			still.append(ob)
	if not still.is_empty(): _add_object_run(still, false)


func _add_object_run(objects: Array, animates: bool) -> void:
	var canvas := Node2D.new()
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_placed_objects.add_child(canvas)
	_object_runs.append(canvas)
	canvas.draw.connect(_draw_object_run.bind(canvas, objects))
	if animates:
		_animated_objects.append({"canvas": canvas, "object": objects[0], "key": ""})


func _objects_by_depth() -> Array:
	var objects: Array = map.objects.duplicate()
	objects.sort_custom(func(a, b): return editor.view.object_depth_order(a) < editor.view.object_depth_order(b))
	return objects.filter(func(ob: Dictionary) -> bool: return not ob.def.get("scenery", false))


# 斜めでは元の足元、回転・倍率、素材と前後順を使い、画面端は親の切り抜きに任せる。
func _draw_objects() -> void:
	if editor == null or map == null or _objects_key.is_empty():
		return
	if projection == "top":
		if not _outline_points.is_empty():
			_placed_objects.draw_multiline(_outline_points, OBJECT_EDGE_COLOR, 1.0 / _outline_zoom)
		return
	if _object_runs.is_empty():
		_draw_object_run(_placed_objects, _objects_by_depth())


func _draw_object_run(canvas: CanvasItem, objects: Array) -> void:
	for ob: Dictionary in objects:
		var anchor: Array = ob.def.get("anchor", [0.5, 0.5])
		var posed := ob.has("prefab_pose")
		var point: Vector2 = map.object_plane_anchor(ob) if posed else Vector2(
			ob.x + ob.dx + anchor[0], ob.y + ob.dy + anchor[1])
		var elevation := _height(point) + float(ob.get("base", 0))
		if posed:
			elevation = editor.view.renderer.ground_at(point.x, point.y) + float(ob.get("base", 0)) + map.object_lift(ob)
		var cell_size: int = editor.TOP_CELL if projection == "top" else 0
		editor.view.draw_projected_object(canvas, ob, _world(point, elevation), 1.0, cell_size)


# 選択していない画面の筆先は水色にする。左右で同じ実効サイズと対称位置を表示する。
func _draw_brush() -> void:
	var tool = editor.tools[editor.tool_i]
	var id: String = editor._height_ui.selected_id
	if editor.mode in ["height","terrain"] and editor._height_ui.gimp_selection_active: return
	if editor.mode=="height" or editor.brush_tools.terrain_brush(editor):
		if editor.brush_tools.enabled(editor):
			_brush_paths.assign(editor.brush_tools.draw(editor,_marks,self))
			for path in _brush_paths:overlay_items.brush.append_array(path)
		return
	if not tool.uses_brush() or tool.uses_shape():return
	var opt:Dictionary={"shape":"round","angle":0.0,"aspect":1.0}
	var mirrors: Array[Vector2i] = [Vector2i.ZERO]
	if editor._uses_symmetry():
		if editor.symmetry_mode in ["left_right","four"]: mirrors.append(Vector2i.RIGHT)
		if editor.symmetry_mode in ["up_down","four"]: mirrors.append(Vector2i.DOWN)
		if editor.symmetry_mode == "four": mirrors.append(Vector2i.ONE)
	var key := [editor._hover,brush_diameter,opt.shape,opt.aspect,opt.angle,map_center,zoom_value,size,
		editor.symmetry_mode,symmetry_center,editor.revision if projection == "iso" else 0]
	if key != _brush_key:
		_brush_key = key
		_brush_paths.clear()
		var limit := Rect2i(0,0,map.width,map.height).grow(-ceili(brush_diameter*0.5))
		var cell_pixels: float = zoom_value*(editor.tileset.tile_h if projection == "iso" else editor.TOP_CELL)
		for mirror in mirrors:
			# 一マスが1.5画素未満なら階段一段より線の方が太い。地図端には正確な切り取りを残す。
			var smooth_round := cell_pixels < 1.5 and mirror == Vector2i.ZERO and limit.has_point(editor._hover)
			if opt.shape == "round" and is_equal_approx(opt.aspect,1.0) and not smooth_round:
				_brush_paths.append(MapBrush.outline(self,editor._hover,mirror))
			else:
				_brush_paths.append(_shape(opt,mirror,1.0))
				if opt.shape == "ring": _brush_paths.append(_shape(opt,mirror,0.5))
	var color := Color("#fff394") if active else Color("#74e5f5")
	for outline in _brush_paths:
		if outline.size() < 2: continue
		overlay_items.brush.append_array(outline)
		_marks.draw_polyline(outline,Color("#222222"),3.0)
		_marks.draw_polyline(outline,color,1.5)


func _shape(opt: Dictionary, mirror: Vector2i, radius_scale: float) -> PackedVector2Array:
	var radius := brush_diameter*0.5*radius_scale
	var axes := Vector2(minf(1.0,opt.aspect),1.0/maxf(1.0,opt.aspect))*radius
	var center := Vector2(editor._hover) + Vector2.ONE*(1.0 if brush_diameter%2 == 0 else .5)
	var axis := symmetry_center+Vector2(.5,.5)
	var reflect := Vector2(-1 if mirror.x else 1,-1 if mirror.y else 1)
	var vertices := PackedVector2Array()
	match opt.shape:
		"square": vertices = PackedVector2Array([Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)])
		"diamond": vertices = PackedVector2Array([Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN])
		_:
			for i in 120:
				var angle:=TAU*i/120.0
				var r:=1.0
				if opt.shape=="star": r=.7+.3*cos(5*(angle+PI/2))
				elif opt.shape=="rough": r=.78+.13*cos(13*angle)+.09*cos(23*angle)
				vertices.append(Vector2.from_angle(angle)*r)
	vertices.append(vertices[0])
	var projected := PackedVector2Array()
	for p in vertices:
		projected.append(project_ground(axis + (center-axis+(p*axes).rotated(deg_to_rad(opt.angle)))*reflect))
	var bounds := Rect2(projected[0],Vector2.ZERO)
	for p in projected: bounds = bounds.expand(p)
	var scale_factor := Vector2(maxf(1,8.0*radius_scale/maxf(.01,bounds.size.x)),maxf(1,8.0*radius_scale/maxf(.01,bounds.size.y)))
	for i in projected.size(): projected[i] = bounds.get_center() + (projected[i]-bounds.get_center())*scale_factor
	return projected


func _draw_section() -> void:
	var section = editor._section
	var path: Array[Vector2i] = section.cells()
	var points := PackedVector2Array()
	if section.band_width>0 and not path.is_empty():
		for strip in section._bands(path).values():
			for pair in strip:
				var cell:Vector2i=pair[0]
				if _area.has_point(cell):_marks.draw_colored_polygon(_rect_points(Rect2i(cell,Vector2i.ONE)).slice(0,4),Color(section.SECTION_COLOR,.04+.08*float(pair[1])))
	if projection == "top" and section.line_mode in ["row","column"] and path.size()>1:
		points = PackedVector2Array([Vector2(path[0])+Vector2(.5,.5), Vector2(path[-1])+Vector2(.5,.5)])
	else:
		points.resize(path.size())
		for i in path.size(): points[i] = Vector2(path[i])+Vector2(.5,.5)
	points = project_ground_line(points)
	if points.size() > 1:
		_marks.draw_polyline(points,section.SECTION_COLOR,3,true)
		section._draw_endpoint(_marks,points[0],"始",1.0,Vector2(-22,-5))
		section._draw_endpoint(_marks,points[-1],"終",1.0,Vector2(8,-5))
	elif map.in_bounds(section.line_a):
		section._draw_endpoint(_marks,project_ground(Vector2(section.line_a)+Vector2(.5,.5)),"始",1.0,Vector2(8,-5))
	var marker: Vector2i = section.map_marker_cell()
	if map.in_bounds(marker): _marks.draw_polyline(_rect_points(Rect2i(marker,Vector2i.ONE)),Color.WHITE,2)


func _draw_markers() -> void:
	for place in map.points:
		var p := project_ground(map.points[place])
		_marks.draw_circle(p,3,Color.GOLD)
		_marks.draw_string(_font,p+Vector2(5,-5),place,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.GOLD)
	for area in map.areas:
		var outline := _rect_points(map.areas[area])
		_marks.draw_polyline(outline,Color(1,.85,.3,.8),1.5)
		_marks.draw_string(_font,outline[0]+Vector2(3,13),area,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.GOLD)
	for zone in map.zones:
		var outline := PackedVector2Array()
		if zone.shape == "circle":
			for i in 49: outline.append(project_ground(zone.center+Vector2.from_angle(TAU*i/48.0)*float(zone.radius)))
		elif zone.has("rect"): outline = _rect_points(zone.rect)
		if outline.size() >= 2:
			var ink: Color = editor.view.effect_color(zone.effect)
			_marks.draw_polyline(outline,ink,1.5)
			_marks.draw_string(_font,outline[0]+Vector2(3,13),zone.name,HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
	for deploy in map.deploy:
		var outline := _rect_points(deploy.rect)
		_marks.draw_polyline(outline,Color(.7,.8,1,.8),1.5)
		_marks.draw_string(_font,outline[0]+Vector2(3,13),editor.deploy_caption(deploy),HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color(.7,.8,1))
