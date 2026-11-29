# 縦断編集で、道の外縁とぼかしの開始位置を地表に重ねる。
# 距離と幅は地図のマスで求め、線の太さと点線の間隔は画面上でそろえる。
extends RefCounted

# 開いた道の端は、地形に適用する測点を中心とした半円で閉じる。
static func _cap(center:Vector2, normal:Vector2, radius:float) -> PackedVector2Array:
	var points:=PackedVector2Array()
	var count:=maxi(8,ceili(PI*radius*2.0))
	for i in range(count+1):
		points.append(center+normal.rotated(PI*i/count)*radius)
	return points

# 道に沿って半マス以下の間隔で左右の境界を測る。閉路の接線は継ぎ目をまたぐ。
static func _outlines(curve:Curve2D, closed:bool, dialog, widths:Vector2, feathers:Vector2) -> Array:
	var length:=curve.get_baked_length()
	var count:=maxi(1,ceili(length*2.0))
	var step:=length/count
	var outer_left:=PackedVector2Array()
	var outer_right:=PackedVector2Array()
	var inner_left:=PackedVector2Array()
	var inner_right:=PackedVector2Array()
	var outer_caps:Array[PackedVector2Array]=[]
	var inner_caps:Array[PackedVector2Array]=[]
	for i in range(count+1):
		var t:=float(i)/count
		var at:=t*length
		var point:=curve.sample_baked(at)
		var before:=fposmod(at-step,length) if closed else maxf(0.,at-step)
		var after:=fposmod(at+step,length) if closed else minf(length,at+step)
		var normal:=(curve.sample_baked(after)-curve.sample_baked(before)).normalized().orthogonal()
		var measure:Vector2=dialog.sample_road_measures(t,widths,feathers)
		var inner:=measure.x-measure.y
		outer_left.append(point+normal*measure.x)
		outer_right.append(point-normal*measure.x)
		inner_left.append(point+normal*inner)
		inner_right.append(point-normal*inner)
		if not closed and (i==0 or i==count):
			var outward:=normal if i==count else -normal
			if measure.x>0.:outer_caps.append(_cap(point,outward,measure.x))
			if inner>0.:inner_caps.append(_cap(point,outward,inner))
	return [[outer_left,outer_right]+outer_caps,[inner_left,inner_right]+inner_caps]

# 地図をはみ出した辺は、地表が存在する範囲だけを残す。
static func _on_map(points:PackedVector2Array,area:Rect2) -> Array[PackedVector2Array]:
	for p in points:
		if not area.has_point(p):
			var corners:=PackedVector2Array([area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)])
			return Geometry2D.intersect_polyline_with_polygon(points,corners)
	return [points]

# 急な幅の変化でも地表に沿うよう、長い辺は投影する前に短く分ける。
static func _project(points:PackedVector2Array,canvas) -> PackedVector2Array:
	var ground:=PackedVector2Array([points[0]])
	for i in range(1,points.size()):
		var a:=points[i-1]
		var b:=points[i]
		var count:=maxi(1,ceili(a.distance_to(b)*2.0))
		for j in range(1,count+1):
			ground.append(a.lerp(b,float(j)/count))
	if canvas.has_method("project_ground_line"):
		return canvas.project_ground_line(ground)
	for i in ground.size():
		ground[i]=canvas._g(ground[i].x,ground[i].y)
	return ground

# 区間の継ぎ目でも点線を頭から描き直さず、一定の画面間隔を保つ。
static func _dashes(points:PackedVector2Array,unit:float) -> PackedVector2Array:
	var lines:=PackedVector2Array()
	var period:=7.0*unit
	var ink:=2.5*unit
	var phase:=0.
	for i in range(1,points.size()):
		var a:=points[i-1]
		var delta:=points[i]-a
		var length:=delta.length()
		if is_zero_approx(length):continue
		var start:=-phase
		while start<length:
			var end:=minf(start+ink,length)
			if end>maxf(start,0.):
				lines.append(a+delta*(maxf(start,0.)/length))
				lines.append(a+delta*(end/length))
			start+=period
		phase=fposmod(phase+length,period)
	return lines

# 地形や視点が同じ間は、測点の移動だけで輪郭を作り直さない。
static func draw(node:Node2D, canvas, projected:Dictionary, curve:Curve2D, closed:bool, dialog, unit:float) -> void:
	if curve.get_baked_length()<.01:return
	var widths:Vector2=dialog.track_range("width")
	var feathers:Vector2=Vector2.ZERO if dialog.terrain_path else dialog.track_range("soft")
	var line:Dictionary=dialog.selected_line()
	var width_key:String=dialog.measure_key("width")+"_curve"
	var key:=[widths,feathers,unit,dialog.terrain_path,dialog.edited_profiles.get(width_key,line.get(width_key)),
			dialog.edited_profiles.get("soft_curve",line.get("soft_curve"))]
	if projected.get("road_key",[])!=key:
		var rings:=_outlines(curve,closed,dialog,widths,feathers)
		var solids:Array[PackedVector2Array]=[]
		var area:=Rect2(0,0,canvas.map.width,canvas.map.height)
		for edge:PackedVector2Array in rings[0]:
			for piece in _on_map(edge,area):
				solids.append(_project(piece,canvas))
		var dotted:=PackedVector2Array()
		if not dialog.terrain_path:
			for edge:PackedVector2Array in rings[1]:
				for piece in _on_map(edge,area):
					dotted.append_array(_dashes(_project(piece,canvas),unit))
		projected.road_key=key
		projected.road_edges=solids
		projected.road_dots=dotted
	var colors:Dictionary=dialog.tracks_panel.COLORS
	for edge:PackedVector2Array in projected.road_edges:
		node.draw_polyline(edge,Color("#24242c"),3.4*unit,true)
		node.draw_polyline(edge,colors.width,1.6*unit,true)
	var dots:PackedVector2Array=projected.road_dots
	if not dots.is_empty():
		node.draw_multiline(dots,Color("#24242c"),3.8*unit,true)
		node.draw_multiline(dots,colors.soft,2.2*unit,true)
