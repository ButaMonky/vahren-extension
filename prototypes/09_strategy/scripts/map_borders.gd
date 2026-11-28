extends RefCounted

# 各マスから右・下への指定だけ記録する。隣のマスから見ても同じ境目になる。
var horizontal := {}
var vertical := {}

func read(raw: Dictionary, size: Vector2i) -> void:
	horizontal.clear()
	vertical.clear()
	for axis in ["h","v"]:
		var table: Dictionary=horizontal if axis=="h" else vertical
		for pair in raw.get(axis,[]):
			if not pair is Array or pair.size()!=2: continue
			var i:=int(pair[0])
			var value:=int(pair[1])
			if i<0 or i>=size.x*size.y or value not in [1,2]: continue
			if (axis=="h" and i%size.x==size.x-1) or (axis=="v" and i/size.x==size.y-1): continue
			table[i]=value

func export_at(width: int, size: Vector2i, offset:=Vector2i.ZERO) -> Dictionary:
	var result: Dictionary={}
	for axis in ["h","v"]:
		var table: Dictionary=horizontal if axis=="h" else vertical
		var keys:=table.keys()
		keys.sort()
		var rows: Array=[]
		for i: int in keys:
			var a:=Vector2i(i%width,i/width)+offset
			var b:=a+(Vector2i.RIGHT if axis=="h" else Vector2i.DOWN)
			var bounds:=Rect2i(Vector2i.ZERO,size)
			if bounds.has_point(a) and bounds.has_point(b): rows.append([a.y*size.x+a.x,table[i]])
		if not rows.is_empty(): result[axis]=rows
	return result

func packed(n: int) -> PackedByteArray:
	var bytes:=PackedByteArray()
	if horizontal.is_empty() and vertical.is_empty(): return bytes
	bytes.resize(n)
	for i: int in horizontal: bytes[i]=horizontal[i]
	for i: int in vertical: bytes[i]|=int(vertical[i])<<2
	return bytes

func get_value(a: Vector2i,b: Vector2i,width: int) -> int:
	var origin:=a.min(b)
	var i:=origin.y*width+origin.x
	if a.y==b.y and absi(a.x-b.x)==1: return horizontal.get(i,0)
	if a.x==b.x and absi(a.y-b.y)==1: return vertical.get(i,0)
	return 0
