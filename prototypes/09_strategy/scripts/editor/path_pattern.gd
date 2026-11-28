extends RefCounted

const BASES:=["ベジェ","直線（折れ線）","円／円弧","らせん"]
const WAVES:=["なし","サイン波","三角波","矩形波","のこぎり波","ジグザグ","ゆらぎ","コサイン波"]
const DEFAULTS:={"base":0,"wave":0,"amplitude":2.0,"by_length":0,"repeat":3.0,"period":10.0,"phase":0.0,"envelope":0,"side":0,"seed":1,"arc":360.0,"turns":2.0}

static func wave(index:int,cycle:float,noise:FastNoiseLite) -> float:
	var t:=fposmod(cycle,1)
	match index:
		1:return sin(TAU*t)
		2:return 1.0-4.0*absf(fposmod(t+.25,1)-.5)
		3:return 1.0 if t<.5 else -1.0
		4:return 2*t-1
		5:return 4*absf(t-.5)-1
		6:return noise.get_noise_1d(cycle)
		7:return cos(TAU*t)
	return 0

static func apply(base:Curve2D,line:Dictionary) -> Curve2D:
	var config:Dictionary=DEFAULTS.merged(line.get("pattern",{}),true)
	if line.nodes.size()<2:return base
	var kind:=int(config.base)
	var pts:=base.get_baked_points()
	if kind!=0:
		pts=PackedVector2Array()
		for n in line.nodes:pts.append(Vector2(n[0],n[1]))
		if kind==1 and line.closed:pts.append(pts[0])
		if kind>=2:
			var center:=pts[0]
			var ray:=pts[1]-center
			var radians:=TAU*float(config.turns) if kind==3 else deg_to_rad(float(config.arc))
			var count:=clampi(ceili(absf(radians)*ray.length()*3),12,32768)
			pts.clear()
			for i in range(count+1):
				var u:=float(i)/count
				pts.append(center+ray.rotated(radians*u)*(u if kind==3 else 1.0))
		base=Curve2D.new()
		base.bake_interval=.25
		for p in pts:base.add_point(p)
	if int(config.wave)==0:return base
	var length:=base.get_baked_length()
	if length<.001:return base
	var cycles:=length/maxf(.1,config.period) if int(config.by_length)==1 else float(config.repeat)
	var count:=clampi(ceili(maxf(length*4,cycles*36)),2,65536)
	var noise:=FastNoiseLite.new()
	noise.seed=int(config.seed);noise.frequency=1
	var profile:=preload("repeat_curve.gd").new()
	if config.has("curve"):profile.from_dict(config.curve)
	var result:=Curve2D.new()
	result.bake_interval=.25
	for i in range(count+1):
		var u:=float(i)/count
		var distance:=u*length
		var axis:=base.sample_baked(minf(length,distance+.05))-base.sample_baked(maxf(0,distance-.05))
		var value:=wave(int(config.wave),u*cycles+config.phase/360.0,noise)
		if int(config.side)==1:value=absf(value)
		var envelope:=sin(PI*u) if int(config.envelope)==1 else (profile.sample(u) if int(config.envelope)==2 else 1.0)
		result.add_point(base.sample_baked(distance)+Vector2(-axis.y,axis.x).normalized()*value*float(config.amplitude)*envelope)
	return result

static func controls(tool,box:Container,height_tool:=false) -> void:
	var line=tool.current_line()
	var config:Dictionary=DEFAULTS.merged(line.get("pattern",{}),true)
	var fields: Array=[]
	if height_tool:
		# 専用道具では、波からベジェや直線に一回で戻せるよう一つの一覧にまとめる。
		var shape:=OptionButton.new()
		for item in BASES+WAVES.slice(1): shape.add_item(item)
		shape.select(int(config.base) if int(config.wave)==0 else BASES.size()+int(config.wave)-1)
		tool.ed._height_ui._row(box,"道筋の形",shape)
		shape.item_selected.connect(func(i):
			if i<BASES.size(): tool.set_pattern_options({"base":i,"wave":0})
			else: tool.set_pattern("wave",i-BASES.size()+1))
	else:
		fields=[["土台","base",BASES],["波","wave",WAVES]]
	fields.append_array([["繰り返し","by_length",["回数","1回の距離"]],["振れ幅の変わり方","envelope",["一定","両端で小さく","曲線"]],["向き","side",["両側","片側"]]])
	for field in fields:
		var key:String=field[1]
		var menu:=OptionButton.new()
		for item in field[2]:menu.add_item(item)
		menu.select(config[key])
		tool.ed._height_ui._row(box,field[0],menu)
		menu.item_selected.connect(func(i):tool.set_pattern(key,i))
	for field in [["振れ幅","amplitude",0,512],["回数","repeat",.1,256],["1回の距離","period",.1,4096],["位相 °","phase",0,360],["ゆらぎの種","seed",0,2147483647],["円弧 °","arc",1,360],["らせんの周回","turns",.1,32]]:
		var key:String=field[1]
		var spin:SpinBox=tool.ed._spin(field[2],field[3],config[key])
		spin.step=1 if key=="seed" else .1
		tool.ed._height_ui._row(box,field[0],spin)
		spin.value_changed.connect(func(v):tool.set_pattern(key,v))
	box.add_child(tool.ed._button("振れ幅の曲線",func():
		var d:=AcceptDialog.new()
		d.title="振れ幅の曲線"
		var chart=preload("curve_editor.gd").new()
		if tool.current_line().get("pattern",{}).has("curve"):chart.curve.from_dict(tool.current_line().pattern.curve)
		d.add_child(chart);tool.ed.add_child(d)
		d.confirmed.connect(func():tool.set_pattern("curve",chart.curve.to_dict());tool.set_pattern("envelope",2))
		d.visibility_changed.connect(func():if not d.visible:d.queue_free())
		d.popup_centered()))
	box.add_child(tool.ed._button("ふつうのパスにする",tool.freeze_pattern))
