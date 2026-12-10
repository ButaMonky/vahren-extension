# エディターの「元に戻す・やり直し」が history.gd を通って動くかの合格の試験（TASK-007）。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_history.gd
# 全部通れば最後に「履歴（エディター）の試験：成功 N、失敗 0」と出て、終了コード 0。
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


func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame

	# 開いた直後は記録が空で、ボタンは押せない
	check("開いた直後の記録", [ed.history.undo_count(), ed.history.redo_count()], [0, 0])
	check("開いた直後のボタン", [ed.undo_button.disabled, ed.redo_button.disabled], [true, true])

	# 1) 高さを塗る → 記録の名前は道具の名前
	var c := Vector2i(40, 20)
	var i: int = c.y * ed.map.width + c.x
	var h0: int = ed.map.heights[i]
	ed._select_tool(1)
	ed._set_brush(1)
	ed._hover = c
	ed._begin_stroke()
	for k in 3:
		ed._apply_tool()
	ed._end_stroke()
	var h1: int = ed.map.heights[i]
	check("高さが変わった", h1 != h0, true)
	check("記録が1件", ed.history.undo_count(), 1)
	check("記録の名前は道具の名前", ed.history.undo_label(), ed.tools[1].title)
	check("元に戻すボタンが押せる", ed.undo_button.disabled, false)
	check("元に戻すボタンの説明", ed.undo_button.tooltip_text, "元に戻す：" + ed.tools[1].title + "（Ctrl+Z）")
	check("保存していない印", ed.dirty, true)

	# 元に戻す・やり直し（ed.undo() / ed.redo()）
	ed.undo()
	check("元に戻すと高さが戻る", ed.map.heights[i], h0)
	check("やり直しボタンの説明", ed.redo_button.tooltip_text, "やり直し：" + ed.tools[1].title + "（Ctrl+Y）")
	ed.redo()
	check("やり直すと高さが戻る", ed.map.heights[i], h1)

	# 塗っている途中は元に戻さない
	ed._painting = true
	ed.undo()
	check("塗っている途中の元に戻すは無視", ed.map.heights[i], h1)
	ed._painting = false

	# 2) 地点などの変更（begin_meta_edit / end_meta_edit）
	ed.begin_meta_edit()
	ed.map.points["履歴の試験"] = Vector2(3.5, 3.5)
	ed.end_meta_edit()
	check("地点の記録の名前", ed.history.undo_label(), "地点などの変更")
	ed.undo()
	check("元に戻すと地点が消える", ed.map.points.has("履歴の試験"), false)
	ed.redo()
	check("やり直すと地点が戻る", ed.map.points.has("履歴の試験"), true)

	# 3) 地図の入れ替え（replace_map）
	var before_size := Vector2i(ed.map.width, ed.map.height)
	var d: Dictionary = ed.map.to_dict()
	d["name"] = "入れ替えの試験"
	ed.replace_map(d)
	check("入れ替えの記録の名前", ed.history.undo_label(), "地図の入れ替え")
	check("入れ替わった", ed.map.name, "入れ替えの試験")
	ed.undo()
	check("元に戻すと名前が戻る", ed.map.name != "入れ替えの試験", true)
	check("大きさは同じ", Vector2i(ed.map.width, ed.map.height), before_size)
	ed.redo()
	check("やり直すと入れ替わる", ed.map.name, "入れ替えの試験")

	# 4) 上限は UNDO_MAX
	check("上限", ed.history.max_steps, ed.UNDO_MAX)

	# 5) 開いている同じパスを選ぶと、現在のタブの履歴と未保存の印を保つ
	ed._open_path("res://data/maps/valley.json")
	check("同じ地図を開くと履歴を保つ", [ed.history.undo_count(), ed.history.redo_count()], [3, 0])
	check("同じタブの元に戻すボタンは有効", [ed.undo_button.disabled, ed.redo_button.disabled], [false, true])
	check("同じタブの未保存の印を保つ", ed.dirty, true)

	# 6) パネルの記録（push_custom）：パネルが自分で変えた値を元に戻せる
	var box := {"v": 1}
	box["v"] = 2
	ed.push_custom("パネルの試験", func() -> void: box["v"] = 1, func() -> void: box["v"] = 2)
	check("パネルの記録の名前", ed.history.undo_label(), "パネルの試験")
	ed.undo()
	check("パネルの記録を元に戻す", box["v"], 1)
	ed.redo()
	check("パネルの記録をやり直す", box["v"], 2)

	# 7) データの窓（パネルの入れ物）
	ed.open_data_window()
	await process_frame
	check("データの窓がある", ed.data_window != null, true)
	var tabs: TabContainer = ed.data_window.find_child("Tabs", true, false)
	check("タブの入れ物", tabs != null, true)
	if tabs != null:
		var names: Array[String] = []
		for k in tabs.get_tab_count():
			names.append(tabs.get_tab_title(k))
		check("地形の種類のパネル", names.has("地形の種類"), true)
	ed.open_data_window()
	await process_frame
	var count := 0
	for ch in ed._ui.get_children():
		if ch is AcceptDialog and ch.title == "データ":
			count += 1
	check("2回開いても窓は1つ", count, 1)

	# 8) 古い呼び方は無くなっている
	check("_undo の配列は無い", "_undo" in ed, false)
	check("_redo の配列は無い", "_redo" in ed, false)
	check("_undo_redo は無い", ed.has_method("_undo_redo"), false)

	print("履歴（エディター）の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
