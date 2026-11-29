# 間を空けた二打の間も、履歴の矩形には元の行が正しく入る。
extends SceneTree

func _initialize() -> void:
	var engine = ClassDB.instantiate("PaintNative")
	var size := Vector2i(8,6)
	var heights := PackedFloat32Array()
	var influence := PackedFloat32Array()
	for i in size.x * size.y:
		heights.append(20+i)
		influence.append(0.5)
	var passed := 0
	for alpha: PackedFloat32Array in [influence, PackedFloat32Array()]:
		var layer := {"size":size,"heights":heights,"influence":alpha}
		engine.begin_layer(layer,64,PackedFloat32Array(),{"diameter":1,"tool":"pencil","target":200})
		for point: Vector2i in [Vector2i(1,1),Vector2i(6,4)]:
			var dirty: Rect2i = engine.dab(Vector2(point)+Vector2.ONE*0.5)
			engine.write_layer_rect(layer,dirty)
		var patch: Dictionary = engine.end_layer()
		var rect := Rect2i(1,1,6,4)
		var correct: bool = rect == patch.rect
		for y in rect.size.y:
			for x in rect.size.x:
				var p := rect.position+Vector2i(x,y)
				var i := p.y*size.x+p.x
				var j := y*rect.size.x+x
				var painted := p==rect.position or p==rect.end-Vector2i.ONE
				var value := 200.0 if painted else 20.0+i
				correct = correct and patch.before.heights[j]==20+i and patch.after.heights[j]==value and layer.heights[i]==value and heights[i]==20+i
				if not alpha.is_empty():
					correct = correct and patch.before.influence[j]==0.5 and patch.after.influence[j]==(1.0 if painted else 0.5) and alpha[i]==0.5
		if correct: passed += 1
	print("筆跡から離れた行と履歴の試験：成功 %d、失敗 %d"%[passed,2-passed])
	quit(int(passed!=2))
