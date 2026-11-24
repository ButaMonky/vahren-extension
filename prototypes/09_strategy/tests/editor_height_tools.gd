# 高さの道具の追加（坂を引く・段々を引く。TASK-011）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_height_tools.gd
# 全部通れば最後に「高さの道具の試験：成功 N、失敗 0」と出て、終了コード 0。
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


func line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for k in n + 1:
		out.append(a + (b - a) * k / maxi(1, n))
	return out


func _initialize() -> void:
	# ---- 計算 ----
	check("t：始め", HeightShapes.t_of(Vector2i(2, 2), Vector2i(2, 2), Vector2i(12, 2)), 0.0)
	check("t：終わり", HeightShapes.t_of(Vector2i(12, 2), Vector2i(2, 2), Vector2i(12, 2)), 1.0)
	check("t：真ん中", HeightShapes.t_of(Vector2i(7, 5), Vector2i(2, 2), Vector2i(12, 2)), 0.5)
	check("t：外は切り詰める", [HeightShapes.t_of(Vector2i(0, 2), Vector2i(2, 2), Vector2i(12, 2)), HeightShapes.t_of(Vector2i(20, 2), Vector2i(2, 2), Vector2i(12, 2))], [0.0, 1.0])
	check("t：同じマス", HeightShapes.t_of(Vector2i(5, 5), Vector2i(3, 3), Vector2i(3, 3)), 0.0)
	var l := line(Vector2i(0, 0), Vector2i(10, 0))
	var r := HeightShapes.ramp(l, Vector2i(0, 0), Vector2i(10, 0), 4, 24)
	check("坂の高さ", [r[Vector2i(0, 0)], r[Vector2i(5, 0)], r[Vector2i(10, 0)]], [4, 14, 24])
	check("坂は 1 マス 2 ずつ", r[Vector2i(3, 0)] - r[Vector2i(2, 0)], 2)
	var down := HeightShapes.ramp(l, Vector2i(0, 0), Vector2i(10, 0), 30, 0)
	check("下り坂", [down[Vector2i(0, 0)], down[Vector2i(10, 0)]], [30, 0])
	check("0〜255 に切り詰める", HeightShapes.ramp(l, Vector2i(0, 0), Vector2i(10, 0), 250, 300)[Vector2i(10, 0)], 255)
	var tr := HeightShapes.terraces(l, Vector2i(0, 0), Vector2i(10, 0), 0, 30, 4)
	check("段々：4 段", [tr[Vector2i(0, 0)], tr[Vector2i(2, 0)], tr[Vector2i(3, 0)], tr[Vector2i(5, 0)], tr[Vector2i(8, 0)], tr[Vector2i(10, 0)]], [0, 0, 10, 20, 30, 30])
	var tr2 := HeightShapes.terraces(l, Vector2i(0, 0), Vector2i(10, 0), 0, 30, 1)
	check("段々：段の数は 2 以上", [tr2[Vector2i(0, 0)], tr2[Vector2i(10, 0)]], [0, 30])
	var heights := {}
	for k in tr:
		heights[k] = tr[k]
	var vals: Array = []
	for k in l:
		vals.append(tr[k])
	var distinct := {}
	for v in vals:
		distinct[v] = true
	check("段々は段の数だけの高さ", distinct.size(), 4)
	check("中の段差（坂）", HeightShapes.max_step_within(r), 2)
	check("中の段差（段々）", HeightShapes.max_step_within(tr), 10)
	check("中の段差（1 マスだけ）", HeightShapes.max_step_within({Vector2i(1, 1): 9}), 0)

	# ---- エディター ----
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	ed.replace_map(ed.BattleMap.blank_dict(40, 30), false)
	var ti := -1
	for k in ed.tools.size():
		if ed.tools[k].title == "高さ":
			ti = k
	ed._select_tool(ti)
	var tool = ed.tools[ti]
	tool.mode = tool.MODE_RAMP
	tool.end_h = 24
	ed.brush = 0
	ed._select_tool(ti)
	check("坂は直線で引く", tool.uses_shape(), true)
	ed._hover = Vector2i(5, 10)
	ed._begin_stroke()
	ed._hover = Vector2i(15, 10)
	check("ドラッグ中の予定", [tool.planned().size(), tool.planned()[Vector2i(15, 10)]], [11, 24])
	check("状態の文字", tool.status_text().contains("登れる"), true)
	ed._end_stroke()
	check("坂を引いた", [ed.map.h_at(Vector2i(5, 10)), ed.map.h_at(Vector2i(10, 10)), ed.map.h_at(Vector2i(15, 10))], [4, 14, 24])
	check("線の外は変えない", ed.map.h_at(Vector2i(10, 12)), 4)
	check("記録の名前", ed.history.undo_label(), "高さ")
	ed.undo()
	check("元に戻す", ed.map.h_at(Vector2i(15, 10)), 4)
	ed.redo()
	check("やり直す", ed.map.h_at(Vector2i(15, 10)), 24)
	# 段々（幅あり）
	tool.mode = tool.MODE_TERRACE
	tool.end_h = 40
	tool.steps = 2
	ed.brush = 1
	ed._select_tool(ti)
	ed._hover = Vector2i(5, 20)
	ed._begin_stroke()
	ed._hover = Vector2i(9, 20)
	check("段々で崖ができると知らせる", tool.status_text().contains("登れない段差ができる"), true)
	ed._end_stroke()
	check("段々を引いた", [ed.map.h_at(Vector2i(5, 20)), ed.map.h_at(Vector2i(6, 20)), ed.map.h_at(Vector2i(8, 20)), ed.map.h_at(Vector2i(9, 20))], [4, 4, 40, 40])
	check("ブラシの幅も変える", ed.map.h_at(Vector2i(8, 21)), 40)
	# 右クリックで終わりの高さを採る
	tool.pick(Vector2i(9, 20))
	check("終わりの高さを採る", [tool.end_h, tool.mode], [40, tool.MODE_TERRACE])
	tool.mode = 2
	tool.pick(Vector2i(15, 10))
	check("平らにするの採り方は今まで通り", tool._flat_h, 24)
	for k in 3:
		await process_frame
	check("画面を作っても落ちない", is_instance_valid(ed), true)
	print("高さの道具の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
