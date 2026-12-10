# 確認用：物の道具（高さ・階段を引く・積み重ね）と素材の取り込みを自動で操作する（xvfb-run で使う）
extends SceneTree

func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	ed._open_path("res://data/maps/castle.json")
	await process_frame
	var oi: int = 3
	ed._select_tool(oi)
	var t = ed.tools[oi]
	# 城壁（高さ 24）を5マス
	t.current = "wall_stone"
	t.height = 24
	t.mode = 0
	ed._hover = Vector2i(20, 10)
	ed._begin_stroke()
	for x in range(21, 25):
		ed._hover = Vector2i(x, 10)
		ed._apply_tool()
	ed._end_stroke()
	# 階段を引く（南から北へ上る、上の端 24）
	t.mode = 2
	t.height = 24
	ed._hover = Vector2i(22, 14)
	ed._begin_stroke()
	ed._hover = Vector2i(22, 11)
	ed._apply_tool()
	ed._end_stroke()
	# 城壁の上に旗を積む
	t.mode = 0
	t.current = "flag_blue"
	ed._hover = Vector2i(24, 10)
	ed._begin_stroke()
	ed._end_stroke()
	await process_frame
	var i: int = ed.map.idx(Vector2i(22, 10))
	print("城壁の上の歩ける面 ", ed.map.surface_at(i), "（地面 ", ed.map.heights[i], "）")
	var hs: Array = []
	for y in range(11, 15):
		hs.append(ed.map.surface_at(ed.map.idx(Vector2i(22, y))))
	print("階段の歩ける面（北→南） ", hs)
	var top: int = ed._object_at(Vector2i(24, 10))
	print("いちばん上の物 ", ed.map.objects[top]["id"], "　土台の上乗せ ", ed.map.objects[top]["base"])
	# 元に戻す
	var n: int = ed.map.objects.size()
	ed.undo()
	print("元に戻すで物 ", n, " → ", ed.map.objects.size())
	ed.redo()
	# 素材の取り込み（テスト用の世界に）
	var ai: int = ed._tool_numbers.tool_assets
	ed._select_tool(ai)
	var at = ed.tools[ai]
	var test_world := "__objects_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	at.world = test_world
	at._import_objects(PackedStringArray([ProjectSettings.globalize_path("res://assets/deco/rock.png")]))
	print("取り込んだ物が使える：", "はい" if ed.map.object_defs.has("rock") else "いいえ")
	# 画面
	ed._select_tool(oi)
	t.current = "tower_dummy" if false else "wall_tower"
	t.height = 10
	ed._hover = Vector2i(22, 10)
	ed.camera.position = ed.view.world(22.0, 11.0, 4.0)
	ed.zoom_i = 2
	ed._apply_zoom()
	for k in 15:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("user://editor_objects.png")
	# テスト用の世界を片付ける
	var d := ProjectSettings.globalize_path("res://library".path_join(test_world))
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)
	quit()
