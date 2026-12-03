extends "height_adjust.gd"

var ground:=PackedInt32Array()
var width:=0
var terrain_ids: Array=[]
var target_index:=0
var longitudinal:Chart
var terrain_path := false
var previous_bottom_panel: Control
var width_editor:Chart
var soft_editor:Chart
var loading_tracks:=false
const PathModel:=preload("path_model.gd")
var station_label:=Label.new()
var height_controls:=VBoxContainer.new()
var tracks_panel
var edited_profiles:Dictionary={}
var footprint_key:Array=[]
var terrain_stations:=PackedFloat32Array()
# 作図・幅が同じ下見では、測点と各マスへの距離をそのまま使う。
const Footprint:=preload("path_footprint.gd")
var footprint:=Footprint.new()
var line_lengths:=PackedFloat64Array()
var line_offsets:=PackedInt32Array()
var empty_layer:Dictionary={}
var preview_dirty:=Rect2i()
var preview_painted:=false
var preview_top := false
var preview_cells: Array[Vector2i] = []

func selected_line() -> Dictionary:
	var lines:Array=ed.path_tool.active().get("lines",[])
	return {} if lines.is_empty() else lines[clampi(ed.path_tool.line_index,0,lines.size()-1)]

# 高さの二つの基準には、それぞれの曲線と範囲を持たせる。
func height_key() -> String:
	return "relative_height" if opts.get("relative",false) else "absolute_height"

# 未編集の道幅・ぼかしは、従来の一つの値を両端に使う。
func track_range(id:String) -> Vector2:
	var line:=selected_line()
	if id=="height":
		var relative:=bool(opts.get("relative",false))
		var fallback:=PathModel.height_range(line,relative)
		return PathModel.saved_range(edited_profiles.get(height_key()+"_range"),fallback,-255. if relative else 0.,255.)
	var key:=measure_key(id)+"_range"
	var fixed:=float(opts.get(id,6. if id=="width" else 1.))
	return PathModel.saved_range(edited_profiles.get(key,line.get(key)),Vector2(fixed,fixed),0.,128. if id=="width" else 64.)

# 正規化した形は維持し、値への換算だけを変更する。
func set_track_range(id:String,lo:float,hi:float) -> void:
	var low:=-255. if id=="height" and opts.get("relative",false) else 0.
	var high:=255. if id=="height" else (128. if id=="width" else 64.)
	var limits:=PathModel.saved_range([lo,hi],track_range(id),low,high)
	var key:=height_key() if id=="height" else measure_key(id)
	edited_profiles[key+"_range"]=[limits.x,limits.y]
	schedule()

# 曲線の変更は下見の中で保持し、適用時だけ元の線に記録する。
func track_curve_changed(id:String) -> void:
	if loading_tracks:return
	var editor:Chart=longitudinal if id=="height" else (width_editor if id=="width" else soft_editor)
	var key:=height_key() if id=="height" else measure_key(id)+"_curve"
	edited_profiles[key]=editor.curve.to_dict()
	schedule()

# 地図上の目盛りにも、実際の高さ計算と同じ換算を返す。
func sample_profile_height(t:float,ground_height:float) -> float:
	var limits:=track_range("height")
	var h:=lerpf(limits.x,limits.y,longitudinal.curve.sample(t))
	return clampf(ground_height+h if opts.get("relative",false) else h,0,255)

# 幅・ぼかしの縦断を開き、くり返しの長さを実際の線に合わせる。
func load_measure_curve(id:String,editor:Chart,line:Dictionary,length:float) -> void:
	var key:=measure_key(id)+"_curve"
	editor.curve=Curve01.new()
	var saved=edited_profiles.get(key,line.get(key))
	if saved is Dictionary:editor.curve.from_dict(saved)
	editor.curve.span_cells=maxf(1.,length)
	var changed:=track_curve_changed.bind(id)
	if not editor.changed.is_connected(changed):editor.changed.connect(changed)
	editor.update_curve()

func measure_key(id:String) -> String:
	return "terrain_width" if terrain_path and id=="width" else id

func load_profile() -> void:
	var line:=selected_line()
	if line.is_empty():return
	if terrain_path:
		loading_tracks=true
		load_measure_curve("width",width_editor,line,PathModel.curve(line).get_baked_length())
		loading_tracks=false
		return
	var relative:bool=opts.get("relative",false)
	var key:=height_key()
	loading_tracks=true
	longitudinal.precision.relative=relative
	longitudinal.curve=PathModel.profile(line,level_at,relative)
	if edited_profiles.has(key):longitudinal.curve.from_dict(edited_profiles[key])
	var length:=PathModel.curve(line).get_baked_length()
	station_label.text="始点 0 ～ 終点 %.1f マス"%length
	if width_editor!=null:
		load_measure_curve("width",width_editor,line,length)
		load_measure_curve("soft",soft_editor,line,length)
	else:
		var limits:=track_range("height")
		longitudinal.precision.range_override=limits
		station_label.text+="　高さ %s ～ %s"%[String.num(limits.x),String.num(limits.y)]
	longitudinal.update_curve()
	loading_tracks=false
	track_curve_changed("height")


static func show_for(editor,height_mode:=false) -> void:
	if is_instance_valid(editor.path_tool.profile_window) and editor.path_tool.profile_window.active:
		return
	if editor.path_tool.active().is_empty() or editor.layer_stack.locked(editor): return
	var d=load("res://scripts/editor/path_carve.gd").new()
	editor.add_child(d)
	d.set_process(false)
	d.terrain_path = height_mode and editor.mode == "terrain"
	if not d.terrain_path: d.longitudinal=Chart.new()
	d.ground=editor.map.heights.duplicate()
	d.width=editor.map.width
	if height_mode:
		d.width_editor=Chart.new()
		if not d.terrain_path: d.soft_editor=Chart.new()
	if height_mode and not d.terrain_path:
		# 地形パスや単独の曲線調整には適用せず、高さパスの各曲線でだけ使う。
		for curve_editor: Chart in [d.longitudinal, d.width_editor, d.soft_editor, d.chart]:
			curve_editor.show_point_cursor = true
	d.defer_histogram=height_mode
	var title_text := "パスで地形を塗る" if d.terrain_path else ("パスで高さを決める" if height_mode else "パスに沿って彫る")
	d.setup(editor,title_text,{"new":not d.terrain_path,"road":not height_mode,"mode":3 if height_mode else 0},false)


func choice(caption: String,names: Array,key: String) -> OptionButton:
	var row:=HBoxContainer.new()
	panel.add_child(row)
	row.add_child(ed.make_label(caption))
	var menu:=OptionButton.new()
	for item in names: menu.add_item(item)
	row.add_child(menu)
	menu.item_selected.connect(func(i): opts[key]=i; schedule())
	return menu

func preset(i: int) -> void:
	var shapes: Array=[
		[Vector2(0,1),Vector2(0.6,0.85),Vector2(1,0)],
		[Vector2(0,1),Vector2(1,0)],
		[Vector2(0,1),Vector2(0.999,1),Vector2(1,0)],
		[Vector2(0,1),Vector2(0.6,1),Vector2(1,0)]]
	var points:=PackedVector2Array(shapes[i])
	var flags:=PackedByteArray()
	flags.resize(points.size())
	if action=="パスで高さを決める":
		chart.curve.handles.clear()
		if i==2:
			# 路面の内側は一定。縁には水平な取っ手のベジェを使い、あとから自由に編集できる。
			points=PackedVector2Array([Vector2(0,1),Vector2(1,0)])
			flags=PackedByteArray([1,1])
	chart.curve.configure(points,flags)
	if action=="パスで高さを決める" and i==2:
		chart.curve.set_control(0,1,Vector2(1.0/3.0,1))
		chart.curve.set_control(1,-1,Vector2(2.0/3.0,0))
	chart.update_curve()
	schedule()

func build() -> void:
	if terrain_path or action=="パスで高さを決める":height_form();return
	var profiles:=choice("断面",["U 字","V 字","平ら（道）","台形"],"profile")
	profiles.item_selected.connect(preset)
	preset(0)
	chart.changed.connect(schedule)
	spin("幅（マス）","width",6,1,128)
	spin("深さ／高さ","depth",-8,-255,255)
	spin("縁をなじませる幅","soft",1,0,64,0.1)
	var height_mode:=choice("高さの決め方",["地面に沿う","平らにならす","下流へ下げる","曲線で決める（縦断）"],"mode")
	var drop:=spin("下がる量の最小値","drop",1,1,255)
	drop.get_parent().hide()
	panel.add_child(height_controls)
	build_longitudinal()
	height_controls.hide()
	height_mode.item_selected.connect(func(i):
		drop.get_parent().visible=i==2
		height_controls.visible=i==3
		if i==3:load_profile())
	if opts.get("mode",0)==3:
		height_mode.select(3);height_controls.show();load_profile()
	toggle("道の段差をなめらかにする","road")
	if ed.mode!="height": build_terrain()
	toggle("新しいレイヤーに作る","new")

# 縦断専用の編集面では測点・高さの基準を一行にまとめ、曲線の表示領域を確保する。
func build_longitudinal(docked := false) -> void:
	if docked:
		tracks_panel = preload("path_tracks_panel.gd").new()
		height_controls.add_child(tracks_panel)
		tracks_panel.setup(self)
		if terrain_path:
			var row: Control = ed._height_ui.add_target_cube(tracks_panel.header)
			tracks_panel.header.move_child(row, 0)
			ed._height_ui.terrain_target_changed.connect(schedule)
		else:
			longitudinal.changed.connect(track_curve_changed.bind("height"))
		return
	var controls: Container = height_controls
	controls.add_child(station_label)
	height_controls.add_child(longitudinal)
	var relative:=OptionButton.new()
	relative.add_item("絶対");relative.add_item("相対")
	controls.add_child(relative)
	relative.item_selected.connect(func(i):opts.relative=bool(i);load_profile();schedule())
	longitudinal.changed.connect(func():
		edited_profiles["relative_height" if opts.get("relative",false) else "absolute_height"]=longitudinal.curve.to_dict()
		schedule())
	var align:=Button.new()
	align.text="パスの点の位置に曲線の点を合わせる"
	controls.add_child(align)
	align.pressed.connect(func():
		var line:=selected_line()
		for i in line.get("nodes",[]).size():
			var t:=preload("path_model.gd").station(line,i)
			preload("path_model.gd").profile_point(longitudinal.curve,t,longitudinal.curve.sample(t))
		longitudinal.update_curve())

func build_terrain() -> void:
	toggle("地形も塗る","paint")
	terrain_ids=ed.terrain_ids()
	var selector:=choice("地形",terrain_ids,"terrain")
	var terrain_width:=spin("地形を塗る幅","terrain_width",2,1,128)
	var paint:CheckButton=panel.get_child(selector.get_parent().get_index()-1)
	selector.get_parent().hide()
	terrain_width.get_parent().hide()
	paint.toggled.connect(func(v): selector.get_parent().visible=v; terrain_width.get_parent().visible=v)

func heading(text:String, parent:Container = null) -> void:
	var label:=Label.new();label.text=text;label.add_theme_font_size_override("font_size",18)
	if parent == null: parent = panel
	parent.add_child(label)

# 縦断の下見中は他の編集を止め、地図のすぐ下にあるドックを編集面に使う。
func show_form() -> void:
	if not terrain_path and action != "パスで高さを決める":
		super.show_form()
		return
	exclusive = false
	transient = true
	popup_window = false
	if terrain_path:
		for child in ed._bottom_dock.get_children():
			if child.is_visible_in_tree(): previous_bottom_panel=child; break
		ed.set_bottom_panel(null)
		ed._bottom_dock.show()
	else:
		ed.set_bottom_panel(ed._section)
		ed._section._choose_mode("path")
	borderless = true
	unresizable = true
	theme = ed._ui.theme
	if not is_embedded():
		content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_ok_button().text = "適用"
	get_cancel_button().text = "キャンセル"
	ed._bottom_dock.item_rect_changed.connect(fit_height_form)
	ed.get_window().size_changed.connect(fit_height_form, CONNECT_DEFERRED)
	fit_height_form()
	show()
	# 独立した窓では親の移動だけで画面上の座標が変わる。
	set_process(not is_embedded())

# ドックの実寸を使い、画面の倍率・ウィンドウ枠・余白を二重に数えない。
func fit_height_form() -> void:
	if not active: return
	var dock: Control = ed._bottom_dock
	var bounds := dock.get_screen_transform() * Rect2(Vector2.ZERO, dock.size)
	var origin := Vector2i(bounds.position.round())
	var extent := Vector2i(bounds.end.round()) - origin
	if extent.x <= 0 or extent.y <= 0: return
	var logical_size := Vector2i(dock.size.round())
	if not is_embedded() and content_scale_size != logical_size:
		content_scale_size = logical_size
	if position != origin: position = origin
	if size != extent: size = extent

# 親が別画面に移動した場合も縦断の位置を合わせる。
func _process(_delta: float) -> void:
	fit_height_form()

func height_form() -> void:
	var outer:=panel
	outer.remove_child(chart)
	outer.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var columns:=HBoxContainer.new()
	columns.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical=Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",16)
	outer.add_child(columns)
	if not terrain_path: longitudinal.height_waves=true
	height_controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	columns.add_child(height_controls)
	build_longitudinal(true)
	load_profile()
	tracks_panel.sync_controls()
	if terrain_path:
		# この道具は高さ・断面を持たず、現在のレイヤーの地形だけを書き替える。
		chart.free()
		ed.path_tool.profile_window=self
		return
	var scroll:=ScrollContainer.new()
	scroll.custom_minimum_size.x=256
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(scroll)
	panel=VBoxContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(panel)
	heading("断面の形")
	var profiles:=choice("形",["U 字","V 字","平ら（道）","台形"],"profile")
	profiles.item_selected.connect(preset)
	toggle("新しいレイヤーに作る","new")
	var edit_shape:=CheckButton.new()
	edit_shape.text="断面の曲線を編集"
	panel.add_child(edit_shape)
	# 断面は縦断と同じ広い編集欄を使い、横の設定と確定ボタンは動かさない。
	tracks_panel.editors_box.add_child(chart)
	chart.hide()
	edit_shape.toggled.connect(func(shown):
		if shown:prepare_histogram()
		tracks_panel.show_section(shown)
		chart.visible=shown)
	preset(0)
	chart.changed.connect(schedule)
	panel=outer
	ed.path_tool.profile_window=self

func level_at(p: Vector2) -> int:
	var c:=Vector2i(p.floor()).clamp(Vector2i.ZERO,Vector2i(width-1,ground.size()/width-1))
	return ground[c.y*width+c.x]

func refresh() -> void:
	queued=false
	if not active:return
	var s=ed.layer_stack
	# 滝のある地形を直前の下見で変えていても、次の縦面は元の地図から拾う。
	if terrain_path:
		var target = ed._height_ui.terrain_target
		if preview_top and target.side and preview_dirty.has_area():
			s._structure(ed, source, index, preview_dirty, true, true)
		preview_top = target.top
	var fresh:=bool(opts.get("new",true))
	var height_only:=action=="パスで高さを決める"
	var flat_road:=height_only and int(opts.get("profile",0))==2
	var layer_name:="道" if flat_road else ("川" if opts.get("depth",-8)<0 else "土手")
	var next_index:=index+1 if fresh else index
	var same_slot:bool=target_index==next_index and target_index<s.layers.size() and is_same(s.layers[target_index],result)
	if fresh and empty_layer.is_empty():empty_layer=s.sheet(layer_name,Vector2i(width,ground.size()/width))
	# 空の地形配列を下見間で共有し、編集する配列は適用前に複製する。
	if terrain_path: result = ed._height_ui.terrain_target.editable_layer(source[index])
	elif fresh:
		result=empty_layer.duplicate()
		result.name=layer_name
	else: result=source[index].duplicate()
	var lines:Array=ed.path_tool.active().get("lines",[])
	if height_only or terrain_path:
		var line:=selected_line()
		lines=[] if line.is_empty() else [line]
	var mode:=3 if height_only else int(opts.get("mode",0))
	var radius:=float(opts.get("width",6))*.5
	var soft:=float(opts.get("soft",1))
	var extent:=radius*2 if mode==3 else radius+soft
	if height_only or terrain_path:extent=track_range("width").y
	var bounds:=Rect2i(result.offset,result.size).intersection(Rect2i(0,0,width,ground.size()/width))
	var clip:=ceili(radius+soft) if not (height_only or terrain_path) and mode==3 and ceili(radius+soft)<ceili(extent) else -1
	cache_stations(lines,extent+0.25 if terrain_path else extent,bounds,clip)
	var paint:bool=ed.mode!="height" and not height_only and bool(opts.get("paint",false))
	var changes_terrain:=terrain_path or paint or (not height_only and not fresh and bool(result.has_terrain))
	if terrain_path: apply_terrain_width()
	else: apply_stations(lines,mode,radius,soft,fresh,height_only,paint)
	var dirty:=footprint.area
	if preview_dirty.has_area():dirty=dirty.merge(preview_dirty) if dirty.has_area() else preview_dirty
	var items:=source.duplicate()
	target_index=next_index
	if fresh:items.insert(target_index,result)
	else:items[index]=result
	s._structure(ed,items,target_index,dirty,changes_terrain or preview_painted,same_slot)
	if terrain_path: ed._height_ui.surface_preview.set_cells(ed, preview_cells)
	if same_slot:s.layer_preview.emit(result)
	preview_dirty=footprint.area
	preview_painted=changes_terrain

# マスの中心で片幅を判定して地形だけを置く。高さとその影響度は共有したまま。
func apply_terrain_width() -> void:
	preview_cells.clear()
	var target = ed._height_ui.terrain_target
	var selected: String = ed.tools[ed._tool_numbers.tool_terrain].current
	var limits := track_range("width")
	for i in footprint.cells.size():
		var cell:=footprint.cells[i]
		var half_width:=sample_road_measures(terrain_stations[i],limits,Vector2.ZERO).x
		if half_width<=0 or footprint.distances[i]>half_width:continue
		if ed.map.is_void(cell) or ed.selection_weight(cell)<0.5:continue
		var k:int=ed.map.idx(cell)
		if ed.mask_enabled and k<ed.mask.size() and ed.mask[k]==1:continue
		target.write_layer(ed, result, cell, selected)
		if target.side: preview_cells.append(cell)

# 複数の線が重なる場合も、すべての測点の中で一番近い点を選ぶ。
func cache_stations(lines:Array,extent:float,bounds:Rect2i,clip:=-1) -> void:
	var key:=[extent,bounds,clip]
	for line:Dictionary in lines:key.append([line.nodes,line.closed,line.get("pattern",{})])
	if key==footprint_key:return
	footprint_key=key.duplicate(true)
	footprint=Footprint.new()
	line_offsets.clear()
	line_lengths.clear()
	for line:Dictionary in lines:
		line_offsets.append(footprint.stations.size())
		var curve:=preload("path_model.gd").curve(line)
		line_lengths.append(curve.get_baked_length())
		footprint.add_curve(curve)
	line_offsets.append(footprint.stations.size())
	if clip>=0:footprint.raster_clipped(extent,bounds,clip)
	else:footprint.raster(extent,bounds)
	# 半マス間隔の候補から、マス中心と線分の距離を求める。曲線を描き直さない限り再利用する。
	if terrain_path and not lines.is_empty():
		var path:Curve2D=ed.path_tool.geometry(lines[0]).curve
		var length:=path.get_baked_length()
		terrain_stations.resize(footprint.cells.size())
		for i in footprint.cells.size():
			var center:=Vector2(footprint.cells[i])+Vector2.ONE*0.5
			var offset:=path.get_closest_offset(center)
			terrain_stations[i]=offset/length
			footprint.distances[i]=center.distance_to(path.sample_baked(offset))

# 縦断と勾配制限は測点ごとに一度だけ計算し、同じ測点のマスに配る。
func station_heights(lines:Array,mode:int,height_only:bool) -> PackedFloat64Array:
	var stations:=footprint.stations
	var heights:=PackedFloat64Array()
	heights.resize(stations.size())
	var relative:=bool(opts.get("relative",false))
	var road:=not height_only and bool(opts.get("road",true))
	var step_limit:=float(ed.map.movement_limits("foot").x) if road else 0.
	var current:=selected_line()
	for k in lines.size():
		var start:=line_offsets[k]
		var end:=line_offsets[k+1]-1
		if end<=start:continue
		var line:Dictionary=lines[k]
		var shape=longitudinal.curve
		var limits:=Vector2.ZERO
		if mode==3:
			if is_same(line,current):
				limits=track_range("height")
			else:
				shape=PathModel.profile(line,level_at,relative)
				limits=PathModel.height_range(line,relative)
		var first:=level_at(stations[start])
		var final:=level_at(stations[end])
		if mode==2:final=mini(final,first-int(opts.get("drop",1)))
		var last:=float(first)
		var limit:=step_limit*line_lengths[k]/(end-start) if road else 0.
		for j in range(start,end+1):
			var t:=float(j-start)/(end-start)
			var h:=float(level_at(stations[j]))
			match mode:
				1:h=lerpf(first,final,t)
				2:h=minf(last,lerpf(first,final,t))
				3:
					var value:=lerpf(limits.x,limits.y,shape.sample(t))
					h=h+value if relative else value
			if road and j>start:h=clampf(h,last-limit,last+limit)
			heights[j]=h
			last=h
	return heights

# 地形への適用と地図上の境界線で、同じ片側の幅とぼかし幅を使う。
func sample_road_measures(t:float,widths:Vector2,feathers:Vector2) -> Vector2:
	var w:=widths.x if widths.x==widths.y else lerpf(widths.x,widths.y,width_editor.curve.sample(t))
	var f:=feathers.x if feathers.x==feathers.y else lerpf(feathers.x,feathers.y,soft_editor.curve.sample(t))
	return Vector2(w,minf(w,f))

# 道幅とぼかしを同じ測点で評価し、ぼかしの帯を左右の道幅に収める。
func station_measures(widths:Vector2,feathers:Vector2) -> PackedVector2Array:
	var measures:=PackedVector2Array()
	var count:=footprint.stations.size()
	if count<2 or (widths.x==widths.y and feathers.x==feathers.y):return measures
	measures.resize(count)
	for i in count:
		var t:=float(i)/(count-1)
		measures[i]=sample_road_measures(t,widths,feathers)
	return measures

# 選択・ぼかし・地形塗りは幾何計算と分け、各マスに一度だけ適用する。
func apply_stations(lines:Array,mode:int,radius:float,soft:float,fresh:bool,height_only:bool,paint:bool) -> void:
	var heights:=station_heights(lines,mode,height_only)
	var output:PackedFloat32Array=result.heights.duplicate()
	var influence:PackedFloat32Array=result.influence.duplicate()
	var terrain:Array=result.terrain.duplicate() if paint else result.terrain
	var offset:Vector2i=result.offset
	var stride:int=result.size.x
	var selection:EditorSelectionMask=ed.selection_mask
	var depth:=float(opts.get("depth",-8))
	var extent:=radius*2
	var feather:=minf(extent,soft)
	var measures:=PackedVector2Array()
	if height_only:
		var widths:=track_range("width")
		var feathers:=track_range("soft")
		measures=station_measures(widths,feathers)
		extent=widths.x
		feather=minf(extent,feathers.x)
	var inner_weight:float=chart.curve.sample(0.) if mode==3 else 1.
	var paint_radius:=float(opts.get("terrain_width",2))*.5
	var paint_edges:=paint and mode==3 and feather>0 and paint_radius>extent-feather
	for i in footprint.cells.size():
		var cell:=footprint.cells[i]
		var weight:=selection.values[cell.y*width+cell.x] if selection.active else 1.
		if weight<=0:continue
		var distance:=footprint.distances[i]
		var station:=footprint.indices[i]
		var desired:=heights[station]
		if mode==3:
			if height_only:
				if not measures.is_empty():
					extent=measures[station].x
					feather=measures[station].y
				if extent<=0. or distance>extent:continue
			if feather>0:
				weight*=inner_weight if distance<=extent-feather else chart.curve.sample((distance-extent+feather)/feather)
		else:
			desired+=depth*chart.curve.sample(clampf(distance/radius,0.,1.))
			if soft>0:weight*=1-smoothstep(radius,radius+soft,distance)
		var local:=cell-offset
		var j:=local.y*stride+local.x
		desired=clampf(desired,0,255)
		output[j]=desired if fresh else lerpf(output[j],desired,weight)
		if not influence.is_empty():
			influence[j]=lerpf(influence[j],1,weight)
		if paint and not paint_edges and distance<=paint_radius and weight>=.5:
			terrain[j]=terrain_ids[int(opts.get("terrain",0))]
			result.has_terrain=true
	if paint_edges:
		# 任意の断面曲線では、遠い測点で塗った地形を後の弱い測点でも残す。
		var bounds:=Rect2i(result.offset,result.size).intersection(Rect2i(0,0,width,ground.size()/width))
		var visit:=func(cell:Vector2i,_station:int,d:float):
			var weight:=selection.value(cell) if selection.active else 1.
			if weight*chart.curve.sample(clampf((d-extent+feather)/feather,0,1))>=.5:
				var local:=cell-offset
				terrain[local.y*stride+local.x]=terrain_ids[int(opts.get("terrain",0))]
				result.has_terrain=true
		footprint.stamp_hits(minf(paint_radius,extent),bounds,mini(ceili(paint_radius),ceili(radius+soft)),visit)
	result.heights=output
	result.influence=influence
	if paint:result.terrain=terrain

func finish(apply:bool) -> void:
	if not active:return
	if apply and tracks_panel!=null:tracks_panel.charts[tracks_panel.active_id].finish_lane_click()
	if apply and (queued or result.is_empty()):refresh()
	active=false
	if terrain_path:
		ed._height_ui.surface_preview.clear_cells(ed)
		ed.set_bottom_panel(previous_bottom_panel)
	var s=ed.layer_stack
	if not apply:
		s._structure(ed,source,index,preview_dirty,preview_painted)
	else:
		var old:Array=[]
		if opts.get("mode",0)==3:
			var line:=selected_line()
			if not line.is_empty():
				old=ed.path_tool.paths().duplicate(true)
				if width_editor!=null:
					# 使った項目だけ、曲線と実際の単位を対にして保存する。
					for id:String in (["width"] if terrain_path else ["width","soft"]):
						var key:=measure_key(id)
						if edited_profiles.has(key+"_range") or edited_profiles.has(key+"_curve"):
							var limits:=track_range(id)
							var editor:=width_editor if id=="width" else soft_editor
							edited_profiles[key+"_range"]=[limits.x,limits.y]
							edited_profiles[key+"_curve"]=editor.curve.to_dict()
				line.merge(edited_profiles,true)
				if terrain_path: ed.path_tool.refresh()
				else: ed.path_tool.finish(old)
		# 画面には確定済みの下見があるので、再合成は元に戻す・やり直す時だけ。
		if terrain_path:
			var ref:WeakRef=weakref(ed.docs[ed.doc_i])
			var restore:Callable=ed.path_tool.restore_terrain_road
			ed.push_custom(action,restore.bind(ref,old,source,index,preview_dirty),
				restore.bind(ref,ed.path_tool.paths().duplicate(true),s.layers.duplicate(),s.selected,preview_dirty))
		else: s.record_preview(ed,source,index,preview_dirty,preview_painted,action)
	queue_free()
