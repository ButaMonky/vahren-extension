# 戦場座標の雨雪と風。地形変更時に屋根の高さを更新し、粒はネイティブで一括転送する。
extends Node2D
const ClimateTypes := preload("res://scripts/weather_catalog.gd")

var field
var drops := MultiMeshInstance2D.new()
var view
# 地形・物の変更通知は、途中まで作った屋根も無効にする。
var rebuild := true:
	set(value):
		rebuild = value
		_roof_cursor = 0
		_pending_roofs = PackedInt32Array()
		_pending_impacts = PackedByteArray()

var _roof_cursor := 0
var _pending_roofs := PackedInt32Array()
var _pending_impacts := PackedByteArray()
var base_level := 0.0
var stamp := -1
var arrows := []
var wind := 0.0
var _last_emission := []
var generated := 0
var emission_us := 0
var preparation_us := 0
var noise_tex: ImageTexture

# 描画用の粒子バッファを一度だけ作る。
func setup(v) -> void:
	view = v
	if not ClassDB.class_exists("WeatherField"): return
	field = ClassDB.instantiate("WeatherField")
	noise_tex = ImageTexture.create_from_image(Image.create_from_data(256,256,false,Image.FORMAT_R8,field.clouds()))
	drops.multimesh = view._make_multimesh(8192)
	drops.material = ShaderMaterial.new()
	drops.material.shader = preload("res://shaders/weather_drops.gdshader")
	drops.visible = false
	add_child(drops)

# 反射の強さと雨粒が作る波紋を分離。液体の層には溶岩・毒沼も含まれる。
var impact_map: Image
var impact_tex: ImageTexture
const HARD := 0
const WATER := 1
const SOFT := 2
const EARTH := 3
const FROZEN := 4
const DECK := 5

static func impact_kind(key: String, d: Dictionary, liquid: bool) -> int:
	var label := str(d.get("name",""))
	var tags: Array = d.get("tags",[]) if d.get("tags") is Array else []
	var reflection := str(d.get("reflection","")).to_lower()
	var words := key.to_lower().replace("-","_").split("_",false)
	if reflection=="ice" or "ice" in words or "氷" in tags or "氷" in label: return FROZEN
	if reflection in ["mirror","polished","marble"] or "mirror" in words: return HARD
	for stop in ["溶岩","マグマ","毒沼","タール","酸の池","干上が","敷石","揚げ場","石岸","鉱物岸","水際","堤防","磨かれ","鏡面"]:
		if stop in label: return HARD
	if "水" in tags or "浅瀬" in tags or reflection=="water": return WATER
	if d.get("ground227","")=="water": return WATER
	if liquid:
		if "river" in words or "coast" in words: return WATER
		for effect in d.get("effects",[]):
			if (effect.get("id","") if effect is Dictionary else effect)=="wet": return WATER
	for suffix in ["池","深い水","の水","水面","海面","水路","浅瀬","湖水","清流","渓流","水盆","汚染水","運河","海域","外洋","水田"]:
		if label.ends_with(suffix): return WATER
	for word in ["water","river","ocean","pond","sea","lake","shallow"]:
		if word in words and liquid: return WATER
	for token in ["草","苔","芝","林","畑","落葉","花壇"]:
		if token in label: return SOFT
	for token in ["砂","土","泥","砂利"]:
		if token in label: return EARTH
	if key=="dirt": return EARTH
	return HARD

func _impact_cells(m) -> PackedByteArray:
	# 地形の置換や上書きも今回の番号に反映済み。失敗時は従来の全素材経路で処理する。
	if field.has_method(&"used_materials") and view.sim.get("_selected") is PackedInt32Array:
		var ids = view.sim._terrain_ids
		var used: PackedByteArray = field.used_materials(view.sim._selected,ids.size())
		if not used.is_empty():
			for i in ids.size():
				if used[i] == 0: continue
				var key: String = ids[i]
				used[i] = HARD
				if not m.terrain_defs.has(key): continue
				var layer: int = view.ts.layer_of(key)
				var liquid: bool = layer>=0 and layer<view.ts.layer_liquid.size() and view.ts.layer_liquid[layer]
				used[i] = impact_kind(key,m.terrain_defs[key],liquid)
			var packed: PackedByteArray = field.impact_cells(view.sim._selected,used,m.heights,m.obj_walk,m.obj_add,m.void_cells)
			if not packed.is_empty(): return packed
	var lookup := {}
	for key: String in m.terrain_defs:
		var layer: int = view.ts.layer_of(key)
		var liquid: bool = layer>=0 and layer<view.ts.layer_liquid.size() and view.ts.layer_liquid[layer]
		lookup[key] = impact_kind(key,m.terrain_defs[key],liquid)
	# 編集用プレビューなど地形番号がまだ無い場合だけ地形名から引く。
	if field.has_method("impact_cells") and view.sim.get("_selected")!=null:
		var types := PackedByteArray()
		for key in view.sim._terrain_ids: types.append(lookup.get(key,HARD))
		var fast: PackedByteArray = field.impact_cells(view.sim._selected,types,m.heights,m.obj_walk,m.obj_add,m.void_cells)
		if not fast.is_empty(): return fast
	var result := PackedByteArray()
	var terrain: Array = m.terrain
	var cover: Dictionary = m.cover
	var decks: PackedByteArray = m.obj_walk
	var lift: PackedInt32Array = m.obj_add
	var ground: PackedInt32Array = m.heights
	result.resize(terrain.size()*2)
	for i in terrain.size():
		result[i*2] = DECK if decks[i]!=0 or lift[i]>0 or (i<m.void_cells.size() and m.void_cells[i]!=0) else lookup.get(cover.get(i,terrain[i]),HARD)
		result[i*2+1] = ground[i]
	return result

# 屋根と足場の高さを地面の種類と一緒に登録する。
func prepare(_mask: Image) -> void:
	rebuild = true
	_prepare_step(true)


# 降水前は少しずつ、開始時は残りを順番どおり完成させてから公開する。
func _prepare_step(finish: bool) -> void:
	var start := Time.get_ticks_usec()
	var m = view.sim.map
	if _pending_impacts.is_empty():
		preparation_us = 0
		_pending_impacts = _impact_cells(m)
	while _roof_cursor < m.objects.size():
		if not finish and Time.get_ticks_usec() - start >= 900:
			preparation_us += Time.get_ticks_usec() - start
			return
		var ob: Dictionary = m.objects[_roof_cursor]
		_roof_cursor += 1
		var props: Dictionary = m.obj_props(ob)
		var h: int = m.object_height(ob)
		if h < 3 or props.get("walkable",false) or props.get("ghost",false) or m.is_decal(ob): continue
		var cells: Array = m.object_cells(ob)
		if cells.is_empty(): continue
		var rect := Rect2i(cells[0],Vector2i.ONE)
		for c in cells: rect = rect.expand(c+Vector2i.ONE)
		var half := Vector2(rect.size)*0.5
		var center := Vector2(rect.position)+half
		for c in cells:
			if not m.in_bounds(c): continue
			var i: int = m.idx(c)
			var u := ((Vector2(c)+Vector2(0.5,0.5)-center)/half).abs()
			var edge := u.x if half.x<half.y else u.y
			var roof := h-roundi(minf(h*0.26,minf(half.x,half.y)*4.0)*edge)
			_pending_impacts[i*2] = DECK
			_pending_roofs.append(i)
			_pending_roofs.append(int(m.heights[i])+int(ob.get("base",0))+roof)
	field.prepare(m.width,m.heights,m.obj_add,_pending_impacts,_pending_roofs)
	impact_map = Image.create_from_data(m.width,m.height,false,Image.FORMAT_RG8,_pending_impacts)
	if impact_tex==null or impact_tex.get_size()!=Vector2(m.width,m.height):
		impact_tex = ImageTexture.create_from_image(impact_map)
		drops.material.set_shader_parameter("impacts",impact_tex)
	else: impact_tex.update(impact_map)
	rebuild = false
	preparation_us += Time.get_ticks_usec()-start

# 戦場と時計が変化したときだけ表示用データを作り直す。
func update_field(area: Rect2, clock: float, kind: int, strength: float, tint: Color, mask: Image) -> void:
	if field==null: return
	wind = view._effect_wind
	var active := kind in ClimateTypes.PARTICLES and strength>0.001
	drops.visible = active
	if not active:
		if rebuild: _prepare_step(false)
		generated = 0
		emission_us = 0
		_last_emission.clear()
	else:
		if rebuild:
			_prepare_step(true)
			_last_emission.clear()
		var mat = drops.material
		mat.set_shader_parameter("variant_id",kind)
		mat.set_shader_parameter("surface",view.depth_tex)
		mat.set_shader_parameter("origin",view._terrain_window.position)
		mat.set_shader_parameter("light_color",Vector3(tint.r,tint.g,tint.b))
		var weather := Vector4(kind,strength,wind if absf(wind)>0.01 else -0.53,view.get_global_transform_with_canvas().get_scale().x)
		var tile := Vector4(view.ts.tile_w*0.5,view.ts.tile_h*0.5,view.ts.step_px,view.renderer.DEPTH_BIAS)
		mat.set_shader_parameter("map_offset",view.off)
		mat.set_shader_parameter("tile",tile)
		var sample := [area,view.off,tile,weather,clock]
		if sample!=_last_emission:
			_last_emission = sample
			var start := Time.get_ticks_usec()
			generated = field.emit_field(drops.multimesh,Rect2(area.position-view.off,area.size),tile,weather,clock)
			emission_us = Time.get_ticks_usec()-start
		drops.position = view.off
	if kind in [6,19,20,15] or not arrows.is_empty(): _archery(kind in [6,19,20,15])

# 通常弓は即時判定なので、技の開始時に短い飛跡だけを加える。両端の座標は変えない。
func _archery(enabled: bool) -> void:
	var sim = view.sim
	if stamp==sim.tick: return
	if stamp>sim.tick: arrows.clear()
	stamp = sim.tick
	var had := not arrows.is_empty()
	while not arrows.is_empty() and stamp-arrows[0][0]>arrows[0][3]: arrows.pop_front()
	if enabled:
		var ev: PackedFloat32Array = sim.native.get_events()
		for i in range(0,ev.size(),5):
			if int(ev[i])!=sim.EV_CAST or arrows.size()>=192: continue
			var a := int(ev[i+1])
			var b := int(ev[i+2])
			if mini(a,b)<0 or maxi(a,b)>=sim.pos.size(): continue
			if view.has_method("sight_hidden") and (view.sight_hidden(a) or view.sight_hidden(b)): continue
			var type_id: String = sim.type_ids[sim.utype[a]]
			var unit: Dictionary = sim.types[sim.utype[a]]
			var weapon := str(unit.get("weapon",""))
			if not ("archer" in type_id or "bow" in type_id or "弓" in str(unit.get("name","")) or weapon=="bow"): continue
			var p: Vector2 = view.foot_of(a)-Vector2(0,10)
			var q: Vector2 = view.foot_of(b)-Vector2(0,8)
			if p.distance_to(q)<25: continue
			arrows.append([stamp,p,q,clampi(roundi(p.distance_to(q)/18),5,14),wind])
	if had or not arrows.is_empty(): queue_redraw()

func _draw() -> void:
	for row in arrows:
		var u: float = float(stamp-row[0])/row[3]
		var arc := Vector2(16.0*row[4],-19)
		var tip: Vector2 = row[1].lerp(row[2],u)+arc*(4.0*u*(1.0-u))
		var dir: Vector2 = (row[2]-row[1]+arc*(4.0-8.0*u)).normalized()
		draw_line(tip-dir*10,tip,Color("583d2d"),1.5)
		draw_line(tip-dir*3,tip,Color("ffe7ac"),1.0)
