extends SceneTree
func _initialize() -> void:
	var c:=preload("res://scripts/common/curve01.gd").new()
	var linear:=true
	for i in 101: linear=linear and is_equal_approx(c.sample(i/100.0),i/100.0)
	var pts:=PackedVector2Array([Vector2.ZERO,Vector2(0.2,0.7),Vector2(0.5,0.72),Vector2(0.75,0.1),Vector2.ONE])
	c.configure(pts,PackedByteArray([1,1,1,1,1]))
	var bounded:=true
	for j in range(1,pts.size()):
		for i in 101:
			var v: float=c.sample(lerpf(pts[j-1].x,pts[j].x,i/100.0))
			bounded=bounded and v>=minf(pts[j].y,pts[j-1].y)-0.00001 and v<=maxf(pts[j].y,pts[j-1].y)+0.00001
	var through:=is_equal_approx(c.sample(0.2),0.7)
	c.configure(pts,PackedByteArray([0,0,0,0,0]))
	var corner:=is_equal_approx(c.sample(0.1),0.35)
	var restored:=preload("res://scripts/common/curve01.gd").new()
	var saved: bool=restored.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))) and is_equal_approx(restored.sample(0.4),c.sample(0.4))
	var passed: int=[linear,bounded,through,corner,saved].count(true)
	print("曲線の試験：成功 %d、失敗 %d"%[passed,5-passed])
	quit(int(passed!=5))
