extends SceneTree
func roughness(a: PackedFloat32Array) -> float:
	var total:=0.0
	for y in 64:
		for x in range(1,64): total+=absf(a[64*y+x]-a[64*y+x-1])
	var low:float=Array(a).min()
	var high:float=Array(a).max()
	# Compare spatial variation at equal contrast; octave blending narrows the range.
	return total/(63*64)/maxf(.00001,high-low)
func _initialize() -> void:
	var core=ClassDB.instantiate("LayerNative")
	var r:=Rect2i(30,40,64,64)
	var opts:={"seed":91,"kind":1,"scale":16,"octaves":1}
	var one: PackedFloat32Array=core.noise_field(r,opts)
	var checks: Array[bool]=[one==core.noise_field(r,opts)]
	opts.seed=92
	checks.append(one!=core.noise_field(r,opts))
	opts.seed=91
	opts.scale=4
	checks.append(roughness(core.noise_field(r,opts))>roughness(one))
	opts.scale=16
	opts.octaves=6
	checks.append(roughness(core.noise_field(r,opts))>roughness(one))
	var prior:=[]
	var valid:=true
	for kind in 13:
		opts.kind=kind
		var values: PackedFloat32Array=core.noise_field(r,opts)
		valid=valid and values not in prior
		for v in values: valid=valid and v>=0 and v<=1
		prior.append(values)
	checks.append(valid)
	for kind in range(7,13):
		var config:={"kind":kind,"seed":831}
		var a:PackedFloat32Array=core.noise_field(r,config)
		checks.append(a==core.noise_field(r,config))
		config.seed=832
		checks.append(a!=core.noise_field(r,config))
	var n:=checks.count(true)
	print("ノイズ計算の試験：成功 %d、失敗 %d"%[n,checks.size()-n])
	quit(int(n!=checks.size()))
