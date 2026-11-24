# 「守り（マスク）」（TASK-033）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_mask.gd
# 全部通れば最後に「守りの試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func tool_index(ed, title: String) -> int:
	for k in ed.tools.size():
		if ed.tools[k].title == title:
			return k
	return -1


func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	ed.replace_map(ed.BattleMap.blank_dict(20, 16), false)
	var mi := tool_index(ed, "守り")
	check("守りの道具は配置区域の次", mi, 8)
	check("今までの道具の番号は変わらない", [ed.tools[0].title, ed.tools[1].title, ed.tools[3].title, ed.tools[7].title, ed.tools[ed.tools.size() - 1].title], ["地形を塗る", "高さ", "物を置く", "配置区域", "素材"])
	var mt = ed.tools[mi]
	check("キー", mt.key, KEY_V)
	check("初めは何も守っていない", [ed.mask.size(), ed.mask_count()], [20 * 16, 0])
	ed._select_tool(mi)
	check("選ぶと守った所を表示する", (ed.display.flags & ed.display.FLAG_MASK) != 0, true)

	# ---- 塗る ----
	mt.shape = 1
	mt.mode = 0
	ed._hover = Vector2i(2, 2)
	ed._begin_stroke()
	ed._hover = Vector2i(5, 4)
	ed._end_stroke()
	check("四角で守る", [ed.mask_count(), ed.is_masked(Vector2i(3, 3)), ed.is_masked(Vector2i(6, 3))], [12, true, false])
	check("守りは元に戻すの記録に入れない", ed.history.undo_count(), 0)
	check("状態の文字", mt.status_text(), "守っているマス 12")

	# ---- 守ると変わらない ----
	var hi := tool_index(ed, "高さ")
	ed._select_tool(hi)
	var ht = ed.tools[hi]
	ht.shape = 1
	ht.mode = 2
	ht._flat_h = 30
	ed._hover = Vector2i(0, 0)
	ed._begin_stroke()
	ed._hover = Vector2i(9, 9)
	ed._end_stroke()
	check("守った所の高さは変わらない", ed.map.h_at(Vector2i(3, 3)), 4)
	check("守っていない所は変わる", ed.map.h_at(Vector2i(7, 7)), 30)
	ed.set_cell(Vector2i(3, 3), "water", -1, 1)
	check("地形・岸の形も守る", [ed.map.terrain[ed.map.idx(Vector2i(3, 3))], ed.map.edge[ed.map.idx(Vector2i(3, 3))]], ["grass", 0])
	ed.mask_enabled = false
	ed.set_cell(Vector2i(3, 3), "", 12, -1)
	check("守りを効かせないと変わる", ed.map.h_at(Vector2i(3, 3)), 12)
	ed.set_cell(Vector2i(3, 3), "", 4, -1)
	ed.mask_enabled = true
	ed.undo()
	check("元に戻すは守りに関係なく戻る", ed.map.h_at(Vector2i(7, 7)), 4)

	# ---- 外す・条件 ----
	ed._select_tool(mi)
	mt.mode = 1
	mt.shape = 1
	ed._hover = Vector2i(2, 2)
	ed._begin_stroke()
	ed._hover = Vector2i(3, 4)
	ed._end_stroke()
	check("外す", ed.mask_count(), 6)
	mt.clear()
	check("全部外す", ed.mask_count(), 0)
	ed.mask_enabled = false
	ed.set_cell(Vector2i(10, 10), "", 40, -1)
	ed.set_cell(Vector2i(11, 10), "", 25, -1)
	ed.set_cell(Vector2i(0, 0), "water", -1, -1)
	ed.mask_enabled = true
	mt.protect_height(25, 255)
	check("高さ 25 以上を守る", [ed.mask_count(), ed.is_masked(Vector2i(10, 10)), ed.is_masked(Vector2i(11, 10))], [2, true, true])
	mt.clear()
	mt.protect_height(0, 4)
	check("高さ 4 以下を守る", ed.mask_count(), 20 * 16 - 2)
	mt.invert()
	check("反転", [ed.mask_count(), ed.is_masked(Vector2i(10, 10))], [2, true])
	mt.clear()
	mt.protect_terrain("water")
	check("地形で守る", [ed.mask_count(), ed.is_masked(Vector2i(0, 0))], [1, true])
	mt.pick(Vector2i(0, 0))
	check("右クリックで地形を選ぶ", mt.terrain_id, "water")

	# ---- 地図とのかかわり ----
	ed.reload_tileset()
	check("タイルを読み直しても守りは残る", ed.mask_count(), 1)
	check("地図には保存しない", ed.map.to_dict().has("mask"), false)
	ed.replace_map(ed.BattleMap.blank_dict(24, 18), false)
	check("別の地図にすると消える", [ed.mask.size(), ed.mask_count()], [24 * 18, 0])
	for k in 3:
		await process_frame
	check("画面を作っても落ちない", is_instance_valid(ed), true)
	print("守りの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
