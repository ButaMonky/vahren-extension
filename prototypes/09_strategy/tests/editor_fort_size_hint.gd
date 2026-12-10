extends "res://tests/editor_split_overlays.gd"
# #822：砦の道具。ドラッグ中に敷地の大きさと足りない向きを、ドラッグしている所に出す。

func _initialize() -> void:
	await launch()
	ed.set_mode("object")
	await settle()
	ed._select_tool(ed._tool_numbers.tool_fort)
	await settle()
	var tool = ed.tools[ed.tool_i]
	check("砦の道具を選べる", tool.get_script().resource_path.ends_with("tool_fort.gd"))
	check("道具の説明に、敷地がマスの向きに沿うことと引き方が書いてある", tool.hint.contains("マスの向き") and tool.hint.contains("左右にドラッグ"))
	tool.side = 0
	tool.gate_width = 2
	# 細長い敷地（10×2）：奥行きが足りない。
	var thin := Rect2i(4, 4, 10, 2)
	var need_depth: int = maxi(5, tool._steps() + 4)
	check("細長い敷地は大きさと「奥行きあと◯マス」を出す", tool.size_hint(thin) == "10×2マス　足りません：奥行きあと%dマス" % (need_depth - 2))
	var narrow := Rect2i(4, 4, 3, 12)
	check("狭い敷地は「門に沿ってあと◯マス」を出す", tool.size_hint(narrow).contains("門に沿ってあと3マス"))
	var both := Rect2i(4, 4, 2, 2)
	check("両方足りなければ両方出す", tool.size_hint(both).contains("門に沿って") and tool.size_hint(both).contains("奥行き"))
	var enough := Rect2i(4, 4, 10, 10)
	check("足りていれば大きさだけ", tool.size_hint(enough) == "10×10マス")
	tool.side = 1
	check("門の向きを横にすると、縦長の敷地で奥行きが足りないと出る", tool.size_hint(Rect2i(4, 4, 2, 10)).contains("奥行きあと") and not tool.size_hint(Rect2i(4, 4, 2, 10)).contains("門に沿って"))
	# 実際にドラッグ中の画面に、知らせが描かれる（落ちずに描ける）。
	tool.side = 0
	var a := pos_at(Vector2i(6, 6))
	var b := pos_at(Vector2i(15, 7))
	await motion(a, root.get_mouse_position())
	mouse(a, true)
	await motion(b, a)
	await settle()
	check("ドラッグ中に下書きがある", tool.start.x >= 0)
	check("下の帯にも大きさが出る", tool.status_text().begins_with("10×2マス"))
	var shot := OS.get_environment("SHOT_PATH")
	if not shot.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().get_region(Rect2i(Vector2i(a) - Vector2i(120, 140), Vector2i(560, 320))).save_png(shot)
	mouse(b, false)
	await settle()
	await finish("砦の敷地の知らせ")
