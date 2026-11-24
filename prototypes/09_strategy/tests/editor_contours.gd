# 「等高線」（TASK-035）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_contours.gd
# 全部通れば最後に「等高線の試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

const Contours := preload("res://scripts/editor/contours.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func _initialize() -> void:
	check("選べる間隔", Contours.STEPS, [2, 4, 6, 10, 20])
	check("太い線は 5 本に 1 本", Contours.MAJOR_EVERY, 5)
	check("段の番号", [Contours.level_of(0, 6), Contours.level_of(5, 6), Contours.level_of(6, 6), Contours.level_of(13, 6)], [0, 0, 1, 2])
	check("間隔 0 以下は 1", Contours.level_of(7, 0), 7)

	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	ed.replace_map(ed.BattleMap.blank_dict(10, 6), false)
	var m = ed.map
	check("平らなら線なし", Contours.edges(m, Rect2i(0, 0, 10, 6), 6), [])
	# x = 5 から右を 10、x = 8 から右を 34 にする
	for y in 6:
		for x in range(5, 10):
			ed.set_cell(Vector2i(x, y), "", 10 if x < 8 else 34, -1)
	var es := Contours.edges(m, Rect2i(0, 0, 10, 6), 6)
	var at4 := es.filter(func(e): return e[0].x == 4 and e[1] == 0)
	var at7 := es.filter(func(e): return e[0].x == 7 and e[1] == 0)
	check("4 → 10 の境目に線（6 ごと）", at4.size(), 6)
	check("10 → 34 の境目に線", at7.size(), 6)
	check("30 をまたぐ所は太い線", [at4[0][2], at7[0][2]], [false, true])
	check("縦の境目には線なし（同じ高さ）", es.filter(func(e): return e[1] == 1).size(), 0)
	check("間隔 20：4 → 10 は同じ段", Contours.edges(m, Rect2i(0, 0, 10, 6), 20).filter(func(e): return e[0].x == 4).size(), 0)
	check("範囲の外は数えない", Contours.edges(m, Rect2i(0, 0, 3, 6), 6), [])

	# ---- 表示 ----
	var d = ed.display
	check("等高線の印", d.FLAG_CONTOUR, 16)
	check("間隔の初期値", d.contour_step, 6)
	var menu: MenuButton = d.menu()
	var popup := menu.get_popup()
	var titles: Array = []
	for i in popup.item_count:
		titles.append(popup.get_item_text(i))
	check("表示の項目に等高線", titles.has("等高線"), true)
	check("間隔の項目", titles.has("高さ 20 ごと"), true)
	menu.free()   # 木に入れていないメニュー（中のポップアップは窓なので画面の資源を持つ）を消す。消さないと終了時に解放漏れの ERROR が出る
	d.flags = d.FLAG_CONTOUR
	d._build(ed, Rect2i(0, 0, 10, 6))
	check("線を作る（細い線）", d.clines.size(), 6 * 2)
	check("線を作る（太い線）", d.cmajor.size(), 6 * 2)
	d.set_contour_step(10)
	check("間隔を変える", d.contour_step, 10)
	d._build(ed, Rect2i(0, 0, 10, 6))
	check("間隔 10：細い線は 1 行に 2 本（点は 4 つ）", [d.clines.size(), d.cmajor.size()], [24, 0])
	d.flags = 0
	d._build(ed, Rect2i(0, 0, 10, 6))
	check("等高線を消すと線なし", d.clines.size() + d.cmajor.size(), 0)
	d.flags = d.FLAG_CONTOUR
	for k in 3:
		await process_frame
	check("描いても落ちない", is_instance_valid(ed), true)
	print("等高線の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
