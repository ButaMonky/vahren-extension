extends "res://tests/editor_gimp_keys.gd"

const REQUIRED := ["rect","ellipse","free","scissors","fuzzy","by_color","brush","pencil","airbrush","eraser","fill","gradient","stamp","move","crop","unified","rotate","scale","shear","flip","perspective","transform3d","handles","path","pick","ruler","zoom","footprint"]
const EXCLUDED := ["ink","heal","smudge","blur","dodge","ramp","terrace","fix","shape","edge","path_height"]
const Top := preload("res://scripts/editor/top_view.gd")

func menu_names(bar: Control) -> Array:
	var names := []
	for node in bar.get_children():
		if node is MenuButton and node.visible: names.append(node.text)
	return names

func _initialize() -> void:
	temp_dir = OS.get_temp_dir().path_join("vahren-terrain-layout-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	await start_editor()
	await fresh_map()
	var wb = ed._height_ui
	var height_menus := menu_names(wb.menu_bar)
	height_menus.erase("色")
	var tabs = wb.dock_tabs
	var panels := []
	for i in tabs.get_tab_count(): panels.append(tabs.get_tab_title(i))
	check("高さモードの右パネル4枚",panels==["レイヤー","チャンネル","パス","履歴"])
	ed.set_mode("terrain")
	await settle()
	check("共通の上メニューから地形で使う10項目を表示", menu_names(wb.menu_bar)==height_menus and height_menus.size()==10)
	check("左の道具箱・道具設定、中央の地図、右の4枚のパネル",wb.grid.is_visible_in_tree() and wb.options.is_visible_in_tree() and wb.resources.is_visible_in_tree() and wb.grid.global_position.x < ed._map_space.get_global_rect().get_center().x and ed._map_space.get_global_rect().get_center().x < wb.resources.global_position.x and wb.dock_tabs==tabs)
	wb.select_tool("brush")
	await settle()
	var quick := wb.options.find_child("TerrainQuickSettings",true,false) as Control
	check("地形の上段に旧操作帯を残さず、左に筆径・消しゴム・対称を置く",not ed._quick_bar.get_parent().is_visible_in_tree() and quick.is_visible_in_tree() and quick.find_child("BrushDiameter",true,false).is_visible_in_tree() and quick.find_child("TerrainEraser",true,false).is_visible_in_tree() and quick.find_child("SymmetryMode",true,false).is_visible_in_tree())
	var visible_ids := []
	for group in wb._groups: visible_ids.append_array(group)
	for id in REQUIRED: check("地形にある道具 "+id,id in visible_ids)
	for id in EXCLUDED: check("高さ専用道具を除く "+id,id not in visible_ids)
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	var h: PackedInt32Array = ed.map.heights.duplicate()
	for pair in [[KEY_N,"pencil"],[KEY_G,"gradient"],[KEY_P,"brush"],[KEY_U,"fuzzy"],[KEY_B,"path"],[KEY_O,"pick"]]:
		await key(pair[0])
		check("共通キーで"+pair[1],wb.selected_id==pair[1] and ed.mode=="terrain")
	var ui = wb.menu_bar
	var display_menu: PopupMenu
	var tools_menu: PopupMenu
	for button in ui.get_children():
		if button is MenuButton and button.text=="表示": display_menu=button.get_popup()
		if button is MenuButton and button.text=="ツール": tools_menu=button.get_popup()
	var shade := -1
	if display_menu:
		for i in display_menu.item_count:
			if display_menu.get_item_text(i).contains("陰影"): shade=i
	check("地形の真上は初期にタイルの色",not wb.settings.terrain_height_shading and Top.display_for(ed,true)=="terrain_flat")
	if shade>=0:
		display_menu.id_pressed.emit(display_menu.get_item_id(shade))
	check("表示メニューで高さの陰影を重ねる",shade>=0 and wb.settings.terrain_height_shading and Top.display_for(ed,true)=="terrain")
	if shade>=0: display_menu.id_pressed.emit(display_menu.get_item_id(shade))
	var legacy := []
	if tools_menu:
		for i in tools_menu.item_count: legacy.append(tools_menu.get_item_text(i))
	check("岸の形と守りを引き続き呼べる","岸の形" in legacy and "守り" in legacy)
	await key(KEY_P)
	tool.select_terrain("rock")
	ed.set_brush_diameter(1)
	var cell := Vector2i(16,12)
	ed.split_view.set_enabled(true)
	for kind in ["top","iso"]:
		ed.split_view.activate_kind(kind)
		ed.look_at_cell(Vector2(cell)+Vector2.ONE*.5)
		await settle()
		var pane = ed.split_view.pane(kind)
		var pos: Vector2 = pane.global_position+pane.project(Vector2(cell)+Vector2.ONE*.5,ed.map.h_at(cell))
		await tap(pos)
		check("2画面の"+kind+"で地形だけを塗る",ed.map.terrain[ed.map.idx(cell)]=="rock" and ed.map.heights==h)
		ed.undo()
	# 報告用の画面は、地形の塗り分けと高低差がある同梱の谷を両側に表示する。
	ed.replace_map(ed.DataLoader.load_json("res://data/maps/valley.json"),false)
	wb.select_tool("brush")
	ed.split_view.set_enabled(true)
	for kind: String in ["top","iso"]:
		ed.split_view.activate_kind(kind)
		ed.set_zoom_scale(0.65)
		await settle()
		ed.look_at_cell(Vector2(ed.map.width,ed.map.height)*0.5)
		await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://task-103.png")
	ed.split_view.set_enabled(false)
	preload("terrain_transform_cases.gd").run(ed,check)
	await preload("selection_outside_checks.gd").run(ed,check,"terrain")
	ed.queue_free()
	await settle()
	print("地形モードの配置：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))
