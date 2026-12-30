# 大軍で同じ位置に重なる装飾をまとめる。弾の実体・寿命・命中・射線には触れない。
extends RefCounted
const Looks = preload("res://scripts/classic_shot_looks.gd")
const THRESHOLD := 256
var families := {}
var _keys := {}
var removed := 0

func clear() -> void:
	families.clear()
	_keys.clear()
	removed = 0

func register(part: int, fields: Dictionary, look: Dictionary) -> void:
	if fields.has("str") or not str(fields.get("func","")) in ["effect","effect2","dummy","none",""]:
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
	var key := str([look.image,look.color,look.anime,look.bright,look.ground,look.texture_add,look.get("center_offset067",Vector2.ZERO),look.anime_interval])
	if not _keys.has(key):
		_keys[key] = _keys.size()+1
	families[part] = -int(_keys[key]) if puff else int(_keys[key])

func compact(rows: Array, shots: PackedFloat32Array, looks: PackedFloat32Array, view, frames: PackedInt32Array) -> void:
	removed = 0
	if shots.size() < THRESHOLD*8 or families.is_empty():
		return
	var skip := PackedByteArray()
	skip.resize(shots.size()/8)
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
