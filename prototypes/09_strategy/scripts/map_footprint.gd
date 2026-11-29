extends RefCounted

static func decode(ranges: Array,length: int) -> PackedByteArray:
	var cells:=PackedByteArray()
	if ranges.is_empty(): return cells
	cells.resize(length)
	for pair in ranges:
		if not pair is Array or pair.size()!=2: continue
		var start:=maxi(0,int(pair[0]))
		for i in range(start,mini(length,int(pair[0])+int(pair[1]))): cells[i]=1
	return cells

static func encode(cells: PackedByteArray) -> Array:
	var out:=[]
	var i:=0
	while i<cells.size():
		if cells[i]==0:
			i+=1
			continue
		var start:=i
		while i<cells.size() and cells[i]!=0: i+=1
		out.append([start,i-start])
	return out

static func set_ranges(d: Dictionary,cells: PackedByteArray) -> void:
	var ranges:=encode(cells)
	if ranges.is_empty(): d.erase("void")
	else: d["void"]=ranges
	set_version(d)

static func set_version(d: Dictionary) -> void:
	d.version=2 if d.has("cover") or d.has("side") or d.has("sea") or d.has("void") or d.has("edges") or d.has("slope_threshold") else 1

static func ground_bounds(m) -> Rect2i:
	var size:=Vector2i(m.width,m.height)
	if m.void_cells.is_empty(): return Rect2i(Vector2i.ZERO,size)
	var lo:=size
	var hi:=Vector2i(-1,-1)
	for i in m.void_cells.size():
		if m.void_cells[i]: continue
		var c:=Vector2i(i%size.x,i/size.x)
		lo=lo.min(c)
		hi=hi.max(c)
	return Rect2i(lo,hi-lo+Vector2i.ONE) if hi.x>=0 else Rect2i(0,0,1,1)
