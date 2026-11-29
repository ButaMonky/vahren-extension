# 線から指定距離内のマスと、それぞれに一番近い測点を求める。
# 高さや選択量を含めず、地形の種類など別の筆にも同じ範囲を使える。
extends RefCounted

var stations:=PackedVector2Array()
var cells:Array[Vector2i]=[]
var distances:=PackedFloat32Array()
var indices:=PackedInt32Array()
var area:=Rect2i()

# 従来と同じく弧長を半マス以下の間隔に分け、両端も測点に含める。
func add_curve(curve:Curve2D) -> void:
	var length:=curve.get_baked_length()
	if length<0.01:return
	var count:=maxi(1,ceili(length*2))
	for i in range(count+1):stations.append(curve.sample_baked(length*(float(i)/count)))

# 彫り込みの縦断は、従来の四角い筆先と半径の両方で切る。
# 同じマスに近い測点が現れた順を必要とする地形塗りにも渡せる。
func stamp_hits(extent:float,bounds:Rect2i,reach:int,visit:Callable) -> void:
	var closest:Dictionary[Vector2i,float]={}
	for i in stations.size():
		var p:=stations[i]
		var start:=Vector2i(p.floor())-Vector2i.ONE*reach
		var box:=Rect2i(start,Vector2i.ONE*(2*reach+1)).intersection(bounds)
		for y in range(box.position.y,box.end.y):
			for x in range(box.position.x,box.end.x):
				var cell:=Vector2i(x,y)
				var d:=p.distance_to(Vector2(cell)+Vector2.ONE*.5)
				if d<=extent and d<closest.get(cell,INF):
					closest[cell]=d
					visit.call(cell,i,d)

# 小さい幅と四角い筆先は、毎行一本の記録を使い回して元の順で距離を直接比較する。
func raster_clipped(extent:float,bounds:Rect2i,reach:int) -> void:
	var rows:Dictionary={}
	for i in stations.size():
		var p:=Vector2i(stations[i].floor())
		if p.x+reach<bounds.position.x or p.x-reach>=bounds.end.x:continue
		for y in range(maxi(bounds.position.y,p.y-reach),mini(bounds.end.y,p.y+reach+1)):
			if not rows.has(y):rows[y]=[]
			rows[y].append(i)
	var nearest:=PackedInt32Array()
	var best:=PackedFloat32Array()
	nearest.resize(bounds.size.x)
	best.resize(bounds.size.x)
	for y:int in rows:
		best.fill(INF)
		var first:=bounds.end.x
		var end:=bounds.position.x
		for i:int in rows[y]:
			var p:=stations[i]
			var left:=maxi(bounds.position.x,floori(p.x)-reach)
			var right:=mini(bounds.end.x,floori(p.x)+reach+1)
			first=mini(first,left)
			end=maxi(end,right)
			for x in range(left,right):
				var k:=x-bounds.position.x
				var d:=p.distance_to(Vector2(x+.5,y+.5))
				if d<=extent and d<best[k]:
					best[k]=d
					nearest[k]=i
		var row_start:=cells.size()
		for x in range(first,end):
			var k:=x-bounds.position.x
			if best[k]==INF:continue
			cells.append(Vector2i(x,y))
			indices.append(nearest[k])
			distances.append(best[k])
		if cells.size()>row_start:
			var run:=Rect2i(cells[row_start],Vector2i(cells[-1].x-cells[row_start].x+1,1))
			area=area.merge(run) if area.has_area() else run


# 各行が参照する測点はX順に揃える。同じ中心Xの点も元の測点順を保持する。
func raster(extent:float,bounds:Rect2i) -> void:
	if extent<=8.:
		raster_clipped(extent,bounds,ceili(extent))
		return
	var order:Array[int]=[]
	for i in stations.size():order.append(i)
	order.sort_custom(func(a:int,b:int):return stations[a].x<stations[b].x or (stations[a].x==stations[b].x and a<b))
	var rows:Dictionary={}
	for i in order:
		var p:=stations[i]
		if p.x+extent<bounds.position.x or p.x-extent>bounds.end.x:continue
		var first:=maxi(bounds.position.y,floori(p.y-extent-.5))
		var end:=mini(bounds.end.y,ceili(p.y+extent-.5)+1)
		for y in range(first,end):
			if not rows.has(y):rows[y]=[]
			rows[y].append(i)
	for y:int in rows:_row(y,rows[y],extent,bounds)

# 一行上では二点への距離の二乗差はXの一次式。近い方が入れ替わる最初の
# 整数Xを並べて、同じマスを多数の測点から繰り返し検査するのを避ける。
func _row(y:int,order:Array,extent:float,bounds:Rect2i) -> void:
	var winners:Array[int]=[]
	var starts:Array[int]=[]
	var center:=float(y)+.5
	var margin:=maxf(1.,extent*extent)*.000001
	var near_ties:Dictionary[int,bool]={}
	for i:int in order:
		var p:=stations[i]
		var py:=p.y-center
		var begin:=bounds.position.x
		while not winners.is_empty():
			var j:=winners.back() as int
			var q:=stations[j]
			var qy:=q.y-center
			if p.x==q.x:
				if p!=q and absf(py*py-qy*qy)<=margin:
					near_ties[i]=true
					near_ties[j]=true
				if py*py>qy*qy or (py*py==qy*qy and i>j):
					begin=bounds.end.x
					break
			else:
				var crossing:=(float(p.x)+q.x)*.5+(py*py-qy*qy)/(2.*(float(p.x)-q.x))-.5
				if absf(crossing-roundf(crossing))*2.*(float(p.x)-q.x)<=margin:
					near_ties[i]=true
					near_ties[j]=true
				# 同じ距離の交点は、パス上で先に置いた測点に属する。
				if crossing>=bounds.end.x:
					begin=bounds.end.x
					break
				if crossing>=bounds.position.x-1:
					begin=ceili(crossing) if i<j else floori(crossing)+1
				else:begin=bounds.position.x
				if begin>starts[-1]:break
			winners.pop_back()
			starts.pop_back()
			begin=bounds.position.x
		if begin<bounds.end.x:
			winners.append(i)
			starts.append(begin)
	var written:Array[Vector3i]=[]
	written.resize(winners.size())
	for k in winners.size():
		var i:=winners[k]
		var p:=stations[i]
		var dy:=p.y-center
		var span:=sqrt(maxf(0.,extent*extent-dy*dy))
		var left:=maxi(starts[k],floori(p.x-span-.5))
		var end:=mini(starts[k+1] if k+1<starts.size() else bounds.end.x,ceili(p.x+span-.5)+1)
		if end<=left:continue
		# 円周ぎりぎりの点は、従来の単精度の距離比較で境界を確定する。
		while left<end and p.distance_to(Vector2(left+.5,center))>extent:left+=1
		while left<end and p.distance_to(Vector2(end-.5,center))>extent:end-=1
		if end<=left:continue
		written[k]=Vector3i(left,end,cells.size()-left)
		var run:=Rect2i(left,y,end-left,1)
		area=area.merge(run) if area.has_area() else run
		for x in range(left,end):
			var cell:=Vector2i(x,y)
			cells.append(cell)
			indices.append(i)
			distances.append(p.distance_to(Vector2(cell)+Vector2.ONE*.5))
	if not near_ties.is_empty():_resolve_ties(y,margin,bounds,order,winners,starts,written,near_ties)

# ごく近い測点や交点では、単精度の距離で同点になる範囲だけ元の番号順を照合する。
# 二乗距離の差は各区間で直線。自分のXから離れるほど差が広がるのでそこで打ち切る。
func _resolve_ties(y:int,margin:float,bounds:Rect2i,order:Array,winners:Array[int],starts:Array[int],written:Array[Vector3i],near_ties:Dictionary[int,bool]) -> void:
	var pivot:=0
	for i:int in order:
		if not near_ties.has(i):continue
		var p:=stations[i]
		while pivot<winners.size() and stations[winners[pivot]].x<p.x:pivot+=1
		for side:int in [-1,1]:
			var k:=pivot-1 if side<0 else pivot
			while k>=0 and k<winners.size():
				var j:=winners[k]
				var q:=stations[j]
				var first:=starts[k]
				var last:=starts[k+1]-1 if k+1<winners.size() else bounds.end.x-1
				if i!=j and p!=q:
					var near:=last if side<0 else first
					var dx:=float(p.x)-q.x
					var dy:=float(p.y)-q.y
					var gap:=dx*(float(p.x)+q.x-2.*(near+.5))+dy*(float(p.y)+q.y-2.*(y+.5))
					if gap>margin:break
					if dx!=0.:
						var spread:=(margin-gap)/(2.*absf(dx))
						if spread<float(last-first):
							var limit:=near+side*floori(spread)
							if side<0:first=limit
							else:last=limit
					var run:=written[k]
					for x in range(maxi(first,run.x),mini(last+1,run.y)):
						var slot:=x+run.z
						var d:=p.distance_to(Vector2(x+.5,y+.5))
						if d<distances[slot] or (d==distances[slot] and i<indices[slot]):
							distances[slot]=d
							indices[slot]=i
				k+=side
