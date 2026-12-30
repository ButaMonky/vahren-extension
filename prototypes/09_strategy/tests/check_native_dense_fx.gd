extends SceneTree
const Dense = preload("res://scripts/dense_battle_fx.gd")
class Ground:
	var native = ClassDB.instantiate("TerrainNative")
	var _hw := 16
	var _hh := 8
	var _px := 2.0
	func ground_at(x: float, y: float) -> float:
		return native.ground_at(x,y)

var renderer := Ground.new()
var off := Vector2(-128,784)

func world(x: float,y: float,z: float) -> Vector2:
	return Vector2((x-y)*16,(x+y)*8-z*2)+off

func _initialize() -> void:
	if not renderer.native.has_method(&"compact_dense"):
		print("SKIP old library")
		quit()
		return
	var d := Dense.new()
	d.families={1:1,2:-1,3:3}
	d._waves={4:1,5:2}
	var failures := 0
	var checked := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3204
	for sample in 48:
		var rows := [[],[],[],[],[]]
		var shots := PackedFloat32Array()
		var looks := PackedFloat32Array()
		var frames := PackedInt32Array()
		for i in 1024:
			var part := rng.randi_range(0,5)
			var x := float(rng.randi_range(-2,1))
			var y := float(rng.randi_range(-1,1))
			var size := rng.randi_range(1,4)*256 if part>=4 else rng.randi_range(2,4)*16
			var z := 16 if part==2 and i%3==0 else 0
			var layer: int = 0 if part>=4 else [0,1,3,4][i%4]
			rows[layer].append(i)
			if z>0: rows[2].append(i)
			shots.append_array(PackedFloat32Array([part,x,y,0,0,size,size,i%2]))
			if sample%5!=0: looks.append_array(PackedFloat32Array([z,255-i%2 if part<4 else i%150,1,45]))
			if sample%3!=0: frames.append(i%2)
		if sample%2==1:
			for layer in 5: rows[layer]=PackedInt32Array(rows[layer])
		var reference := rows.duplicate(true)
		d.removed=0
		d._compact_script(reference,shots,looks,self,frames)
		var removed := d.removed
		var native_count: int=renderer.native.compact_dense(rows,shots,looks,frames,d.families,d._waves,off,Vector3(16,8,2))
		if native_count!=removed or rows!=reference or removed==0: failures+=1
		checked+=1
	var invalid := PackedFloat32Array()
	invalid.resize(256*8)
	for k in [0,1,2]:
		invalid[k]=1.0e30
		var rows := [[0],[],[],[],[]]
		if renderer.native.compact_dense(rows,invalid,PackedFloat32Array(),PackedInt32Array(),d.families,d._waves,off,Vector3(16,8,2))!=-1 or rows[0]!=[0]: failures+=1
		d.compact(rows,invalid,PackedFloat32Array(),self,PackedInt32Array())
		if d.removed!=0 or rows[0]!=[0]: failures+=1
		invalid[k]=0
	print("NATIVE DENSE ",checked," FAIL ",failures)
	quit(int(failures!=0))
