# レイヤーの重ね方と、実際の筆・履歴・部分更新が扱う値を照合する。
extends SceneTree

var passed := 0
var failed := 0

# 各条件の合否を数え、違った場合だけ内容を表示する。
func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)

# 3 マス分の背景または上のレイヤーを用意する。
func make_layer(level: float, alpha: float, terrain_id: String) -> Dictionary:
	var influence := PackedFloat32Array()
	if alpha >= 0.0:
		influence = PackedFloat32Array([alpha, alpha, alpha])
	var ids: Array[String] = [terrain_id, terrain_id, terrain_id]
	return {"size": Vector2i(3, 1), "offset": Vector2i.ZERO, "visible": true, "mode": "normal",
		"opacity": 1.0, "heights": PackedFloat32Array([level, level, level]), "influence": influence, "terrain": ids}

# 六つの数式、丸めるタイミング、地形のしきい値、矩形と位置の扱いを照合する。
func test_compose(engine) -> void:
	var low := make_layer(70, -1, "grass")
	var top := make_layer(90, 1, "road")
	top.opacity = 0.5
	var layers := [low, top]
	var rect := Rect2i(0, 0, 3, 1)
	var expected := {"normal":80, "lighten":80, "darken":70, "add":83, "subtract":57, "multiply":72}
	for mode in expected:
		top.mode = mode
		var out: Dictionary = engine.compose_rect(layers, rect, 64)
		check(out.heights[0] == expected[mode] and out.terrain[0] == "road", str(mode))
	top.mode = "normal"
	top.opacity = 0.49
	check(engine.compose_rect(layers, rect, 64).terrain[0] == "grass", "不透明度が半分未満")
	top.opacity = 1.0
	top.visible = false
	check(engine.compose_rect(layers, rect, 64).heights[0] == 70, "非表示")
	top.visible = true
	top.offset = Vector2i(1, 0)
	top.terrain[0] = ""
	top.heights[1] = 99
	var out: Dictionary = engine.compose_rect(layers, rect, 64)
	check(out.heights == PackedInt32Array([70, 90, 99]) and out.terrain == ["grass", "grass", "road"], "位置と地形なし")
	var ids: Array[String] = ["outside", "", "outside"]
	var map := PackedInt32Array([13, 13, 13])
	var part: Dictionary = engine.compose_into(layers, Rect2i(1, 0, 1, 1), 64, rect.size, map, ids, true)
	check(part.heights == PackedInt32Array([13, 90, 13]) and part.bytes == PackedByteArray([90]) and ids == ["outside", "grass", "outside"], "部分合成")
	ids[1] = "keep"
	engine.compose_into(layers, Rect2i(1, 0, 1, 1), 64, rect.size, map, ids, false)
	check(ids[1] == "keep", "高さだけを更新")
	var peak := make_layer(255, 1, "")
	peak.mode = "add"
	var cut := make_layer(90, 1, "")
	cut.mode = "subtract"
	check(engine.compose_rect([low, peak, cut], rect, 64).heights[1] == 229, "重ねる途中の上限")
	var fractional := make_layer(70.49, -1, "")
	var lift := make_layer(64.49, 1, "")
	lift.mode = "add"
	check(engine.compose_rect([fractional, lift], rect, 64).heights[0] == 71, "途中の小数を保持")

# 小数の筆、同じ場所へ重ねた筆、部分履歴、消しゴムを検査する。
func test_paint(engine, brush) -> void:
	var top := make_layer(190, 0, "road")
	var low := make_layer(80, -1, "grass")
	var selection := PackedFloat32Array([0, 0.5, 0])
	var pos := Vector2(1.5, 0.5)
	var options := {"target": 91, "opacity": 0.5, "diameter": 1}
	check(brush.begin_layer(top, 64, selection, options), "筆の開始")
	var dirty: Rect2i = brush.dab(pos)
	brush.write_layer_rect(top, dirty)
	check(dirty == Rect2i(1, 0, 1, 1) and top.heights[1] == 70.75 and top.influence[1] == 0.25, "透明な場所は基準から小数で描く")
	check(not brush.dab(pos).has_area(), "同じ一筆の上限")
	var patch: Dictionary = brush.end_layer()
	engine.apply_layer_patch(top, patch.rect, patch.before)
	check(top.heights[1] == 190 and top.influence[1] == 0, "矩形の履歴を戻す")
	engine.apply_layer_patch(top, patch.rect, patch.after)
	options = {"tool": "eraser", "opacity": 0.5}
	brush.begin_layer(top, 64, PackedFloat32Array(), options)
	brush.write_layer_rect(top, brush.dab(pos))
	check(top.heights[1] == 70.75 and top.influence[1] == 0.125, "消しゴムは影響度だけを減らす")
	brush.end_layer()
	options.opacity = 1
	brush.begin_layer(top, 64, PackedFloat32Array(), options)
	brush.write_layer_rect(top, brush.dab(pos))
	brush.end_layer()
	var out: Dictionary = engine.compose_rect([low, top], Rect2i(1, 0, 1, 1), 64)
	check(out.heights[0] == 80 and out.terrain[0] == "road", "高さを消すと下の高さが見え、上の地形は残る")
	brush.begin_layer(low, 64, PackedFloat32Array(), options)
	brush.write_layer_rect(low, brush.dab(pos))
	patch = brush.end_layer()
	check(low.heights[1] == 0 and not patch.after.has("influence"), "背景の消しゴム")
	top.lock_content = true
	check(not brush.begin_layer(top, 64, selection, options), "中身の鍵")

# 本物の拡張を読み込み、失敗があれば終了値で知らせる。
func _initialize() -> void:
	check(ClassDB.class_exists("LayerNative"), "レイヤー計算の読み込み")
	if failed == 0:
		var engine = ClassDB.instantiate("LayerNative")
		test_compose(engine)
		test_paint(engine, ClassDB.instantiate("PaintNative"))
	print("レイヤーのC++計算：成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
