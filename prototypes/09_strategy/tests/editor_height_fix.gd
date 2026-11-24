# 「段差をなおす・高さの刻み」（TASK-034）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_height_fix.gd
# 全部通れば最後に「段差と刻みの試験：成功 N、失敗 0」と出て、終了コード 0。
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


func max_diff(ed, cells: Array[Vector2i]) -> int:
	var worst := 0
	for c in cells:
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var n: Vector2i = c + d
			if ed.map.in_bounds(n):
				worst = maxi(worst, absi(ed.map.h_at(c) - ed.map.h_at(n)))
	return worst


func _initialize() -> void:
	# ---- 刻み ----
	check("刻み 1 はそのまま（四捨五入）", [HeightShapes.snap(7.4, 1), HeightShapes.snap(7.6, 1)], [7, 8])
	check("刻み 6", [HeightShapes.snap(8.0, 6), HeightShapes.snap(9.0, 6), HeightShapes.snap(2.9, 6)], [6, 12, 0])
	check("刻みも 0〜255", [HeightShapes.snap(300.0, 6), HeightShapes.snap(-5.0, 2)], [255, 0])
	check("刻み 0 以下は 1 と同じ", HeightShapes.snap(5.0, 0), 5)

	# ---- ならす（計算） ----
	var hs := {Vector2i(0, 0): 0, Vector2i(1, 0): 30, Vector2i(2, 0): 0}
	var get_h := func(c: Vector2i) -> int: return int(hs.get(c, 0))
	var inside := func(c: Vector2i) -> bool: return c.x >= 0 and c.x <= 2 and c.y == 0
	var only_mid: Array[Vector2i] = [Vector2i(1, 0)]
	var r1 := HeightShapes.relax(only_mid, 6, get_h, inside)
	check("外が動かないなら真ん中を下げる", r1[Vector2i(1, 0)], 6)
	var all3: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	var r2 := HeightShapes.relax(all3, 6, get_h, inside)
	check("全部なら差は 6 以下", absi(r2[Vector2i(0, 0)] - r2[Vector2i(1, 0)]) <= 6 and absi(r2[Vector2i(1, 0)] - r2[Vector2i(2, 0)]) <= 6, true)
	check("全部ならまわりも上がる", r2[Vector2i(0, 0)] > 0, true)
	check("毎回同じ結果", HeightShapes.relax(all3, 6, get_h, inside), r2)
	check("登れない段差の数（前）", HeightShapes.count_steep(all3, 6, get_h, inside), 2)
	var hs2 := r2
	var get_h2 := func(c: Vector2i) -> int: return int(hs2.get(c, 0))
	check("登れない段差の数（後）", HeightShapes.count_steep(all3, 6, get_h2, inside), 0)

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
	check("やり方の番号", tool.MODE_RELAX, 6)
	check("刻みの初期値", tool.snap_step, 1)
	ed._select_tool(ti)
	# 崖を作る
	for y in range(8, 14):
		for x in range(8, 14):
			ed.set_cell(Vector2i(x, y), "", 40, -1)
	tool.mode = tool.MODE_RELAX
	tool.shape = 1
	ed._select_tool(ti)
	ed._hover = Vector2i(5, 5)
	ed._begin_stroke()
	ed._hover = Vector2i(16, 16)
	ed._end_stroke()
	var area: Array[Vector2i] = []
	for y in range(5, 17):
		for x in range(5, 17):
			area.append(Vector2i(x, y))
	check("四角の中はならされる", max_diff(ed, area) <= 6, true)
	check("真ん中はまだ高い", ed.map.h_at(Vector2i(10, 10)) > 20, true)
	check("外は動かない", ed.map.h_at(Vector2i(4, 4)), 4)
	check("記録の名前", ed.history.undo_label(), "高さ")
	ed.undo()
	check("元に戻す", ed.map.h_at(Vector2i(8, 8)), 40)
	tool.shape = 0
	ed.brush = 2
	ed._hover = Vector2i(8, 10)
	check("状態の文字に数", tool.status_text().begins_with("段差をなおす：ブラシの中の登れない段差 "), true)
	# 刻み
	tool.mode = 2
	tool._flat_h = 20
	tool.snap_step = 6
	tool.shape = 0
	ed.brush = 0
	ed._hover = Vector2i(20, 20)
	ed._begin_stroke()
	ed._end_stroke()
	check("平らにする＋刻み 6：20 → 18", ed.map.h_at(Vector2i(20, 20)), 18)
	tool.mode = 0
	tool.amount = 4
	tool.snap_step = 6
	ed._hover = Vector2i(22, 22)
	ed._begin_stroke()
	ed._end_stroke()
	check("上げる＋刻み 6：4+4=8 → 6", ed.map.h_at(Vector2i(22, 22)), 6)
	tool.mode = tool.MODE_RAMP
	tool.end_h = 13
	tool.snap_step = 3
	ed._hover = Vector2i(0, 25)
	ed._begin_stroke()
	ed._hover = Vector2i(9, 25)
	ed._end_stroke()
	var ramp_ok := true
	for x in 10:
		if ed.map.h_at(Vector2i(x, 25)) % 3 != 0:
			ramp_ok = false
	check("坂も刻みにそろう", ramp_ok, true)
	tool.snap_step = 1
	for k in 3:
		await process_frame
	check("画面を作っても落ちない", is_instance_valid(ed), true)
	print("段差と刻みの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
