extends SceneTree

# 同じ番号、512離れた番号、負、未登録、値0を混ぜ、分類表を呼び出しごとに変更する。
const Dense = preload("res://scripts/dense_battle_fx.gd")
class Ground:
	var native = ClassDB.instantiate("TerrainNative")
	func ground_at(x: float, y: float) -> float:
		return native.ground_at(x, y)

var renderer := Ground.new()
func world(x: float, y: float, z: float) -> Vector2:
	return Vector2((x-y)*16, (x+y)*8-z*2)

func _initialize() -> void:
	if renderer.native == null or not renderer.native.has_method(&"compact_dense"):
		print("SKIP compact_dense unavailable")
		quit()
		return
	var d := Dense.new()
	var shots := PackedFloat32Array()
	var looks := PackedFloat32Array()
	var frames := PackedInt32Array()
	var ids := [-1,511,1023,0,512,1024,-512,1000000000,-1000000000,7]
	var original := [[],[],[],[],[]]
	for i in 1200:
		var part: int = ids[(i/6)%ids.size()]
		var layer := 0 if i<600 else 1+i%4
		var size := 320 if layer==0 else 32
		shots.append_array(PackedFloat32Array([part,0,0,0,0,size,size,0]))
		looks.append_array(PackedFloat32Array([0,255,0,0]))
		original[layer].append(i)
	var counts := {}
	for step in 6:
		d.families.clear()
		d._waves.clear()
		for k in ids.size():
			if (k+step)%4==0: continue
			d.families[ids[k]] = [0,-1,2][(step+k)%3]
			if (k+step)%3==0: d._waves[ids[k]] = k+1
		var ref_rows := original.duplicate(true)
		var rows := original.duplicate(true)
		d.removed = 0
		d._compact_script(ref_rows,shots,looks,self,frames)
		var removed: int = renderer.native.compact_dense(rows,shots,looks,frames,d.families,d._waves,Vector2.ZERO,Vector3(16,8,2))
		if removed!=d.removed or removed<=0 or rows!=ref_rows:
			push_error("dense lookup mismatch %d" % step)
			quit(1)
			return
		counts[removed] = true
	print("LOOKUP 6 variants ",counts.size())
	quit(int(counts.size()<2))
