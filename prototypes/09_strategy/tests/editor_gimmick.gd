# 確認用：エディターのマップギミックの画面（タイムライン・再生・地形の変化の記録）を自動で操作する（xvfb-run で使う）
extends SceneTree

func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	var orig: PackedInt32Array = ed.map.heights.duplicate()
	var gi: int = ed.TOOLS.size() - 2
	ed._select_tool(gi)
	var tool = ed.tools[gi]
	print("台本 ", ed.gimmick_docs.size(), " 本　トラック ", tool.tracks().size(), " 本")
	tool.select(9)   # 地形の変化（土砂崩れ）
	# 28 秒へ飛ぶ（土砂崩れの途中）
	tool.seek(28.5)
	for k in 30:
		await process_frame
	var diff := 0
	for i in orig.size():
		if ed.map.heights[i] != orig[i]:
			diff += 1
	print("28.5 秒で高さが変わったマス ", diff)
	var c: Vector2 = ed.view.world(36.0, 32.0, ed.view.renderer.ground_at(36.0, 32.0))
	ed.camera.position = c
	ed.zoom_i = 1
	ed._apply_zoom()
	for k in 20:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/gimmick_editor.png")
	# 止めると地図が戻るか
	tool.stop()
	await process_frame
	var back := 0
	for i in orig.size():
		if ed.map.heights[i] != orig[i]:
			back += 1
	print("止めた後に違うマス ", back)
	# 新しいトラック（地形の変化）を足して、変化後の形を描いて記録する
	ed.begin_meta_edit()
	tool.tracks().append(tool.Schema.make("terrain", 5.0, ed.map))
	ed.end_meta_edit()
	var ti: int = tool.tracks().size() - 1
	tool.start_record(ti)
	ed._set_brush(2)
	ed._hover = Vector2i(70, 20)
	ed._begin_stroke()
	for k in 3:
		ed._apply_tool()
	ed._end_stroke()
	tool.finish_record(true)
	print("記録した変わるマス ", tool.tracks()[ti]["cells"].size(), "　地図は戻った：", "はい" if ed.map.heights == orig else "いいえ")
	# 元に戻す
	var n_before: int = tool.tracks().size()
	ed._undo_redo(ed._undo, ed._redo, true)
	print("元に戻す：変わるマス ", ed.gimmick_docs[0]["data"]["tracks"][ti]["cells"].size())
	ed._undo_redo(ed._undo, ed._redo, true)
	print("もう1回：トラック ", ed.gimmick_docs[0]["data"]["tracks"].size(), "（前は ", n_before, "）")
	# 台本の文字の形にしても同じ中身か
	var txt: String = ed.gimmick_to_text(ed.gimmick_docs[0]["data"])
	var back_d = JSON.parse_string(txt)
	print("台本の書き出しと読み直しが同じ：", "はい" if JSON.stringify(back_d) == JSON.stringify(ed.gimmick_docs[0]["data"]) else "いいえ")
	quit()
