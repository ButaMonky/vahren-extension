extends RefCounted

const Rail := preload("res://scripts/bridge_rail.gd")


# 等角投影での前縁。門の開口部は透明なので、列の最下端をそのまま
# 水平反転すると柱と梁が切れる。柱の支持点を通る線を開口部にも延長する。
static func columns(im: Image, props: Dictionary, ratio: float, band: float) -> PackedColorArray:
	var cells: Array = props.get("cells", [])
	var out := PackedColorArray()
	var w := im.get_width()
	var h := im.get_height()
	if band == 0 and (cells.size() < 2 or w < 32 or w > 1024 or h > 640 or props.get("decal",false)):
		return out
	var lo := Vector2i(100000,100000)
	var hi := -lo
	for c in cells:
		var p := Vector2i(c[0],c[1])
		lo = lo.min(p)
		hi = hi.max(p)
	var span := hi-lo+Vector2i.ONE
	if band > 0:
		if im.get_height()>w*0.81: return _tower(im,span,ratio,band)
		var rail: Image
		if props.get("walkable",false) and w >= 80 and w <= 1024 and cells.size() == span.x*span.y and absi(w-(span.x+span.y)*16)<=16:
			rail = Rail.detect(im,span)
		for x in w:
			var y := h
			while y>0 and im.get_pixel(x,y-1).a<0.5: y-=1
			var near_px := 0
			var far_px := 0
			if rail != null:
				for d in range(ceili(band),mini(y,64)):
					if rail.get_pixel(x,y-d-1).a < 0.5:
						if near_px > 0: break
						continue
					if near_px == 0: near_px = d
					far_px = d+1
			# 奥側の手すりと重なる範囲から、同じ柱色が続く部分だけ根元へ伸ばす。
			if far_px-near_px >= 10:
				var tone := im.get_pixel(x,y-near_px-1)
				while near_px>ceili(band) and im.get_pixel(x,y-near_px)==tone:
					near_px-=1
			out.append(Color(y,band,near_px,far_px))
		return out
	var long_side := maxi(span.x,span.y)
	var short_side := mini(span.x,span.y)
	if long_side < 2*short_side or ratio <= 0 or absf(w-(span.x+span.y)*16)>maxf(20,w*0.25):
		return out
	var bottom := PackedInt32Array()
	var a := -INF
	var b := -INF
	for x in w:
		var y := h
		while y>0 and im.get_pixel(x,y-1).a<0.8: y-=1
		bottom.append(y)
		if y == 0: continue
		a = maxf(a,y-ratio*(x+0.5))
		b = maxf(b,y+ratio*(x+0.5))
	if not is_finite(a): return out
	var corner := (b-a)/(2.0*ratio)
	if (corner-w*0.5)*(span.x-span.y)<=0: return out
	var hits := 0
	var first := w
	var last := 0
	var tol := clampf(w*0.045,3,7)
	for x in w:
		if bottom[x] == 0: continue
		var base := minf(a+ratio*(x+0.5),b-ratio*(x+0.5))
		if base-bottom[x] <= tol:
			hits+=1
			first=mini(first,x)
			last=maxi(last,x)
	if hits < w*0.18 or last-first < w*0.60: return out
	# 建物の上面を除き、開口上の軒と柱の側面を連続させる。
	var extent := maxf(1.0,(a+b)*0.5-long_side*16*ratio)
	# 門の空洞をまたぐ軒先。梁の下面から屋根上面の投影奥行きを除外する。
	var gaps := PackedFloat32Array()
	for x in range(first,last+1):
		var gap := minf(a+ratio*(x+0.5),b-ratio*(x+0.5))-bottom[x]
		if bottom[x]>0 and gap>extent*0.35: gaps.append(gap)
	if gaps.size()>w*0.18:
		gaps.sort()
		var opening := gaps[gaps.size()/2]
		extent = maxf(opening+3.0, extent-minf(short_side*16*ratio,(extent-opening)*0.65))
	for x in w:
		var base := minf(a+ratio*(x+0.5),b-ratio*(x+0.5))
		out.append(Color(base,-extent,0,0))
	return out

# 欄干が床端より奥にある分、鏡像は床端を軸にした場合より手前の絵に近い。
# 柱がある列の下端から推定し、細い手すりの空隙は保つ。
static func rail_offset(profile: PackedColorArray) -> float:
	var ends := PackedFloat32Array()
	for e in profile:
		if e.a-e.b >= 10: ends.append(e.b-e.g)
	if ends.size()<4: return 0.0
	ends.sort()
	return clampf(ends[ends.size()/4],0.0,16.0)

# 高い跳ね橋は占有菱形の奥辺より上に伸びる支柱と梁を抽出する。
# 両端に十分な立ち上がりがなく向きが曖昧な場合は元の推定を維持。
static func _tower(im: Image, span: Vector2i, ratio: float, band: float) -> PackedColorArray:
	var out := PackedColorArray()
	var w := im.get_width()
	var h := im.get_height()
	if w > 1024 or h > 640 or w < 96: return out
	var ridge := h-(span.x+span.y)*16*ratio
	var tip := (w+(span.y-span.x)*16)*0.5
	var left := 0
	var right := 0
	for x in w:
		var base := ridge+absf(x-tip)*ratio
		var top := 0
		while top<h and im.get_pixel(x,top).a<0.75: top+=1
		if base-top > w*0.24:
			if x<tip: left+=1
			else: right+=1
		var y := h
		while y>0 and im.get_pixel(x,y-1).a<0.5: y-=1
		out.append(Color(y,band,base,top))
	if maxi(left,right)<w*0.25 or mini(left,right)>maxi(left,right)*0.7:
		return PackedColorArray()
	var direction := 1 if left>right else -1
	for x in w:
		var base := ridge+(tip-x)*ratio*direction
		var edge := out[x]
		# 手前の床まで届かない鏡像と天板の上面を除く。
		var reach := 2*base-edge.r-edge.a
		edge.b = base
		# 梁と床の間の空洞で停止。柱が床まで続く列も天板の手前で切る。
		var stop := int(edge.a)
		var limit := mini(h, floori(base-band-16*ratio))
		while stop<limit and im.get_pixel(x,stop).a>=0.5: stop+=1
		edge.a = stop if reach>band and base-edge.a>maxf(24,w*0.12) and stop>edge.a else 0.0
		out[x] = edge
	return out
