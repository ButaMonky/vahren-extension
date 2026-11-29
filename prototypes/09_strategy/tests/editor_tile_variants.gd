# 出やすさと保存結果を、地形モードで使うマップと右クリックの入口で確かめる。
extends "res://tests/editor_gimp_keys.gd"

const CELL := Vector2i(32,32)
const CHOICES := [{"tile":"grass","weight":2},{"tile":"sand","weight":1},{"tile":"rock","weight":1}]


func samples() -> PackedStringArray:
	var out := PackedStringArray()
	for y in ed.map.height:
		for x in ed.map.width:
			out.append(ed.map.variant_tile_at(Vector2i(x,y),"top"))
	return out


func seed_control(value: int) -> void:
	ed.open_data_window(0)
	await settle()
	var field := ed.data_window.find_child("VisualSeed",true,false) as SpinBox
	check("地図の設定に絵の種を表示", field != null)
	if field: field.value = value
	ed.data_window.hide()
	await settle()


func right_click() -> PopupMenu:
	var pos := pos_at(CELL)
	await motion(pos,root.get_mouse_position())
	mouse(pos,true,false,false,false,MOUSE_BUTTON_RIGHT)
	mouse(pos,false,false,false,false,MOUSE_BUTTON_RIGHT)
	await settle()
	return ed._ui.get_node_or_null("TileVariantMenu") as PopupMenu


func pins_and_files() -> void:
	ed.set_mode("terrain")
	ed.set_view_mode("top")
	ed._height_ui.select_tool("brush")
	ed.look_at_cell(Vector2(CELL)+Vector2(.5,.5))
	ed.camera.force_update_scroll()
	await settle()
	var original: String = ed.map.variant_tile_at(CELL,"top")
	var menu := await right_click()
	check("筆で地図を右クリックすると固定の項目が開く", menu != null and menu.visible)
	if menu == null: return
	await press_item(menu,index_of(menu,"この絵に固定"))
	var index: int = ed.map.idx(CELL)
	check("今の上面の絵が固定された", ed.map.variant_pins.has(index))
	ed.undo()
	check("取り消しで固定印が消える", not ed.map.variant_pins.has(index))
	ed.redo()
	menu = await right_click()
	check("固定後も絵の選択メニューが開く",menu != null)
	if menu:
		var sub := menu.get_item_submenu_node(index_of(menu,"上の絵を選ぶ"))
		var alternate := 1 if original != "sand" else 2
		sub.id_pressed.emit(alternate)
		check("上の絵を選び直せる", ed.map.variant_tile_at(CELL,"top") == CHOICES[alternate].tile)
		menu.hide()
		await settle()
		ed.undo()
	menu = await right_click()
	check("固定解除のメニューが開く",menu != null)
	if menu:
		await press_item(menu,index_of(menu,"固定を外す"))
		check("マスの固定を外せる", not ed.map.variant_pins.has(index))
		ed.undo()
	var burn_seed: int = ed.map.variation_seed
	await seed_control(5009)
	check("絵の種を変えても木の種と固定した絵は同じ", ed.map.visual_seed == 5009 and ed.map.variation_seed == burn_seed and ed.map.variant_tile_at(CELL,"top") == original)
	var path := temp_dir.path_join("pins.json")
	check("地図を書き出せる", ed._export_map(path))
	var file := FileAccess.open(path,FileAccess.READ)
	if not file: return
	var saved = JSON.parse_string(file.get_as_text())
	file.close()
	ed.replace_map(saved,false)
	check("ファイルを読み直しても固定した絵と種が残る", ed.map.visual_seed == 5009 and ed.map.variant_pins.has(index) and ed.map.variant_tile_at(CELL,"top") == original)


func _initialize() -> void:
	await settle()
	root.size = Vector2i(1920,1080)
	temp_dir = OS.get_temp_dir().path_join("tile-variants-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	var raw: Dictionary = ed.BattleMap.blank_dict(64,64)
	raw.terrain_palette = {"g":"grass"}
	raw.terrain.fill("g".repeat(64))
	raw.terrain_overrides = {"grass":{"top_variants":CHOICES,"cliff_variants":[{"tile":"rock","weight":1}],"variant_avoid_repeat":false}}
	ed.replace_map(raw,false)
	var initial := samples()
	var counts := [initial.count("grass"),initial.count("sand"),initial.count("rock")]
	print("4096マス・重み2:1:1の上面　草／砂／岩 ",counts)
	check("草50%、砂と岩各25%（許容それぞれ4ポイント）", absf(counts[0]/4096.0-.5)<.04 and absf(counts[1]/4096.0-.25)<.04 and absf(counts[2]/4096.0-.25)<.04)
	check("同じ種と座標なら毎回同じ絵", samples() == initial)
	await seed_control(17)
	check("種を変えると配置が変わる", samples() != initial)
	await seed_control(0)
	check("種を戻すと全4096マス元どおり", samples() == initial)
	check("崖の候補が一枚なら種に関係なく同じ", ed.map.variant_tile_at(CELL,"cliff") == "rock")
	await pins_and_files()
	ed.replace_map(ed.BattleMap.blank_dict(8,8),false)
	var legacy: Dictionary = ed.map.to_dict()
	check("従来の地図には固定印・種の保存欄を増やさない", not legacy.has("variant_pins") and not legacy.has("visual_seed"))
	check("候補未指定の地形は従来の絵をそのまま使う", ed.map.variant_tile_at(Vector2i.ONE,"top","grass") == "grass")
	ed.queue_free()
	await settle()
	print("地形の絵のばらつき：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng > 0))
