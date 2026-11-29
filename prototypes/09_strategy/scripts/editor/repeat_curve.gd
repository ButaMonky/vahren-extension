extends "../common/curve01.gd"

# Anchors stay ordered by X. Manual controls are offsets from the anchor.
var handles:Dictionary={}
var cycles:=1
var length_cells:=0.
var span_cells:=1.
var mirror:=false
var accumulate:=false

func configure(points:PackedVector2Array,flags:PackedByteArray) -> bool:
	var old:=nodes.duplicate()
	if not super.configure(points,flags):return false
	if old.size()!=points.size():
		var keep:Dictionary={}
		for i:int in handles:
			var j:=points.find(old[i])
			if j>=0:keep[j]=handles[i]
		handles=keep
	return true

func control(i:int,side:int) -> Vector2:
	var j:=i+side
	if j<0 or j>=nodes.size():return nodes[i]
	var dx:float=(nodes[j].x-nodes[i].x)/3.
	var delta:=Vector2(dx,dx*slopes[i]) if smooth[i] else (nodes[j]-nodes[i])/3.
	if handles.has(i) and handles[i].has(side):delta=handles[i][side]
	var p:=nodes[i]+delta
	p.x=clampf(p.x,minf(nodes[i].x,nodes[j].x),maxf(nodes[i].x,nodes[j].x))
	p.y=clampf(p.y,0,1)
	return p

func set_control(i:int,side:int,p:Vector2) -> void:
	if i<0 or i+side<0 or i+side>=nodes.size():return
	var delta:=p-nodes[i]
	delta.x=side*clampf(side*delta.x,.000001,absf(nodes[i+side].x-nodes[i].x)*.5)
	if not handles.has(i):handles[i]={}
	handles[i][side]=delta
	if smooth[i] and i-side>=0 and i-side<nodes.size():
		var distance:=control(i,-side).distance_to(nodes[i])
		handles[i][-side]=-delta.normalized()*distance

func unit_sample(x:float) -> float:
	if handles.is_empty():return super.sample(x)
	if x<=0:return nodes[0].y
	if x>=1:return nodes[-1].y
	var r:=1
	while nodes[r].x<x:r+=1
	var a:=nodes[r-1];var b:=nodes[r]
	if not handles.has(r-1) and not handles.has(r):return super.sample(x)
	var h:=control(r-1,1);var k:=control(r,-1)
	var lo:=0.;var hi:=1.
	for step in 20:
		var t:=(lo+hi)*.5
		if a.bezier_interpolate(h,k,b,t).x<x:lo=t
		else:hi=t
	return a.bezier_interpolate(h,k,b,(lo+hi)*.5).y

func periods() -> float:
	return span_cells/length_cells if length_cells>0 else float(cycles)

func sample(x:float) -> float:
	var t:=clampf(x,0,1)*periods()
	var i:=floori(t)
	var u:=t-i
	if x>=1 and is_zero_approx(u) and i>0:i-=1;u=1.
	var reversed:=mirror and i%2==1
	var val:=unit_sample(1.-u if reversed else u)
	if accumulate and not mirror:val+=i*(nodes[-1].y-nodes[0].y)
	return clampf(val,0,1)

func expand_repeats() -> void:
	var stops:Dictionary={0.:true,1.:true}
	var count:=periods()
	for i in ceili(count):
		var boundary:=float(i)/count
		if i>0 and boundary<1:stops[boundary]=true;stops[maxf(0,boundary-minf(.00001,.0001/count))]=true
		for point in nodes:
			var x:float=(i+(1.-point.x if mirror and i%2 else point.x))/count
			if x>0 and x<1:stops[x]=true
		for j in 64:
			var x:float=(i+j/64.)/count
			if x>0 and x<1:stops[x]=true
	var xs:=stops.keys();xs.sort()
	var pts:=PackedVector2Array();var flags:=PackedByteArray()
	for x in xs:
		var p:=Vector2(x,sample(x))
		if not pts.is_empty() and pts[-1].x>=p.x:continue
		pts.append(p);flags.append(0)
	cycles=1;length_cells=0;mirror=false;accumulate=false;handles.clear()
	configure(pts,flags)

func to_dict() -> Dictionary:
	var data:=super.to_dict()
	var rows:=[]
	for i:int in handles:
		for side:int in handles[i]:
			var d:Vector2=handles[i][side];rows.append([i,side,d.x,d.y])
	if not rows.is_empty():data.handles=rows
	data.repeat_settings=[cycles,length_cells,mirror,accumulate]
	return data

func from_dict(data:Dictionary) -> bool:
	if not super.from_dict(data):return false
	handles.clear()
	for row in data.get("handles",[]):
		if row is Array and row.size()==4:
			var i:=int(row[0]);var side:=int(row[1])
			if i>=0 and i<nodes.size() and absi(side)==1 and i+side>=0 and i+side<nodes.size():
				if not handles.has(i):handles[i]={}
				handles[i][side]=Vector2(row[2],row[3])
	var r:Array=data.get("repeat_settings",[1,0,false,false])
	if r.size()==4:cycles=clampi(int(r[0]),1,256);length_cells=maxf(0,r[1]);mirror=bool(r[2]);accumulate=bool(r[3])
	return true

# 縦断の波は編集可能な点で表し、従来の高さ曲線と同じ形式で保存する。
func set_height_shape(shape: String, relative: bool, range_amplitude := -1.) -> void:
	if shape=="ベジェ":
		var flags:=smooth.duplicate()
		flags.fill(1)
		configure(nodes,flags)
		return
	handles.clear()
	if shape=="直線":
		configure(PackedVector2Array([nodes[0],nodes[-1]]),PackedByteArray([0,0]))
		return
	var amplitude:=range_amplitude if range_amplitude>=0 else 16.0/(510.0 if relative else 255.0)
	var lowest:=nodes[0].y
	var highest:=lowest
	for point in nodes:
		lowest=minf(lowest,point.y)
		highest=maxf(highest,point.y)
	var center:=clampf((lowest+highest)*0.5,amplitude,1.0-amplitude)
	var triangle:=shape=="三角波"
	var segments:=4 if triangle else 16
	var points:=PackedVector2Array()
	var flags:=PackedByteArray()
	for i in range(segments+1):
		var t:=float(i)/segments
		var value:=sin(TAU*t)
		if shape=="コサイン波": value=cos(TAU*t)
		elif triangle: value=1.0-4.0*absf(fposmod(t+0.25,1.0)-0.5)
		points.append(Vector2(t,center+amplitude*value))
		flags.append(0 if triangle else 1)
	configure(points,flags)

func preset(index:int) -> void:
	handles.clear()
	super.preset(index)
