# #493：物の道具で、置く・消す型は十字、動かす型は移動の矢印。地図の外や欄の上はふつうの矢印。
extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("object-cursor-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	ed.replace_map(ed.BattleMap.blank_dict(32, 24), false)
	ed.set_mode("object")
	await settle()
	var tool = ed.tools[ed.tool_i]
	check("物の道具を選んでいる", ed.tool_i == ed._tool_numbers.get("tool_object", -1))
	ed.look_at_cell(Vector2(16, 12))
	await settle()
	var on_map: Vector2 = pos_at(Vector2i(16, 12))
	var off_map: Vector2 = ed._map_space.get_global_rect().position - Vector2(10, 10)
	for pair in [[tool.Mode.PLACE, "cross", "置く"], [tool.Mode.REMOVE, "cross", "消す"],
			[tool.Mode.SCATTER, "cross", "散らす"], [tool.Mode.MOVE, "move", "動かす"]]:
		tool._choose_mode(pair[0])
		await motion(on_map, root.get_mouse_position())
		check(pair[2] + "：地図の上は " + pair[1], ed.tool_cursor.current == pair[1])
	await motion(off_map, root.get_mouse_position())
	check("地図の外はふつうの矢印", ed.tool_cursor.current == "arrow")
	tool._choose_mode(tool.Mode.PLACE)
	await motion(on_map, root.get_mouse_position())
	check("置く型に戻すと十字", ed.tool_cursor.current == "cross")
	check("十字は Godot の標準の形（絵を読まない）", not ed.tool_cursor.textures.has("cross") and ed.tool_cursor.SYSTEM_SHAPES["cross"] == Input.CURSOR_CROSS)
	ed._height_ui.settings.tool_cursors = false
	await motion(on_map + Vector2(4, 0), root.get_mouse_position())
	check("道具のカーソルを切ったら矢印", ed.tool_cursor.current == "arrow")
	ed._height_ui.settings.tool_cursors = true
	ed.set_mode("height")
	await settle()
	await motion(off_map, root.get_mouse_position())
	check("高さのモードへ移ったら物の十字は残らない", ed.tool_cursor.current != "cross")
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("物の道具のカーソル：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
