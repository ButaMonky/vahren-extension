extends RefCounted
const SizeTools := preload("layer_size.gd")
const METHODS := ["輝度","平均","最大値","赤","緑","青","透明さ","段彩の凡例","色ごとの割り当て"]
const LEGENDS := [["2058a0","428b46","e1cc58","89512e","ffffff"],["000000","ffffff"],["8900ff","005bff","00ce6c","ffdc00","ff3311"]]

static func lab(c: Color) -> Vector3:
	var rgb := c.srgb_to_linear()
	var xyz := Vector3((0.4124564*rgb.r+0.3575761*rgb.g+0.1804375*rgb.b)/0.95047,0.2126729*rgb.r+0.7151522*rgb.g+0.072175*rgb.b,(0.0193339*rgb.r+0.119192*rgb.g+0.9503041*rgb.b)/1.08883)
	for i in 3: xyz[i]=pow(xyz[i],1.0/3.0) if xyz[i]>0.00885645 else 7.787037*xyz[i]+16.0/116
	return Vector3(116*xyz.y-16,500*(xyz.x-xyz.y),200*(xyz.y-xyz.z))

static func nearest(p: Vector3,points: PackedVector3Array) -> int:
	var id := 0
	var distance := INF
	for i in points.size():
		var d := p.distance_squared_to(points[i])
		if d<distance:
			distance=d
			id=i
	return id

static func palette(image: Image,count: int) -> Array:
	var colors := PackedVector3Array()
	var seen := {}
	var step := maxi(1,image.get_width()*image.get_height()/8192)
	for i in range(0,image.get_width()*image.get_height(),step):
		var c := image.get_pixel(i%image.get_width(),i/image.get_width())
		if c.a==0: continue
		var v := Vector3(c.r,c.g,c.b)
		if not seen.has(v): seen[v]=1
		else: seen[v]+=1
	var freq := PackedInt32Array()
	for c in seen:
		colors.append(c)
		freq.append(seen[c])
	if colors.is_empty(): return [{"color":"000000","height":0,"terrain":""}]
	var points := PackedVector3Array([colors[0]])
	# 決定的な最遠点初期化。各色の出現数を重みにして k 平均を反復する。
	while points.size()<mini(count,colors.size()):
		var far := -1.0
		var next := colors[0]
		for c in colors:
			var d := c.distance_squared_to(points[nearest(c,points)])
			if d>far:
				far=d
				next=c
		points.append(next)
	for _iteration in 20:
		var sums := PackedVector3Array()
		var weights := PackedInt32Array()
		sums.resize(points.size())
		weights.resize(points.size())
		for i in colors.size():
			var id := nearest(colors[i],points)
			sums[id]+=colors[i]*freq[i]
			weights[id]+=freq[i]
		var changed := false
		for i in points.size():
			if weights[i]==0: continue
			var c := sums[i]/weights[i]
			changed=changed or points[i].distance_squared_to(c)>0.000001
			points[i]=c
		if not changed: break
	var out := []
	for c in points: out.append({"color":Color(c.x,c.y,c.z).to_html(false),"height":0,"terrain":""})
	return out

static func ramp_sample(p: Vector3,ramp: PackedVector3Array) -> Vector2:
	var result := Vector2(0,INF)
	for i in range(1,ramp.size()):
		var a := ramp[i-1]
		var delta := ramp[i]-a
		var t := clampf((p-a).dot(delta)/maxf(delta.length_squared(),0.00001),0,1)
		var distance := p.distance_to(a+delta*t)
		if distance<result.y: result=Vector2((i-1+t)/(ramp.size()-1),distance)
	return result

static func convert(ed,img: Image,opts: Dictionary) -> Dictionary:
	var sea: int = ed._height_ui.sea_level()
	var dims := img.get_size()
	var l: Dictionary = ed.layer_stack.sheet(opts.get("name","画像"),dims)
	var method: int = opts.get("method",0)
	var ramp := PackedVector3Array()
	for color in opts.get("legend",LEGENDS[0]): ramp.append(lab(Color.from_string(color,Color.BLACK)))
	var entries: Array = opts.get("palette",[])
	var points := PackedVector3Array()
	for entry in entries:
		var c := Color.from_string(entry.color,Color.BLACK)
		points.append(Vector3(c.r,c.g,c.b))
	var key: Color=opts.get("key_color",Color.WHITE)
	var keyed: bool = opts.get("key",false)
	var k_lab := lab(key)
	for y in dims.y:
		for x in dims.x:
			var i := x+y*dims.x
			var c := img.get_pixel(x,y)
			var w := c.a if opts.get("alpha",true) else 1.0
			if keyed and lab(c).distance_to(k_lab)<=opts.get("key_threshold",0.0): w=0
			var value := 0.0
			match method:
				0:
					var linear := c.srgb_to_linear()
					value=c.r if img.get_meta("gray16",false) else 0.2126*linear.r+0.7152*linear.g+0.0722*linear.b
				1: value=(c.r+c.g+c.b)/3
				2: value=maxf(c.r,maxf(c.g,c.b))
				3,4,5,6: value=c[method-3]
				7:
					var result := ramp_sample(lab(c),ramp)
					value=result.x
					if result.y>opts.get("threshold",20) and opts.get("reject",true): w=0
				8:
					if not entries.is_empty():
						var entry: Dictionary=entries[nearest(Vector3(c.r,c.g,c.b),points)]
						l.heights[i]=clampf(sea+float(entry.height),0,255)
						if w>=0.5: l.terrain[i]=entry.terrain
			if method!=8:
				if opts.get("invert",false): value=1.0-value
				l.heights[i]=clampf(sea+lerpf(opts.get("low",0),opts.get("high",64),value),0,255)
			l.influence[i]=w
	var radius: float=opts.get("radius",0 if img.get_meta("gray16",false) else 1)
	if radius>0:
		var reach:=ceili(radius)
		var src: PackedFloat32Array=l.heights
		for y in dims.y:
			for x in dims.x:
				var sum := 0.0
				var weight := 0.0
				for yy in range(maxi(0,y-reach),mini(dims.y,y+reach+1)):
					for xx in range(maxi(0,x-reach),mini(dims.x,x+reach+1)):
						var j:=yy*dims.x+xx
						var coverage:float=clampf(radius+1-absi(x-xx),0,1)*clampf(radius+1-absi(y-yy),0,1)*l.influence[j]
						sum+=src[j]*coverage
						weight+=coverage
				if weight>0: l.heights[y*dims.x+x]=sum/weight
	var size: Vector2i=opts.get("size",dims)
	if opts.get("fit",false):
		size=Vector2i((Vector2(dims)*minf(float(ed.map.width)/dims.x,float(ed.map.height)/dims.y)).round()).max(Vector2i.ONE)
	if size!=dims:
		var result: Dictionary=ed.layer_stack.sheet(l.name,size)
		for y in size.y:
			for x in size.x:
				var p:=(Vector2(x,y)+Vector2(0.5,0.5))*Vector2(dims)/Vector2(size)-Vector2(0.5,0.5)
				var i:=y*size.x+x
				result.heights[i]=clampf(SizeTools.sample(l.heights,dims,p,opts.get("interpolation",1)),0,255)
				result.influence[i]=clampf(SizeTools.sample(l.influence,dims,p,opts.get("interpolation",1)),0,1)
				result.terrain[i]=l.terrain[SizeTools.index_at(dims,roundi(p.x),roundi(p.y))]
		l=result
	if opts.get("center",true): l.offset=(Vector2i(ed.map.width,ed.map.height)-size)/2
	for i in l.influence.size():
		if ed.selection_mask.active: l.influence[i]*=ed.selection_weight(l.offset+Vector2i(i%size.x,i/size.x))
	l.has_terrain=l.terrain.count("")<l.terrain.size()
	return l
