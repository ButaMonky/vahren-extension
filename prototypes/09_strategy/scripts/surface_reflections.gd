# 戦場の水平面反射。戦闘や地図データを変更しない。
extends Node2D
var view
var mirrors: MultiMeshInstance2D
var mask: Image
var material_ids := {}
var dirty := true
var edits := {}
var mask_tex: ImageTexture
var wet := 0
var time := 0.0

# 既存の名前と任意の定義値を参照し、地図には書き戻さない。
func classify(label: String) -> int:
	var words := label.to_lower().replace("_"," ").replace("-"," ").split(" ",false)
	if words.has("mirror") or "鏡面" in label or words.has("鏡"): return 2
	if words.has("ice") or "氷" in label: return 3
	if words.has("polished") or words.has("marble") or "大理石" in label or "磨" in label: return 4
	for word in ["water","river","sea","shallow","lake","pond","ocean"]:
		if words.has(word): return 1
	for word in ["水面","浅瀬","海域","外洋","浅海","湖水","水田","水を張った","汚染水","水盆","池"]:
		if word in label: return 1
	if words.has("海") or words.has("湖") or words.has("川") or words.has("水") or words.has("泉") or label.ends_with("川") or label.ends_with("湖") or label.ends_with("の海"): return 1
	return 0


# スプライトと同じ描画バッファを参照し、スクリーンの読み戻しを避ける。
func setup(v) -> void:
	view = v
	mirrors = MultiMeshInstance2D.new()
	mirrors.z_index = -1
	mirrors.material = ShaderMaterial.new()
	mirrors.material.shader = preload("res://shaders/ex_reflect.gdshader")
	add_child(mirrors)

func _classifications(m) -> Dictionary:
	var ids := {}
	for key in m.terrain_defs:
		var d: Dictionary = m.terrain_defs[key]
		var id := classify(str(d.get("reflection",str(key)+" "+str(d.get("name","")))).to_lower())
		if id>0: ids[key] = id
	return ids

func refresh_mask() -> void:
	dirty = false
	edits.clear()
	wet = 0
	mask_tex = null
	mask = null
	var m = view.sim.map
	material_ids = _classifications(m)
	mirrors.visible = false
	if material_ids.is_empty(): return
	var bytes := PackedByteArray()
	bytes.resize(m.terrain.size()*2)
	for i in m.terrain.size():
		bytes[i*2] = material_ids.get(m.cover.get(i,m.terrain[i]),0)
		bytes[i*2+1] = m.heights[i]
		if bytes[i*2]!=0: wet+=1
	mask = Image.create_from_data(m.width,m.height,false,Image.FORMAT_RG8,bytes)
	mask_tex = ImageTexture.create_from_image(mask)
	mirrors.material.set_shader_parameter("cells",mask_tex)
	mirrors.visible = wet>0

# 地形通知をまとめ、反射の種類が変わった時だけGPUへ送る。
func changed(cells: Array) -> void:
	for c in cells: edits[c] = true

func update_cells() -> void:
	var m = view.sim.map
	if _classifications(m)!=material_ids:
		refresh_mask()
		return
	var send := false
	if mask != null:
		for c in edits:
			if not m.in_bounds(c): continue
			var id: int = material_ids.get(m.effective_terrain_at(c),0)
			var previous := mask.get_pixelv(c)
			var old := roundi(previous.r*255.0)
			var level: int = m.heights[c.y*m.width+c.x]
			if id==old and roundi(previous.g*255.0)==level: continue
			wet += int(id!=0)-int(old!=0)
			mask.set_pixelv(c,Color(float(id)/255.0,float(level)/255.0,0))
			send = true
	edits.clear()
	if send:
		mask_tex.update(mask)
		mirrors.visible = wet>0


func sync(delta: float) -> void:
	time += delta
	if dirty: refresh_mask()
	elif not edits.is_empty(): update_cells()
	if mirrors.visible:
		if mirrors.multimesh != view._sprite_mm: mirrors.multimesh = view._sprite_mm
		if mirrors.texture != view._atlas: mirrors.texture = view._atlas
		var mat := mirrors.material as ShaderMaterial
		_bind_reflection_planes(mat)
		mat.set_shader_parameter("surface",view.depth_tex)
		mat.set_shader_parameter("origin",view._terrain_window.position)
		mat.set_shader_parameter("offset_px",view.off)
		mat.set_shader_parameter("half_tile",Vector2(view.ts.tile_w,view.ts.tile_h)*0.5)
		mat.set_shader_parameter("bias",view.renderer.DEPTH_BIAS)
		mat.set_shader_parameter("clock_s",time)

# 同じまとめ絵の再構築時にも、変更された画像だけを再解析する。
# Image は書き換え可能なので、IDだけでなく Godot のバイト列比較で内容も確認する。
var _lines := {}
var _reflection_atlas_id := 0

func _cached_base(im: Image, foot: Vector2, ratio: float, active: Dictionary) -> Vector3:
	var key := im.get_instance_id()
	var pixels := im.get_data()
	var old: Array = _lines.get(key,[])
	if old.is_empty() or old[0]!=foot or old[1]!=ratio or old[2]!=im.get_size() or old[3]!=im.get_format() or old[4]!=pixels:
		old = [foot,ratio,im.get_size(),im.get_format(),pixels,_reflection_base(im,foot,ratio)]
	active[key] = old
	return old[5]

var _profiles_tex: ImageTexture

func _reflection_base(im: Image, foot: Vector2, ratio: float) -> Vector3:
	var w := im.get_width()
	var h := im.get_height()
	var columns := PackedVector2Array()
	var a := -INF
	var b := -INF
	var bottom := 0
	var stride := maxi(1,floori(float(w)/48.0))
	for x in range(stride>>1,w,stride):
		for y in range(h-1,-1,-1):
			if im.get_pixel(x,y).a < 0.5: continue
			bottom = maxi(bottom,y+1)
			var p := Vector2(x+0.5,y+1.0)
			columns.append(p)
			a = maxf(a,p.y-ratio*p.x)
			b = maxf(b,p.y+ratio*p.x)
			break
	if bottom == 0: return Vector3(foot.x,foot.y,0)
	var tip := Vector2((b-a)/(2.0*ratio),(a+b)*0.5)
	var left := 0
	var right := 0
	var tol := maxf(1.5,minf(3.5,w*0.017))
	for p in columns:
		if absf(p.y-tip.y+absf(p.x-tip.x)*ratio)>tol: continue
		if p.x<tip.x: left+=1
		else: right+=1
	if w>=20 and h>=w*0.44 and minf(left,right)*stride>=w*0.13 and (left+right)*stride>=w*0.66:
		return Vector3(tip.x,minf(tip.y,h),ratio)
	# 根元の横に透明余白がある木と支柱。広い不定形の物は見える下端で接続する。
	if foot.y>0.0 and absf(foot.y-bottom)<=3.0:
		return Vector3(foot.x,foot.y,0)
	return Vector3(foot.x,bottom,0)


# まとめ絵が変わった時だけ、画像の左上座標から接地線を引く小さな表を作る。
# スプライトの並びや登録番号は変更しない。
func _bind_reflection_planes(mat: ShaderMaterial) -> void:
	var atlas: Texture2D = view._atlas
	if atlas == null or atlas.get_instance_id() == _reflection_atlas_id: return
	var dims := atlas.get_size()
	var entries := {}
	var active := {}
	var ratio: float = float(view.ts.tile_h)/view.ts.tile_w
	for slot in view._reflection_feet.size():
		var foot: Vector2 = view._reflection_feet[slot]
		if foot.y>0: entries[slot] = Vector3(foot.x,foot.y,0)
	for key: String in view._obj_slot:
		var slot: int = view._obj_slot[key]
		if slot<0 or slot>=view._reflection_feet.size(): continue
		var def: Dictionary = view.sim.map.object_defs.get(key.get_slice("|",0),{})
		var im: Image = view._obj_img.get(key,def.get("_img"))
		if im == null or im.is_empty() or im.is_compressed(): continue
		var line := _cached_base(im,view._reflection_feet[slot],ratio,active)
		if line.y>0 and line.y<=im.get_height(): entries[slot] = line
	_lines = active
	var count := nearest_po2(maxi(16,entries.size()*4))
	var rows := Image.create_empty(1024,ceili(count/512.0),false,Image.FORMAT_RGBAF)
	var longest := 0
	for slot: int in entries:
		if slot>=view._reflection_uv.size(): continue
		var uv: Vector4 = view._reflection_uv[slot]
		var xy := Vector2i((Vector2(uv.x,uv.y)*dims).round())
		var v: Vector3 = entries[slot]
		var index := ((xy.x*73856093) ^ (xy.y*19349663)) & (count-1)
		var hops := 1
		while rows.get_pixel((index%512)*2,index>>9).a>0:
			index = (index+1)&(count-1)
			hops+=1
		longest = maxi(longest,hops)
		rows.set_pixel((index%512)*2,index>>9,Color(xy.x,xy.y,0,1))
		rows.set_pixel((index%512)*2+1,index>>9,Color(v.x,v.y,v.z,1))
	_profiles_tex = ImageTexture.create_from_image(rows)
	mat.set_shader_parameter("planes",_profiles_tex)
	mat.set_shader_parameter("index_mask",count-1)
	mat.set_shader_parameter("max_probes",longest)
	_reflection_atlas_id = atlas.get_instance_id()
