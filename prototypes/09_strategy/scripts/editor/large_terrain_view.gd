extends "../battle_view.gd"
# 大きな地図では世界全体の色・深度テクスチャを作らず、カメラの矩形を地形部品に渡す。
var _auto_layer
var _fixed_layer: Node2D
var previous_bounds:=Rect2()
var sorted_objects:Array=[]
var redraw_needed:=true

func setup(p_sim,p_ts: TilesetRes) -> void:
	# 地形の世界定義を更新した後は現在の格子・区域を新しい描画に入れ替える。
	for child in get_children():child.queue_free()
	sim=p_sim
	ts=p_ts
	ambient_cells.setup(sim.map)
	step=ts.step_px
	renderer=preload("large_slope_renderer.gd").new()
	renderer.setup(sim.map,ts,int(sim.rules.max_step))
	var ring:int=renderer.ring
	off=Vector2((sim.map.height+2*ring)*ts.tile_w/2,ring*ts.tile_h+255*step+16)
	batcher = ClassDB.instantiate("SpriteBatcher")
	batcher.set_projection(off, ts.tile_w * 0.5, ts.tile_h * 0.5, step, renderer.DEPTH_BIAS)
	rebuild_batch()
	_watch_auto_objects()
	_auto_layer = preload("auto_objects_layer.gd").new()
	add_child(_auto_layer)
	_fixed_layer = Node2D.new()
	_fixed_layer.show_behind_parent = true
	_fixed_layer.position = -off
	_fixed_layer.draw.connect(_draw_fixed_objects)
	_auto_layer.add_child(_fixed_layer)
	_grid_layer=GridLayer.new()
	_grid_layer.view=self
	_grid_layer.z_index=2
	_grid_layer.visible=show_grid
	add_child(_grid_layer)
	_zone_layer=ZoneLayer.new()
	_zone_layer.view=self
	_zone_layer.visible=show_zones
	add_child(_zone_layer)

func batch_has_all_objects() -> bool:
	return sorted_objects.size()==sim.map.objects.size()

func rebuild_batch() -> void:
	_build_atlas()
	_prepare_auto_objects()
	sorted_objects=sim.map.objects.duplicate()
	sorted_objects.sort_custom(func(a, b): return object_depth_order(a) < object_depth_order(b))
	redraw_needed=true

func terrain_changed(cells:Array) -> void:
	ambient_cells.changed(cells)
	if not cells.is_empty(): renderer.update_cells(cells)
	redraw_needed=true

# 表示用の地形と更新範囲が重なった場合だけ、次の描画で地形を作り直す。
func terrain_rect_changed(rect:Rect2i) -> void:
	ambient_cells.invalidate(rect.grow(1))
	renderer.mark_dirty(rect)
	redraw_needed=true

# 詳細画面の色を切り替えた直後に、現在のカメラの範囲だけ再描画する。
func set_blend_enabled(enabled: bool) -> void:
	renderer.set_blend_enabled(enabled)
	redraw_needed = true
	queue_redraw()


# 表示中の区画だけに、新しい絵の種・固定を反映する。
func refresh_tile_variants(rect: Rect2i) -> void:
	renderer.refresh_tile_variants(rect)
	redraw_needed = true
	queue_redraw()


func advance(_delta:float) -> void:
	_auto_layer.sync(self, false, 0, get_parent().revision, off, 1.0, false)
	if cull_rect!=previous_bounds or redraw_needed:
		previous_bounds=cull_rect
		redraw_needed=false
		queue_redraw()
		_fixed_layer.queue_redraw()
		if show_grid:_grid_layer.queue_redraw()
		if show_zones:_zone_layer.queue_redraw()

func _draw() -> void:
	if renderer==null or not cull_rect.has_area():return
	renderer.draw_rect(self,cull_rect,off,false)


# 地形の泡より手前に、建物などの固定物を描く。
func _draw_fixed_objects() -> void:
	for ob in sorted_objects:
		if ob["def"].get("scenery", false) or ob["def"].get("decal", false) or sim.map.hidden_in_editor(ob): continue
		var key:=ob_key(ob)
		var img:Image=_obj_img.get(key,ob["def"].get("_img"))
		if flipped(ob) and not _obj_img.has(key):img=_ob_art(ob)[0]
		if ob["def"].has("_link_img") and not _obj_img.has(key):img=_ob_art(ob)[0]
		if img==null:continue
		var anchor:Array=ob["def"].get("anchor",[0.5,0.5])
		var p: Vector2 = sim.map.object_plane_anchor(ob) if ob.has("prefab_pose") else Vector2(
			ob.x + ob.dx + anchor[0], ob.y + ob.dy + anchor[1])
		var pos:=world(p.x,p.y,renderer.ground_at(p.x,p.y)+float(ob.base)+float(sim.map.object_lift(ob)))-batcher_foot(key,ob["def"])
		if not cull_rect.intersects(Rect2(pos,Vector2(img.get_size()))):continue
		draw_projected_object(_fixed_layer, ob, pos + batcher_foot(key, ob["def"]), 1.0)
