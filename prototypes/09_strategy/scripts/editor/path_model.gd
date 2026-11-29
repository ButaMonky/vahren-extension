extends RefCounted

static func node(p: Vector2) -> Array:
	return [p.x,p.y,0.0,0.0,0.0,0.0]

static func point(n: Array) -> Vector2:
	return Vector2(n[0],n[1])

# 長さ0の端でも直線上に取っ手を示し、初めて傾ける位置を見せる。
static func grip(line:Dictionary,i:int,k:int) -> Vector2:
	var n:Array=line.nodes[i]
	var delta:=Vector2(n[k],n[k+1])
	if delta==Vector2.ZERO and not line.closed and line.nodes.size()>1:
		if i==0 and k==4:delta=(point(line.nodes[1])-point(n))/3
		if i==line.nodes.size()-1 and k==2:delta=(point(line.nodes[i-1])-point(n))/3
	return point(n)+delta

static func curve(line: Dictionary) -> Curve2D:
	var c:=Curve2D.new()
	c.bake_interval=0.25
	for n in line.nodes: c.add_point(point(n),Vector2(n[2],n[3]),Vector2(n[4],n[5]))
	if line.closed and c.point_count>1: c.add_point(c.get_point_position(0),c.get_point_in(0),c.get_point_out(0))
	return preload("path_pattern.gd").apply(c,line) if line.has("pattern") else c

static func split(line: Dictionary,p: Vector2) -> void:
	# de Casteljau 分割で元の曲線を変えずに点を足す。
	var best:=INF
	var segment:=-1
	var t:=0.5
	for i in line.nodes.size()-(0 if line.closed else 1):
		var a:Array=line.nodes[i]
		var b:Array=line.nodes[(i+1)%line.nodes.size()]
		for k in range(1,32):
			var u:=k/32.0
			var v:=point(a).bezier_interpolate(point(a)+Vector2(a[4],a[5]),point(b)+Vector2(b[2],b[3]),point(b),u)
			var d:=v.distance_squared_to(p)
			if d<best: best=d; segment=i; t=u
	if segment<0: return
	var a:Array=line.nodes[segment]
	var b:Array=line.nodes[(segment+1)%line.nodes.size()]
	var p0:=point(a)
	var p3:=point(b)
	var p1:=p0+Vector2(a[4],a[5])
	var p2:=p3+Vector2(b[2],b[3])
	var v0:=p0.lerp(p1,t)
	var v1:=p1.lerp(p2,t)
	var v2:=p2.lerp(p3,t)
	var left:=v0.lerp(v1,t)
	var right:=v1.lerp(v2,t)
	var mid:=left.lerp(right,t)
	a[4]=v0.x-p0.x; a[5]=v0.y-p0.y
	b[2]=v2.x-p3.x; b[3]=v2.y-p3.y
	line.nodes.insert(segment+1,[mid.x,mid.y,left.x-mid.x,left.y-mid.y,right.x-mid.x,right.y-mid.y])

static func selection(path: Dictionary,size: Vector2i) -> EditorSelectionMask:
	var mask:=EditorSelectionMask.new(size)
	for line in path.lines:
		if not line.closed or line.nodes.size()<3: continue
		var poly:=curve(line).get_baked_points()
		for y in size.y:
			for x in size.x:
				var p:=Vector2i(x,y)
				if Geometry2D.is_point_in_polygon(Vector2(p)+Vector2.ONE*0.5,poly): mask.set_value(p,1-mask.value(p))
	return mask

static func from_selection(mask: EditorSelectionMask) -> Array:
	var bits:=BitMap.new()
	bits.create(mask.dimensions)
	for y in mask.dimensions.y:
		for x in mask.dimensions.x:
			bits.set_bit(x,y,mask.value(Vector2i(x,y))>=0.5)
	var lines: Array=[]
	for polygon in bits.opaque_to_polygons(Rect2i(Vector2i.ZERO,mask.dimensions),0.1):
		var nodes: Array=[]
		for p in polygon: nodes.append(node(p))
		lines.append({"closed":true,"nodes":nodes})
	return lines

# 保存した範囲がない線は、従来の高さの単位で読み込む。
static func height_range(line:Dictionary,relative:bool) -> Vector2:
	var low := -255. if relative else 0.
	var key := "relative_height_range" if relative else "absolute_height_range"
	return saved_range(line.get(key),Vector2(low,255.),low,255.)

# JSONに保存できる数値の組を、設定できる範囲内に戻す。
static func saved_range(values:Variant,fallback:Vector2,low:float,high:float) -> Vector2:
	if not values is Array or values.size()!=2:return fallback
	if not (values[0] is float or values[0] is int) or not (values[1] is float or values[1] is int):return fallback
	var a:=float(values[0])
	var b:=float(values[1])
	if not is_finite(a) or not is_finite(b):return fallback
	return Vector2(clampf(minf(a,b),low,high),clampf(maxf(a,b),low,high))

# 横軸は曲線の弧長で正規化し、表示と彫り込みで同じ値を使う。
static func profile(line:Dictionary, level:Callable, relative:bool):
	var shape:=preload("repeat_curve.gd").new()
	var key:="relative_height" if relative else "absolute_height"
	var path:=curve(line)
	var length:=path.get_baked_length()
	shape.span_cells=maxf(1.,length)
	if line.has(key):
		shape.from_dict(line[key])
	elif line.nodes.size()>0:
		var a:=.5 if relative else float(level.call(path.sample_baked(0)))/255.0
		var b:=.5 if relative else float(level.call(path.sample_baked(length)))/255.0
		shape.configure(PackedVector2Array([Vector2(0,a),Vector2(1,b)]),PackedByteArray([0,0]))
	return shape

static func profile_point(shape,t:float,h:float) -> void:
	var points:PackedVector2Array=shape.nodes.duplicate()
	var flags:PackedByteArray=shape.smooth.duplicate()
	var i:=0
	while i<points.size() and points[i].x<t-0.00001:i+=1
	if i<points.size() and absf(points[i].x-t)<0.00001:points[i].y=h
	else:points.insert(i,Vector2(t,h));flags.insert(i,1)
	shape.configure(points,flags)

static func station(line:Dictionary,i:int,path:Curve2D=null) -> float:
	if i==0:return 0
	if i==line.nodes.size()-1 and not line.closed:return 1
	if path==null:path=curve(line)
	return path.get_closest_offset(point(line.nodes[i]))/maxf(.0001,path.get_baked_length())

# パスを動かしたときも、各曲線の節を元の測点に合わせる。
static func remap_profile(before:Dictionary,line:Dictionary) -> void:
	if before.nodes.size()!=line.nodes.size() or line.nodes.size()<2 or line.nodes==before.nodes:return
	for key in ["absolute_height","relative_height","width_curve","soft_curve","terrain_width_curve"]:
		if not line.has(key):continue
		var profile:Dictionary=line[key].duplicate(true)
		var repeat:Array=profile.get("repeat_settings",[1,0,false,false])
		if repeat[0]!=1 or repeat[1]!=0:continue
		var old:=[0.];var next:=[0.]
		for i in range(1,line.nodes.size()):
			var a:=station(before,i);var b:=station(line,i)
			if a>old.back() and b>next.back():old.append(a);next.append(b)
		if old.back()<1. and next.back()<1.:old.append(1.);next.append(1.)
		for row in profile.get("points",[]):
			var x:=float(row[0])
			if x<=0. or x>=1.:continue
			for j in range(1,old.size()):
				if x<=old[j]+.000001:
					row[0]=lerpf(next[j-1],next[j],clampf(inverse_lerp(old[j-1],old[j],x),0,1));break
		line[key]=profile
