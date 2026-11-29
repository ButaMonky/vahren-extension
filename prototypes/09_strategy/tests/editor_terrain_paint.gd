extends "res://tests/editor_gimp_keys.gd"

const Cases := preload("res://tests/terrain_paint_cases.gd")
const CENTER := Vector2i(16,12)

func _initialize() -> void:
	temp_dir = OS.get_temp_dir().path_join("vahren-terrain-paint-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	await start_editor()
	await fresh_map()
	ed.set_mode("terrain")
	ed._select_tool(ed._tool_numbers.tool_terrain)
	Cases.new().run(ed,check)
	await fresh_map()
	ed.set_mode("terrain")
	ed._select_tool(ed._tool_numbers.tool_terrain)
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	var heights: PackedInt32Array = ed.map.heights.duplicate()
	await key(KEY_D)
	await key(KEY_X)
	check("Xで描画と背景を交換", tool.current == "unset" and ed._height_ui.background_terrain == "grass")
	await key(KEY_D)
	check("Dで初期地形に戻る", tool.current == "grass" and ed._height_ui.background_terrain == "unset")
	var swatch = ed.find_child("ForegroundHeight",true,false)
	await tap(swatch.get_global_rect().get_center())
	var win = dialog("描画の地形")
	check("地形一覧が開く", win != null)
	if win != null:
		var choice = win.find_child("TerrainChoice",true,false)
		var search = win.find_child("TerrainChoiceSearch",true,false)
		search.text = "rock"
		search.text_changed.emit(search.text)
		check("名前・ID検索とタイル見本と分類",choice.item_count == 1 and choice.get_item_metadata(0) == "rock" and choice.get_item_icon(0) != null and win.find_child("TerrainChoiceCategory",true,false).item_count > 1)
		win.confirmed.emit()
		await settle()
		check("四角で選んだ岩が描画地形", tool.current == "rock")
	tool.select_kind("brush")
	tool.select_terrain("rock")
	ed.set_brush_diameter(3)
	var path = ed.path_tool
	path.paths().append({"name":"道筋","visible":true,"lines":[{"nodes":[path.Model.node(Vector2(11.5,10.5)),path.Model.node(Vector2(20.5,10.5))],"closed":false}]})
	path.selected = path.paths().size()-1
	var start := Time.get_ticks_usec()
	path.stroke_path()
	print("地形のパス描画（10マス・幅3） %.3f ms" % ((Time.get_ticks_usec()-start)/1000.0))
	check("パスの中心・幅内が塗られ幅外は残る", ed.map.terrain[ed.map.idx(Vector2i(16,10))] == "rock" and ed.map.terrain[ed.map.idx(Vector2i(16,11))] == "rock" and ed.map.terrain[ed.map.idx(Vector2i(16,12))] == "grass")
	ed.undo()
	check("パス一筆を一度で戻す",ed.map.terrain.count("rock")==0)
	ed.set_brush_diameter(1)
	for layout in ["top","iso","split_top","split_iso"]:
		if layout.begins_with("split"):
			ed.split_view.set_enabled(true)
			ed.split_view.activate_kind(layout.trim_prefix("split_"))
		else:
			ed.set_view_mode(layout)
		ed.look_at_cell(Vector2(CENTER)+Vector2.ONE*.5)
		await settle()
		var pos := pos_at(CENTER)
		if layout.begins_with("split"):
			var pane=ed.split_view.pane(layout.trim_prefix("split_"))
			pos=pane.global_position+pane.project(Vector2(CENTER)+Vector2.ONE*.5,ed.map.h_at(CENTER))
		await tap(pos)
		check(layout+"で筆が一マス塗る",ed.map.terrain.count("rock")==1)
		tool.select_terrain("grass")
		await tap(pos,true)
		check(layout+"でCtrl＋クリックが岩を拾う",tool.current=="rock")
		ed.undo()
	check("地形操作で全マスの高さを保持",ed.map.heights==heights)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://task-102.png")
	ed.queue_free()
	await settle()
	print("地形の塗り方：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))
