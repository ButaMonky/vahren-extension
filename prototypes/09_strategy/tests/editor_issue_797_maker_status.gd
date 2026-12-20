# #797: 作る専用の画面から地図専用の状態帯を除く。操作の入口は通常のモードタブ。
extends "res://tests/editor_menu_merge.gd"

const Modes := preload("res://scripts/editor/editor_modes.gd")

func _initialize() -> void:
	_run_maker_status.call_deferred()

func _click_tab(id: String) -> void:
	var bar: TabBar = ed._mode_tabs
	var point := bar.get_global_transform_with_canvas() * bar.get_tab_rect(Modes.index_of(id)).get_center()
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		e.position = point
		e.global_position = point
		e.pressed = pressed
		root.push_input(e, true)
	await settle()

func _run_maker_status() -> void:
	root.mode = Window.MODE_WINDOWED
	temp_dir = OS.get_temp_dir().path_join("maker-status-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed._open_path("res://data/maps/valley.json")
	await settle()
	var stable_map := ed.map_for_save()
	for extent: Vector2i in [Vector2i(1366, 768), Vector2i(1152, 648)]:
		if DisplayServer.get_name() != "headless":
			root.size = extent
			await settle()
		for id: String in ["height", "object_maker", "terrain", "terrain_maker", "region", "motion_maker", "height"]:
			await _click_tab(id)
			ed._update_status()
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
			var tag := "%s %s" % [extent, id]
			check(tag + " reaches correct mode", ed.mode == id)
			var maker := Modes.is_maker(id)
			check(tag + " map pane visibility", ed._map_space.get_parent().is_visible_in_tree() == not maker)
			check(tag + " only map modes have map status", ed._status.is_visible_in_tree() == not maker)
			if id in ["object_maker", "terrain_maker"]:
				var message: Node = ed.find_child("ObjectMakerMessage" if id == "object_maker" else "TerrainMakerMessage", true, false)
				check(tag + " retains maker messages", message is Label and message.is_visible_in_tree())
			elif not maker:
				check(tag + " map size text returns", ed._status.text.contains("96") and ed._status.text.contains("64"))
	check("no document edit", ed.map_for_save() == stable_map)
	ed.queue_free()
	await settle()
	print("#797 maker-status: ", ok, "/", ok + ng)
	quit(int(ng > 0))
