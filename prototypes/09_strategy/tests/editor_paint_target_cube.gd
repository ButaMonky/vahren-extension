# 坂と崖の並ぶ地図で、立方体と地図を実際に押す。
# 通常表示と分割表示で、選んだ面だけに絵が付き、履歴・消しゴム・スポイトが同じ面に働くことを確かめる。
extends "res://tests/editor_terrain_palette.gd"

const CLIFF := Vector2i(16, 12)
const RAMP := Vector2i(12, 12)


# ほかの段差の影響を受けない平らな高台と、1段ずつの坂を用意する。
func setup_land() -> void:
	var raw := ed.BattleMap.blank_dict(32, 24)
	raw.version = 2
	for y in 24:
		var row := ""
		for x in 32:
			var h := 16 if x >= 16 else 4 + clampi(x - 10, 0, 4)
			row += "%02x" % h
		raw.height[y] = row
	ed.replace_map(raw, false)
	ed.set_mode("terrain")
	ed.set_view_mode("top")
	ed.look_at_cell(Vector2(CLIFF))
	ed._height_ui.select_tool("pencil")
	ed._set_brush(0)
	await settle()


# 押す位置は上下のひし形・側面の多角形の内側。
func face(top_face: bool, together := false) -> void:
	var cube: Control = ed._height_ui._target_row.find_child("PaintTargetCube", true, false)
	if not cube or not cube.is_visible_in_tree():
		check("操作できる立方体", false)
		return
	var local := Vector2(32,12) if top_face else Vector2(17,37)
	await tap(cube.get_global_transform_with_canvas() * local, false, together)


func cell_pos(c: Vector2i, kind: String) -> Vector2:
	if not ed.split_view.enabled: return pos_at(c)
	var pane = ed.split_view.pane(kind)
	return pane.get_global_transform_with_canvas() * pane.project(Vector2(c) + Vector2.ONE * 0.5, ed.map.h_at(c))


func test_paint(split: bool) -> void:
	ed.split_view.set_enabled(false)
	await setup_land()
	ed.split_view.set_enabled(split)
	ed.look_at_cell(Vector2(CLIFF))
	await settle()
	var ui = ed._height_ui
	var state = ui.terrain_target
	var ground_i: int = ed.map.idx(CLIFF)
	var slope_i: int = ed.map.idx(RAMP)
	var heights: PackedInt32Array = ed.map.heights.duplicate()
	await face(true)
	await click_button(ui.palette_view, "PaletteTile_rock")
	await tap(cell_pos(CLIFF, "top"))
	check("天井の地面だけに岩を塗る %s" % split, ed.map.terrain[ground_i] == "rock" and ed.map.side.is_empty() and ed.map.cover.is_empty())
	await face(false)
	await click_button(ui.palette_view, "PaletteTile_sand")
	await motion(cell_pos(RAMP, "iso"), root.get_mouse_position())
	check("坂には側面の下見が出ない %s" % split, ui.surface_preview.count == 0)
	await tap(cell_pos(RAMP, "iso"))
	check("坂を押しても側面は変わらない %s" % split, not ed.map.side.has(slope_i))
	await motion(cell_pos(CLIFF, "top"), root.get_mouse_position())
	check("崖の側面が下見に入る %s" % split, ui.surface_preview.count > 0)
	await tap(cell_pos(CLIFF, "top"))
	check("側面だけ砂になる %s" % split, ed.map.side.get(ground_i) == "sand" and ed.map.terrain[ground_i] == "rock" and ed.map.cover.is_empty())
	await click_button(ui.palette_view, "PaletteTile_dirt")
	await tap(cell_pos(CLIFF, "top"), true)
	check("側面のスポイトは砂 %s" % split, ed.tools[ed._tool_numbers.tool_terrain].current == "sand")
	await click_button(ui.palette_view, "PaletteTile_snow")
	await face(true)
	var surface: OptionButton = ui._target_row.find_child("PaintTargetSurface", true, false)
	if not surface:
		check("地面と覆いの切り替えがある", false)
		return
	surface.show_popup()
	await press_item(surface.get_popup(), 1)
	await face(false, true)
	await tap(cell_pos(CLIFF, "iso"))
	check("Shiftで覆いと崖の面の両方に雪 %s" % split, state.top and state.side and ed.map.cover.get(ground_i) == "snow" and ed.map.side.get(ground_i) == "snow" and ed.map.terrain[ground_i] == "rock")
	ed.undo()
	check("一筆の取り消しで両方戻る %s" % split, ed.map.cover.is_empty() and ed.map.side.get(ground_i) == "sand")
	ed.redo()
	ui.select_tool("eraser")
	await face(false)
	await tap(cell_pos(CLIFF, "top"))
	check("消しゴムは指定した崖の面だけ外す %s" % split, not ed.map.side.has(ground_i) and ed.map.cover.get(ground_i) == "snow" and ed.map.terrain[ground_i] == "rock")
	await face(true)
	await tap(cell_pos(CLIFF, "top"))
	check("天井の覆いだけを消す %s" % split, ed.map.cover.is_empty() and ed.map.terrain[ground_i] == "rock")
	surface = ui._target_row.find_child("PaintTargetSurface",true,false)
	surface.show_popup()
	await press_item(surface.get_popup(),0)
	await tap(cell_pos(CLIFF, "top"))
	check("背景の地面の消しゴムは未設定 %s" % split, ed.map.terrain[ground_i] == "unset")
	ed.undo()
	ed.layer_stack.add(ed)
	ui.select_tool("pencil")
	await click_button(ui.palette_view, "PaletteTile_dirt")
	await tap(cell_pos(CLIFF, "top"))
	ui.select_tool("eraser")
	await tap(cell_pos(CLIFF, "top"))
	check("上の地面を消すと下の岩が見える %s" % split, ed.map.terrain[ground_i] == "rock" and ed.layer_stack.layers[1].terrain[ground_i] == "")
	check("高さは全マス同じ %s" % split, ed.map.heights == heights)
	if split:
		await face(false)
		await motion(cell_pos(CLIFF, "top"), root.get_mouse_position())
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://task-108-cube.png")


# 同じ側面への書き込みを、道幅の下見とノイズの下見からも試す。
func test_dialogs() -> void:
	var ui = ed._height_ui
	ui.select_tool("brush")
	await face(false)
	await click_button(ui.palette_view, "PaletteTile_sand")
	var before: Dictionary = ed.map.side.duplicate()
	var ids: Array = ed.map.terrain.duplicate()
	var cover: Dictionary = ed.map.cover.duplicate()
	var tool = ed.path_tool
	tool.command("新規")
	var model = tool.Model
	tool.active().lines = [{"closed":false,"nodes":[model.node(Vector2(16.5,6.5)),model.node(Vector2(16.5,18.5))]}]
	tool.line_index = 0
	ui.select_tool("path_terrain")
	await settle()
	var form = tool.profile_window
	if is_instance_valid(form):
		check("道幅の窓にも立方体", form.find_child("PaintTargetCube",true,false) != null)
		check("道幅の下見で崖に砂を置く", ed.map.side.get(ed.map.idx(CLIFF)) == "sand" and ed.map.cover == cover and ed.map.terrain == ids)
		form.canceled.emit()
		await settle()
		check("道幅のキャンセルで崖の面が元に戻る", ed.map.side == before)
	else: check("道幅の窓が開く",false)
	ui.select_tool("pencil")
	await choose("フィルター","ノイズで地形を散らす")
	var noise = ed.get_node_or_null("TerrainNoiseScatter")
	check("ノイズの設定に立方体", noise != null and noise.find_child("PaintTargetCube",true,false) != null)
	if noise:
		noise.threshold_input.value = 0
		await settle()
		var preview: Dictionary = ed.map.side.duplicate()
		check("ノイズの下見は崖だけを塗る", preview.get(ed.map.idx(CLIFF)) == "sand" and not preview.has(ed.map.idx(RAMP)) and ed.map.terrain == ids and ed.map.cover == cover)
		await click_in_popup(noise.get_ok_button())
		check("ノイズの下見と適用の崖が一致", ed.map.side == preview)
		ed.undo()
		check("ノイズを一度戻すと元の側面", ed.map.side == before)


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.borderless = true
	root.gui_embed_subwindows = true
	temp_dir = OS.get_temp_dir().path_join("vahren-cube-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	ed = BattleProbe.new()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.files.recent_path = temp_dir.path_join("recent.json")
	ed.files.backup_dir = temp_dir.path_join("backups")
	ed._height_ui.settings.storage_path = temp_dir.path_join("settings.json")
	root.add_child(ed)
	await settle()
	await test_paint(false)
	await test_paint(true)
	var ui = ed._height_ui
	for tool in ["brush","pencil","airbrush","eraser","fill","gradient","stamp","path_terrain","path"]:
		ui.select_tool(tool)
		await settle()
		var cube: Control = ui._target_row.find_child("PaintTargetCube",true,false)
		check(tool + "の設定に立方体", cube != null and cube.is_visible_in_tree())
	await test_dialogs()
	var edge := Vector2i(ed.map.width-1, 12)
	check("地図の外周の高台にも実際の縦の面がある", Vector2i.RIGHT in ui.terrain_target.face_edges(ed, edge))
	ui.select_tool("brush")
	var before: Array = [ui.terrain_target.top, ui.terrain_target.side, ui.terrain_target.cover]
	await key(KEY_F4)
	check("F4で塗る面を切り替える", before != [ui.terrain_target.top, ui.terrain_target.side, ui.terrain_target.cover])
	ed.queue_free()
	await settle()
	print("塗る面の立方体：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng != 0))
