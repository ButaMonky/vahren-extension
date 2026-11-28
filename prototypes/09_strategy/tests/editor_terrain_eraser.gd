# 地形モードの消しゴムから保存・戦闘側の地図までを確かめる。
extends "res://tests/editor_gimp_keys.gd"

# 通常の地図画面へ入力し、未設定と指定した背景の両方を確かめる。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-terrain-eraser-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	ed.set_mode("terrain")
	await settle()
	var ui = ed._height_ui
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	var cell := Vector2i(15, 12)
	var idx: int = ed.map.idx(cell)
	var h: int = ed.map.h_at(cell)
	var edge: int = ed.map.edge[idx]
	var square := ed.find_child("BackgroundHeight", true, false) as Button
	check("地形の背景は初期状態で未設定と表示する", ui.background_terrain == "unset" and square.tooltip_text.ends_with("未設定"))
	check("従来の地図は今までどおりの草地で開く", ed.map.terrain[idx] == "grass")
	await key(KEY_X)
	check("Xで未設定を描画側にも入れ替えられる", tool.current == "unset" and ui.background_terrain == "grass")
	await key(KEY_D)
	check("Dで描画は草地、背景は未設定に戻る", tool.current == "grass" and ui.background_terrain == "unset")
	await tap(square.get_global_rect().get_center())
	var picker_window := dialog("背景の地形")
	check("背景の四角から地形の選択窓が開く", picker_window != null)
	if picker_window:
		var choice := picker_window.find_child("TerrainChoice", true, false) as OptionButton
		check("背景の選択窓でも未設定を選んでいる", choice != null and choice.get_item_text(choice.selected) == "未設定")
		await close_dialog(picker_window)
	var eraser := ed.find_child("TerrainEraser", true, false) as CheckButton
	check("地形を塗る道具の消しゴムが見える", eraser != null and eraser.is_visible_in_tree())
	if eraser: await tap(eraser.get_global_rect().get_center())
	await tap(pos_at(cell))
	check("消しゴムは地面の高さと岸を保って未設定に戻す", ed.map.terrain[idx] == "unset" and ed.map.h_at(cell) == h and ed.map.edge[idx] == edge)
	await key(KEY_Z, true)
	check("消した一筆を取り消せる", ed.map.terrain[idx] == "grass")
	await key(KEY_Y, true)
	check("消した一筆をやり直せる", ed.map.terrain[idx] == "unset")
	var path := temp_dir.path_join("unset.json")
	check("未設定を含む地図を保存できる", ed._save(path))
	var model: Dictionary = ed.DataLoader.load_json(path)
	check("版1の地形パレットに正式な未設定IDがある", int(model.version) == 1 and "unset" in model.terrain_palette.values())
	ed._open_dict(model)
	check("読み直しても草地や穴に変わらない", ed.map.terrain[idx] == "unset" and ed.map.terrain[idx + 1] == "grass")
	var data: Dictionary = ed.DataLoader.load_all()
	var battle = ed.BattleMap.new()
	battle.setup(model, data.terrains, data.rules, data.objects)
	var sim := preload("res://scripts/battle_sim.gd").new()
	sim.map = battle
	check("ゲームでも未設定は通行可能な通常地面として扱う", battle.terrain_defs.has("unset") and sim.cell_props(idx) == [1, 10, 0])
	check("専用の地形画像で描く", ed.tileset.layer_ids[ed.tileset.layer_of("unset")] == "unset" and not ed.tileset.layer_liquid[ed.tileset.layer_of("unset")])
	ui.set_paint_terrain("rock", true)
	await tap(pos_at(Vector2i(16, 12)))
	check("別の背景を選ぶと、その地形に戻す", ed.map.terrain[idx + 1] == "rock")
	await key(KEY_E, false, true)
	await tap(pos_at(Vector2i(16, 12)))
	check("消しゴムを切ると描画の地形で再び塗れる", not tool.erasing and ed.map.terrain[idx + 1] == "grass")
	root.warp_mouse(pointer)
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("地形の背景と消しゴムの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
