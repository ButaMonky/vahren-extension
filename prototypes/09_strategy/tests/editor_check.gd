# 確認用：エディターで塗る・元に戻す・保存して読み直す を自動で行い、画面を画像に書き出す（xvfb-run で使う）
extends SceneTree

func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	# 1) 高さを上げる（ブラシ半径3で8回）
	ed._select_tool(1)
	ed._set_brush(3)
	ed._hover = Vector2i(70, 20)
	ed._begin_stroke()
	for k in 7:
		ed._apply_tool()
	ed._end_stroke()
	# 2) 砂浜を塗る
	ed._select_tool(0)
	ed.tools[0].current = "sand"
	ed._set_brush(2)
	for x in range(60, 80, 2):
		ed._hover = Vector2i(x, 28)
		if x == 60:
			ed._begin_stroke()
		else:
			ed._apply_tool()
	ed._end_stroke()
	# 3) 家を置く → 元に戻す → やり直し
	ed._select_tool(3)
	ed.tools[3].current = "house"
	ed._hover = Vector2i(66, 24)
	ed._begin_stroke()
	ed._end_stroke()
	ed._undo_redo(ed._undo, ed._redo, true)
	ed._undo_redo(ed._redo, ed._undo, false)
	for k in 6:
		await process_frame
	print("高さブラシの描き直し %.1f ms" % ed.view.patch_ms)
	print("物の数 ", ed.map.objects.size(), "　元に戻すの記録 ", ed._undo.size())
	# 4) 保存して読み直し、同じか
	ed._save("/tmp/editor_test.json")
	var before: String = ed.BattleMap.dict_to_text(ed.map.to_dict())
	ed._open_path("/tmp/editor_test.json")
	var after: String = ed.BattleMap.dict_to_text(ed.map.to_dict())
	print("保存して読み直しても同じ：", "はい" if before == after else "いいえ")
	ed._hover = Vector2i(68, 24)
	var c: Vector2 = ed.view.world(68.0, 24.0, ed.view.renderer.ground_at(68.0, 24.0))
	ed.camera.position = c
	ed.zoom_i = 1
	ed._apply_zoom()
	for k in 30:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/editor.png")
	quit()
