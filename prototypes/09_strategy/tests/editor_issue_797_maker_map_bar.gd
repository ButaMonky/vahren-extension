extends SceneTree

const Editor := preload("res://scenes/editor.tscn")
var _failures := 0
var _checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var editor = Editor.instantiate()
	var fixture := "user://maker-map-bar-%s" % Time.get_ticks_usec()
	editor.terrain_library_root = fixture
	editor.object_library_root = fixture
	root.add_child(editor)
	await _settle()
	editor.replace_map(editor.DataLoader.load_json("res://data/maps/valley.json"), false)
	if DisplayServer.get_name() == "headless":
		await _exercise(editor, false)
	else:
		for extent in [Vector2i(1366, 768), Vector2i(960, 600)]:
			root.size = extent
			await _exercise(editor, true)
	editor.queue_free()
	await process_frame
	print("maker map bar: %d/%d" % [_checks - _failures, _checks])
	quit(int(_failures > 0))

func _exercise(editor: Node, interactive: bool) -> void:
	var tabs: TabBar = editor._map_tabs
	editor.set_mode("assets")
	await _settle()
	var tab_before := Vector2i(tabs.get_tab_count(), tabs.current_tab)
	var attached_map = editor.map
	for mode in ["terrain_maker", "object_maker", "motion_maker", "terrain", "object", "assets"]:
		editor.set_mode(mode)
		await _settle()
		var is_maker: bool = editor.EditorModes.is_maker(mode)
		var bar: HBoxContainer = editor._top_bar
		var map_new := bar.get_child(0) as Button
		_check(not bar.is_visible_in_tree(), mode + " hides the generic strip")
		_check(not bar.get_node("TestBattle").is_visible_in_tree() and not editor._title.is_visible_in_tree(), mode + " hides generic battle/title")
		_check(editor._status.is_visible_in_tree() != is_maker, mode + " keeps separate status visibility")
		_check(tabs.is_visible_in_tree() == (mode != "motion_maker"), mode + " keeps existing tab visibility")
		_check(Vector2i(tabs.get_tab_count(), tabs.current_tab) == tab_before and editor.map == attached_map, mode + " keeps selected map")
		if interactive and is_maker:
			if map_new.is_visible_in_tree():
				await _click(map_new)
			var wrong_dialog := editor.find_child("NewMapDialog", true, false) as Window
			_check(wrong_dialog == null or not wrong_dialog.visible, mode + " does not open a new map dialog")
			if wrong_dialog != null:
				wrong_dialog.hide()
				wrong_dialog.queue_free()
		if interactive and mode in ["terrain_maker", "object_maker"]:
			var maker = editor.terrain_maker if mode == "terrain_maker" else editor.object_maker
			var prefix := "TerrainMaker" if mode == "terrain_maker" else "ObjectMaker"
			var maker_new := maker.find_child(prefix + "New", true, false) as Button
			var maker_save := maker.find_child(prefix + "Save", true, false) as Button
			_check(maker_new.is_visible_in_tree() and maker_save.is_visible_in_tree(), mode + " still shows its own actions")
			await _click(maker_new)
			_check(maker._new, mode + " still opens an asset draft")
			await _click(maker_save)
			_check(not maker._new and maker._original == maker.draft, mode + " still saves the asset in the isolated world")
		if mode == "terrain":
			_check(editor._height_ui.menu_bar.is_visible_in_tree(), "normal terrain retains document menu")
			if interactive:
				var file := editor._height_ui.menu_bar.get_child(0) as MenuButton
				await _click(file)
				_check(file.get_popup().visible, "normal terrain file menu opens")
				file.get_popup().hide()

func _click(button: BaseButton) -> void:
	var point := button.get_global_transform_with_canvas() * (button.size / 2.0)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
	await _settle()

func _settle() -> void:
	for i in 4:
		await process_frame

func _check(good: bool, label: String) -> void:
	_checks += 1
	if not good:
		_failures += 1
		print("FAIL ", root.size, " ", label)
