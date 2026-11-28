# 単調な区間の端を越えない三次エルミート曲線。戦闘の実装から独立する。
extends RefCounted

var nodes := PackedVector2Array([Vector2.ZERO,Vector2.ONE])
var smooth := PackedByteArray([1,1])
var slopes := PackedFloat64Array([1,1])

func configure(points: PackedVector2Array,flags: PackedByteArray) -> bool:
	if points.size()<2 or points.size()!=flags.size() or points[0].x!=0 or points[-1].x!=1: return false
	for i in points.size():
		var p:=points[i]
		if not p.is_finite() or p.y<0 or p.y>1 or (i and p.x<=points[i-1].x): return false
	nodes=points.duplicate()
	smooth=flags.duplicate()
	var secants:=PackedFloat64Array()
	for i in range(nodes.size()-1):
		secants.append((nodes[i+1].y-nodes[i].y)/(nodes[i+1].x-nodes[i].x))
	slopes.resize(nodes.size())
	slopes[0]=secants[0]
	slopes[-1]=secants[-1]
	for i in range(1,nodes.size()-1):
		var a:=secants[i-1]
		var b:=secants[i]
		slopes[i]=(a+b)/2 if a*b>0 else 0.0
	for i in secants.size():
		var delta:=secants[i]
		if delta==0:
			slopes[i]=0
			slopes[i+1]=0
			continue
		var length:=Vector2(slopes[i]/delta,slopes[i+1]/delta).length()
		if length>3:
			slopes[i]*=3/length
			slopes[i+1]*=3/length
	return true

func sample(x: float) -> float:
	if x<=0: return nodes[0].y
	if x>=1: return nodes[-1].y
	var l:=0
	var r:=nodes.size()-1
	while r-l>1:
		var mid: int=(l+r)/2
		if nodes[mid].x>x: r=mid
		else: l=mid
	var a:=nodes[l]
	var b:=nodes[r]
	var width:=b.x-a.x
	var t:=(x-a.x)/width
	if not smooth[l] and not smooth[r]: return lerpf(a.y,b.y,t)
	var secant:=(b.y-a.y)/width
	var m0:=slopes[l] if smooth[l] else secant
	var m1:=slopes[r] if smooth[r] else secant
	var q:=1-t
	return clampf(q*q*(1+2*t)*a.y+t*t*(3-2*t)*b.y+width*t*q*(q*m0-t*m1),minf(a.y,b.y),maxf(a.y,b.y))

func to_dict() -> Dictionary:
	var rows:=[]
	for i in nodes.size(): rows.append([nodes[i].x,nodes[i].y,bool(smooth[i])])
	return {"points":rows}

func from_dict(data: Dictionary) -> bool:
	var points:=PackedVector2Array()
	var flags:=PackedByteArray()
	for row in data.get("points",[]):
		if not row is Array or row.size()!=3: return false
		for i in 2:
			if typeof(row[i]) not in [TYPE_FLOAT,TYPE_INT]: return false
		points.append(Vector2(row[0],row[1]))
		flags.append(int(bool(row[2])))
	return configure(points,flags)

func preset(index: int) -> void:
	var points:=PackedVector2Array([Vector2.ZERO])
	match index:
		1: points.append(Vector2(0.5,0.25))
		2: points.append(Vector2(0.5,0.75))
		3: points.append_array(PackedVector2Array([Vector2(0.25,0.1),Vector2(0.75,0.9)]))
		4:
			for i in range(1,4):
				points.append(Vector2(i/4.0-0.00001,(i-1)/3.0))
				points.append(Vector2(i/4.0,i/3.0))
	points.append(Vector2.ONE)
	var flags:=PackedByteArray()
	flags.resize(points.size())
	flags.fill(0 if index==4 else 1)
	configure(points,flags)
