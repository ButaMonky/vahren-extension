extends SceneTree

const RealGuide := preload("res://scripts/strategy/cutscene_object_guide.gd")

class TraceGuide extends "res://scripts/strategy/cutscene_object_guide.gd":
	var legacy_group := 0
	var legacy_handles := 0

	func _group() -> Array[Dictionary]:
		legacy_group += 1
		return super._group()

	func handle_points(id: String) -> Dictionary:
		legacy_handles += 1
		return super.handle_points(id)

	func clear_trace() -> void:
		legacy_group = 0
		legacy_handles = 0


var _pass := 0
var _fail := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, name: String) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("不一致 ",name)


func _fixtures(n: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in n:
		var p := Vector2(i * 19, i % 30)
		var item := {"id": "shape-%05d" % i, "quad": PackedVector2Array([p,p+Vector2(9,0),p+Vector2(9,11),p+Vector2(0,11)])}
		if i % 3 != 2:
			item.scale = Vector2.ONE
		if i % 4 == 0:
			item.rotation_x = i
			item.pivot = p + Vector2(4,5)
		if i % 5 == 0:
			item.xyz_simple_rotation = true
		result.append(item)
	return result


func _legacy_anchor(guide: Control, point: Vector2) -> Dictionary:
	var best := {}
	var vertex_limit: float = (guide.ANCHOR_POINT_SIZE * 0.5 + 3.0) / guide._pixel_scale()
	var limit := INF
	var group: Array[Dictionary] = guide._group()
	for i in range(group.size()-1,-1,-1):
		var item := group[i]
		var points: Dictionary = guide.handle_points(item.id)
		var quad: PackedVector2Array = points.get("vertices",PackedVector2Array())
		for corner in quad.size():
			var distance := point.distance_to(quad[corner])
			if distance <= minf(limit,vertex_limit):
				limit = distance
				best = {"id":item.id,"part":"vertex","index":corner}
		if points.has("rotate"):
			var distance := point.distance_to(points.rotate)
			if distance <= minf(limit,guide._rotation_hit_radius(item,group.size()==1)):
				limit = distance
				best = {"id":item.id,"part":"rotate"}
	return best


func _bench(guide: Control, point: Vector2, count: int, old: bool) -> float:
	var start := Time.get_ticks_usec()
	for i in count:
		if old:
			_legacy_anchor(guide,point)
		else:
			guide._anchor_at(point)
	return float(Time.get_ticks_usec()-start)/count


func _run() -> void:
	var guide := TraceGuide.new()
	var bench := RealGuide.new()
	guide.hide()
	bench.hide()
	root.add_child(guide)
	root.add_child(bench)
	root.size = Vector2i(1366,768)
	root.content_scale_size = Vector2i(1366,768)
	await process_frame
	var bounds := Rect2(-1000,-1000,22000,4000)
	for n in [0,1,8,99,100,1024]:
		var items := _fixtures(n)
		var ids := PackedStringArray()
		for row in items:
			ids.append(row.id)
		for rot in [false,true]:
			guide.show_rotation = rot
			guide.present(items,ids,"",bounds)
			guide.clear_trace()
			var miss := guide._anchor_at(Vector2(-400,-400))
			_check(miss.is_empty(), "遠点 %d 回転%s" % [n,rot])
			if n < 100:
				_check(guide.legacy_group==1 and guide.legacy_handles==n, "旧経路0〜99 %d 回転%s" % [n,rot])
			else:
				_check(guide.legacy_group==0 and guide.legacy_handles==0, "100～で既存の再走査なし %d 回転%s" % [n,rot])
			for loc in [Vector2.ZERO,Vector2(4,5),Vector2(9,11),Vector2(100,8),Vector2(9000,24),Vector2(-400,-400)]:
				_check(guide._anchor_at(loc)==_legacy_anchor(guide,loc), "命中一致 %d %s %s" % [n,rot,loc])
		if n in [100,1024]:
			bench.show_rotation = false
			bench.present(items,ids,"",bounds)
			var point := Vector2(-400,-400)
			var repeats := 60 if n==100 else 5
			_bench(bench,point,1,true)
			_bench(bench,point,1,false)
			var before: Array[float] = []
			var current: Array[float] = []
			for trial in 7:
				if trial%2==0:
					before.append(_bench(bench,point,repeats,true))
					current.append(_bench(bench,point,repeats,false))
				else:
					current.append(_bench(bench,point,repeats,false))
					before.append(_bench(bench,point,repeats,true))
			before.sort()
			current.sort()
			print("GUIDE_LOOKUP_CPU ", JSON.stringify({"n":n,"selected":ids.size(),"samples":7,"iterations":repeats,"legacy_median_us":before[3],"candidate_median_us":current[3],"legacy_max_us":before[-1],"candidate_max_us":current[-1]}))
	var original := _fixtures(1)[0]
	var equal_item: Dictionary = original.duplicate()
	equal_item.id = "same-position"
	var duplicate: Dictionary = original.duplicate()
	duplicate.quad = PackedVector2Array([Vector2(100,100),Vector2(110,100),Vector2(110,110),Vector2(100,110)])
	var special: Array[Dictionary] = [original,equal_item,duplicate]
	var selected := PackedStringArray([original.id,equal_item.id])
	for i in 98:
		selected.append("absent-%d"%i)
	guide.present(special,selected,"",bounds)
	guide.show_rotation = false
	_check(guide._anchor_at(Vector2.ZERO)=={"id":original.id,"part":"vertex","index":0}, "同距離は従来順の先頭")
	_check(guide._anchor_at(Vector2(100,100)).is_empty(), "同IDは後ろの異なる座標ではなく初回の形状")
	_check(guide.hit_test(Vector2(100.5,100.5))==PackedStringArray([original.id]), "画像面の別経路は保持")
	guide.show_rotation = true
	var equal_vertex := Vector2(0,0)
	original.pivot = equal_vertex
	_check(guide._anchor_at(equal_vertex)==_legacy_anchor(guide,equal_vertex), "回転対頂点の同距離を従来どおり処理")
	guide.present(_fixtures(1),PackedStringArray(["missing"]),"",bounds)
	_check(guide._anchor_at(Vector2.ZERO).is_empty(), "表示更新後は古い索引なし")
	var large := _fixtures(100)
	var ids := PackedStringArray()
	for row in large:
		ids.append(row.id)
	guide.present(large,ids,"",bounds)
	guide.clear_trace()
	var first_hit: Dictionary = guide._anchor_at(Vector2.ZERO)
	_check(not first_hit.is_empty() and guide.legacy_group==0, "小選択から戻って再び100件へ")
	guide.present(large,PackedStringArray([large[-1].id]),"",bounds)
	guide.clear_trace()
	guide._anchor_at(Vector2.ZERO)
	_check(guide.legacy_group==1 and guide.legacy_handles==1, "全100から少数に戻すと旧経路")
	guide.free()
	bench.free()
	print("ガイドアンカー探索 成功 %d 件、失敗 %d 件" % [_pass,_fail])
	quit(int(_fail>0))
