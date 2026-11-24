# 「ブラシの効き方の曲線と強さ」（TASK-032）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_height_brush.gd
# 全部通れば最後に「ブラシの効き方の試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

const HeightShapes := preload("res://scripts/editor/height_shapes.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func _initialize() -> void:
	# ---- 曲線 ----
	check("効き方は 4 種類", HeightShapes.FALLOFFS, ["flat", "smooth", "sphere", "sharp"])
	check("名前", HeightShapes.FALLOFF_NAMES.size(), 4)
	for k in HeightShapes.FALLOFFS:
		check("真ん中は 1（%s）" % k, near(HeightShapes.falloff_weight(k, 0.0), 1.0), true)
	check("平らは端でも 1", HeightShapes.falloff_weight("flat", 0.9), 1.0)
	check("なめらか：半分で 0.5", near(HeightShapes.falloff_weight("smooth", 0.5), 0.5), true)
	check("なめらか：端で 0", near(HeightShapes.falloff_weight("smooth", 1.0), 0.0), true)
	check("丸：半分で √0.75", near(HeightShapes.falloff_weight("sphere", 0.5), sqrt(0.75)), true)
	check("とがり：半分で 0.25", near(HeightShapes.falloff_weight("sharp", 0.5), 0.25), true)
	check("外は切り詰める", [near(HeightShapes.falloff_weight("smooth", 2.0), 0.0), near(HeightShapes.falloff_weight("smooth", -1.0), 1.0)], [true, true])
	check("知らない名前は平ら", HeightShapes.falloff_weight("xxx", 0.7), 1.0)
	check("ブラシの効き目（大きさ 1・となり）", near(HeightShapes.brush_weight("sharp", Vector2i(6, 5), Vector2i(5, 5), 1), 0.25), true)
	check("ブラシの効き目（大きさ 0）", near(HeightShapes.brush_weight("sharp", Vector2i(5, 5), Vector2i(5, 5), 0), 1.0), true)

	# ---- エディター ----
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	ed.replace_map(ed.BattleMap.blank_dict(30, 30), false)
	var ti := -1
	for k in ed.tools.size():
		if ed.tools[k].title == "高さ":
			ti = k
	var tool = ed.tools[ti]
	check("初期は今まで通り（平ら・強さ 1）", [tool.falloff, tool.strength], ["flat", 1.0])
	ed._select_tool(ti)
	tool.shape = 0
	tool.mode = 0
	tool.amount = 10
	ed.brush = 2
	# 平ら・強さ 1：今まで通り全部 +10
	ed._hover = Vector2i(10, 10)
	ed._begin_stroke()
	ed._end_stroke()
	check("平ら：真ん中も端も +10", [ed.map.h_at(Vector2i(10, 10)), ed.map.h_at(Vector2i(12, 10))], [14, 14])
	ed.undo()
	# なめらか
	tool.falloff = "smooth"
	ed._begin_stroke()
	ed._end_stroke()
	var c0: int = ed.map.h_at(Vector2i(10, 10))
	var c1: int = ed.map.h_at(Vector2i(11, 10))
	var c2: int = ed.map.h_at(Vector2i(12, 10))
	check("なめらか：真ん中は +10", c0, 14)
	check("なめらか：外へ行くほど低い", c0 > c1 and c1 > c2 and c2 >= 4, true)
	check("なめらか：となりの値", c1, 4 + roundi(10 * HeightShapes.falloff_weight("smooth", 1.0 / 3.0)))
	ed.undo()
	# 強さ 0.25：4 回なぞると 1 回ぶん（小数をためるので丸めで消えない）
	tool.falloff = "flat"
	tool.strength = 0.25
	tool.amount = 2
	ed._begin_stroke()
	for k in 3:
		ed._apply_tool()
	ed._end_stroke()
	check("強さ 0.25 × 4 回 = 2", ed.map.h_at(Vector2i(10, 10)), 6)
	check("1 回の記録", ed.history.undo_label(), "高さ")
	ed.undo()
	check("元に戻す", ed.map.h_at(Vector2i(10, 10)), 4)
	# 平らにする（強さ 0.5 なら半分だけ近づく）
	tool.mode = 2
	tool._flat_h = 24
	tool.strength = 0.5
	ed._begin_stroke()
	ed._end_stroke()
	check("平らにする：強さ 0.5 で半分", ed.map.h_at(Vector2i(10, 10)), 14)
	ed.undo()
	tool.strength = 1.0
	ed._begin_stroke()
	ed._end_stroke()
	check("平らにする：強さ 1 は今まで通り", ed.map.h_at(Vector2i(12, 10)), 24)
	# 四角の形では効き方を使わない
	ed.undo()
	tool.mode = 0
	tool.amount = 10
	tool.falloff = "sharp"
	tool.shape = 1
	check("四角では効き目 1", tool.weight_at(Vector2i(0, 0)), 1.0)
	tool.shape = 0
	check("ブラシでは効き目が下がる", tool.weight_at(Vector2i(12, 10)) < 1.0, true)
	# 下げても 0 より下にならない
	tool.mode = 1
	tool.amount = 20
	tool.falloff = "flat"
	ed._begin_stroke()
	ed._end_stroke()
	check("0 より下にならない", ed.map.h_at(Vector2i(10, 10)), 0)
	ed._select_tool(ti)
	for k in 3:
		await process_frame
	check("画面を作っても落ちない", is_instance_valid(ed), true)
	print("ブラシの効き方の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
