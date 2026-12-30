# 大軍で同じ位置に重なる装飾をまとめる。弾の実体・寿命・命中・射線には触れない。
extends RefCounted
const Looks = preload("res://scripts/classic_shot_looks.gd")
const THRESHOLD := 256
var families := {}
var _waves := {}
var _keys := {}
var removed := 0

func clear() -> void:
	families.clear()
	_keys.clear()
	_waves.clear()
	removed = 0

func register(part: int, fields: Dictionary, look: Dictionary) -> void:
	if fields.has("str") or not str(fields.get("func","")) in ["effect","effect2","dummy","none","","missile"]:
		return
	if look.image.is_empty() or look.caster_image or look.stretch_from_owner or look.ring_radius > 0.0:
		return
	if fields.has("ray") or fields.has("force_ray") or look.get("pair228",false) or look.get("draw_w",0) or look.get("draw_h",0):
		return
	if look.get("decor227",false) or look.get("mochi227",false) or look.get("decorative_dimensions",false) or look.get("omochi_draw_size",false):
		return
	# 当たりのない、拡大しながら消える煙だけは向きが違っても同じ雲の一部として扱う。
	var puff: bool = str(fields.get("func",""))=="none" and look.anime>1 and float(str(fields.get("resize_a",0)))<0.0 and float(str(fields.get("resize_x",0)))>0.0 and float(str(fields.get("resize_y",0)))>0.0
	if fields.has("stone_cloud_owner") or look.has("stone_cloud_owner"):
		return
	if not puff and (look.anime>1 or look.face or look.wave_face or look.spin != 0.0 or look.fixed_face):
		return
	if fields.get("func","")=="missile":
		# 静止した中心から拡大・減衰する装飾波。飛翔弾は対象外。
		if Looks._on(fields.get("center",false)) and Looks._on(fields.get("far",false)) and Looks._on(fields.get("force_fire",false)) and not fields.has("speed") and not fields.has("homing"):
			if float(str(fields.get("resize_a",0)))<0 and float(str(fields.get("resize_x",0)))>0 and float(str(fields.get("resize_y",0)))>0:
				var image_key := str([look.image,look.color,look.ground,look.get("center_offset067",Vector2.ZERO),look.bright,look.texture_add])
				if not _keys.has(image_key):
					_keys[image_key] = _keys.size()+1
				_waves[part] = _keys[image_key]
		return
	var key := str([look.image,look.color,look.anime,look.bright,look.ground,look.texture_add,look.get("center_offset067",Vector2.ZERO),look.anime_interval])
	if not _keys.has(key):
		_keys[key] = _keys.size()+1
	families[part] = -int(_keys[key]) if puff else int(_keys[key])

func compact(rows: Array, shots: PackedFloat32Array, looks: PackedFloat32Array, view, frames: PackedInt32Array) -> void:
	removed = 0
	if shots.size() < THRESHOLD*8 or (families.is_empty() and _waves.is_empty()):
		return
	# 旧DLLでも同じ選別を行う。描画以外の弾の状態には触れない。
	var terrain = view.renderer.get("native")
	if terrain != null and terrain.has_method(&"compact_dense"):
		var scale := Vector3(view.renderer._hw,view.renderer._hh,view.renderer._px)
		removed = terrain.compact_dense(rows,shots,looks,frames,families,_waves,view.off,scale)
		# 異常値を検出した場合は元の一覧を保持し、不正な座標を再利用しない。
		removed = maxi(removed,0)
		return
	_compact_script(rows,shots,looks,view,frames)


func _compact_script(rows: Array, shots: PackedFloat32Array, looks: PackedFloat32Array, view, frames: PackedInt32Array) -> void:
	var skip := PackedByteArray()
	skip.resize(shots.size()/8)
	if not _waves.is_empty():
		_collect_waves(rows[0],shots,looks,skip)
	for layer in [0,1,3,4,2]:
		var list = rows[layer]
		if list.is_empty(): continue
		var counts := {}
		var kept := 0
		for index in list.size():
			var i: int = list[index]
			if skip[i]: continue
			var k := i*8
			var family: int = families.get(int(shots[k]),0)
			# 寸法と投影位置で重なりを判定。カメラには固定しない。
			if family != 0:
				var width := shots[k+5]
				var height := shots[k+6]
				var at := i*4
				var puff: bool = family<0
				if width>=8.0 and height>=8.0 and (puff or looks.size()<=at+1 or (looks[at]==0.0 and looks[at+1]>=254.0)):
					var x := shots[k+1]
					var y := shots[k+2]
					var point: Vector2 = view.world(x,y,view.renderer.ground_at(x,y))
					if looks.size()>=at+4 and looks[at]!=0.0:
						point+=Looks.lift(looks[at],int(looks[at+2]),looks[at+3])
					var frame := frames[i] if i<frames.size() else 0
					var w := floori(width/8.0)*8 if puff else roundi(width)
					var h := floori(height/8.0)*8 if puff else roundi(height)
					var shape := Vector4i(family,w,h,0 if puff else frame)
					var cells: Dictionary = counts.get(shape,{})
					var size := minf(64.0,minf(w,h)*(0.35 if puff else 0.25))
					var cell := Vector2i(floori(point.x/size),floori(point.y/size))
					var count: int = cells.get(cell,0)
					if count >= (1 if puff else 2):
						skip[i] = 1
						removed += 1
						continue
					cells[cell] = count+1
					counts[shape] = cells
			if kept!=index: list[kept]=i
			kept+=1
		if kept<list.size():
			list.resize(kept)
			rows[layer]=list

# 同一の発生元・中心・画像について外縁と最も強い波を残す。元の色と透明度は維持。
func _collect_waves(rows, shots: PackedFloat32Array, looks: PackedFloat32Array, skip: PackedByteArray) -> void:
	var groups := {}
	for i: int in rows:
		var k := i*8
		if shots[k+5]<256 or shots[k+6]<256 or shots[k+7]<0 or looks.size()<=i*4+1 or looks[i*4]!=0:
			continue
		var wave: int = _waves.get(int(shots[k]),0)
		if wave==0 or looks[i*4+1]<=0:
			continue
		var key := Vector4(shots[k+1],shots[k+2],shots[k+7],wave)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	for group: Array in groups.values():
		if group.size()<3:
			continue
		var strongest: int = group[0]
		var outer := strongest
		var largest := 0.0
		for i: int in group:
			var area := shots[i*8+5]*shots[i*8+6]
			if area>largest or (area==largest and looks[i*4+1]>looks[outer*4+1]):
				outer = i
				largest = area
			if looks[i*4+1]>looks[strongest*4+1]:
				strongest = i
		for i: int in group:
			if i!=outer and i!=strongest:
				skip[i] = 1
				removed += 1
