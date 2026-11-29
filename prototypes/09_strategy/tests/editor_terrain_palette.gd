# 地形パレットの見た目、操作、保存を実際の編集画面で確かめる。
# 素材と作業ファイルには試験専用の一時フォルダーを使う。
extends "res://tests/editor_gimp_keys.gd"

const BASIC := ["grass", "dirt", "sand", "water", "rock", "forest", "snow", "unset"]
var palette
var view: Control
var paint


# 一時の素材ライブラリで起動し、旧来の高さモードも同じ画面で試す。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-palette-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed.terrain_library_root = temp_dir.path_join("library")
	await fresh_map()
	# 小地図の自動最小倍率が等倍を上回らない寸法で試す。
	ed.replace_map(ed.BattleMap.blank_dict(96, 64), false)
	ed.refresh_world_terrains()
	ed.look_at_cell(Vector2(16.5, 12.5))
	ed.set_mode("terrain")
	ed._height_ui.select_tool("brush")
	await settle()
	palette = ed._height_ui.palette
	view = ed._height_ui.palette_view
	paint = ed.tools[ed._tool_numbers.tool_terrain]
	check("初期の組と8個の順序", palette.active_group == "基本" and palette.ids() == BASIC)
	var bg := ed.find_child("BackgroundHeight", true, false) as Control
	check("地形モードの道具箱はパレットを表示し、背景の四角を隠す",
		view.is_visible_in_tree() and (not bg or not bg.is_visible_in_tree()))
	await appearance()
	ed._height_ui.panels.set_state("left","slim",false)
	await settle()
	var chip:=ed.find_child("SlimTerrainPalette",true,false) as Button
	var slim_bg:=ed.find_child("SlimBackgroundHeight",true,false) as Button
	check("細い左パネルでも選んだ地形だけを表示",chip.is_visible_in_tree() and chip.icon!=null and not slim_bg.is_visible_in_tree())
	await tap(chip.get_global_rect().get_center())
	check("細い左パネルの地形からパレットを開く",view.is_visible_in_tree())
	await catalog_and_order()
	await scroll_grid()
	await number_keys()
	await maker_drag()
	await gradient_and_paint()
	await groups_and_save()
	root.warp_mouse(pointer)
	ed.queue_free()
	await settle()
	print("地形パレット：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 表示中の見本の中心をクリックする。
func button_in(container: Node, id: String) -> Button:
	return container.find_child(id, true, false) as Button


# 画面上に出ていないボタンを押したことにしない。
func click_button(container: Node, id: String) -> bool:
	var button := button_in(container, id)
	if not button or not button.is_visible_in_tree():
		check("押せるボタン " + id, false)
		return false
	var ancestor := button.get_parent()
	while ancestor is Control:
		if ancestor is ScrollContainer:
			(ancestor as ScrollContainer).ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	await settle()
	await tap(button.get_global_rect().get_center())
	return true


# 枠線に黄色が描かれたか、見本の上辺で連続する画素を数える。
func has_outline(frame: Image, tile: Button) -> bool:
	var factor := Vector2(frame.get_size()) / root.get_visible_rect().size
	var rect := tile.get_global_rect()
	var width := int(rect.size.x * factor.x)
	for inset in range(0, ceili(5 * factor.y)):
		var hits := 0
		for dx in range(width / 4, 3 * width / 4):
			var p := Vector2i(rect.position * factor) + Vector2i(dx, inset)
			var color := frame.get_pixelv(p)
			if color.r > 0.82 and color.g > 0.64 and color.b < 0.45:
				hits += 1
		if hits > width / 3:
			return true
	return false


# 文字のない絵、ポインター位置の説明、唯一の黄色い選択枠を調べる。
func appearance() -> void:
	await click_button(view, "PaletteTile_rock")
	var rock := button_in(view, "PaletteTile_rock")
	if not rock: return
	check("岩場の上にポインターを置くと名前を案内", root.gui_get_hovered_control() == rock and rock.get_tooltip().contains("岩場"))
	await motion(ed._map_space.get_global_rect().get_center(), root.get_mouse_position())
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var marked: Array[String] = []
	var images_only := true
	for id: String in BASIC:
		var tile := button_in(view, "PaletteTile_" + id)
		images_only = images_only and tile != null and tile.text.is_empty() and tile.icon != null
		if tile and has_outline(frame, tile): marked.append(id)
	check("8つの絵に文字が無い", images_only)
	check("クリックした岩場だけに黄色い枠が描かれる", marked == ["rock"] and paint.current == "rock")
	check("単画面を保存", frame.save_png("user://task-105-single.png") == OK)


# 合成したマウス移動を配信し、Godotの標準ドラッグが始まったことも確認する。
func drag_to(label: String, start: Vector2, finish_pos: Vector2) -> void:
	await motion(start, root.get_mouse_position())
	mouse(start, true)
	var via := start + Vector2(16, 0)
	var last := start
	for pos: Vector2 in [via, finish_pos]:
		var event := InputEventMouseMotion.new()
		event.position = pos
		event.global_position = pos
		event.relative = pos - last
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(event, true)
		await settle()
		last = pos
	check(label + "のドラッグが始まる", root.gui_is_dragging())
	mouse(finish_pos, false)
	await settle()


# 右クリックして、実際に開いたメニューの項目を選ぶ。
func tile_menu(id: String, action: int) -> void:
	var tile := button_in(view, "PaletteTile_" + id)
	if not tile:
		check("右クリックする見本 " + id, false)
		return
	var pos := tile.get_global_rect().get_center()
	await motion(pos, root.get_mouse_position())
	mouse(pos, true, false, false, false, MOUSE_BUTTON_RIGHT)
	mouse(pos, false, false, false, false, MOUSE_BUTTON_RIGHT)
	await settle()
	var menu := view.find_child("PaletteTileMenu", true, false) as PopupMenu
	if menu and menu.visible:
		await press_item(menu, menu.get_item_index(action))
	else: check("見本の右クリックメニュー", false)


# ＋の一覧を名前で絞り、選択またはドラッグでパレットに足す。
func catalog(id: String, drag: bool) -> void:
	var panel := view.find_child("PaletteCatalog", true, false) as Control
	if not panel or not panel.is_visible_in_tree():
		await click_button(view, "PaletteAdd")
	panel = view.find_child("PaletteCatalog", true, false) as Control
	if not panel or not panel.is_visible_in_tree():
		check("パレットの地形一覧を開ける", false)
		return
	var search := panel.find_child("TerrainChoiceSearch", true, false) as LineEdit
	var category := panel.find_child("TerrainChoiceCategory", true, false) as OptionButton
	var list := panel.find_child("PaletteTerrainList", true, false) as ItemList
	search.text = id
	search.text_changed.emit(id)
	await settle()
	var match_index := -1
	for i in list.item_count:
		if list.get_item_metadata(i) == id:
			match_index = i
			break
	var found := match_index >= 0
	check("ID検索で分類と絵つきの地形を表示 " + id, found and category.item_count > 1 and list.get_item_icon(match_index) != null)
	if not found:
		await click_button(panel, "PaletteCloseCatalog")
		return
	var item := list.get_global_transform_with_canvas() * list.get_item_rect(match_index).get_center()
	if drag:
		var dest := button_in(view, "PaletteAdd")
		await drag_to("地形一覧", item, dest.get_global_rect().get_center())
	else:
		await tap(item)
		await click_button(panel, "PaletteAddSelected")
	if is_instance_valid(panel) and panel.is_visible_in_tree():
		await click_button(panel, "PaletteCloseCatalog")
	check("一覧から末尾に追加 " + id, not palette.ids().is_empty() and palette.ids().back() == id)


# メニューの左右移動と除去、実際に見本から見本へ引く並べ替えを確かめる。
func catalog_and_order() -> void:
	await catalog("meadow", false)
	await catalog("magma", true)
	await tile_menu("dirt", 1)
	check("左に動かすと土が先頭", palette.ids()[0] == "dirt")
	await tile_menu("dirt", 2)
	check("右に動かすと草地が先頭", palette.ids().slice(0, 2) == ["grass", "dirt"])
	var source := button_in(view, "PaletteTile_sand")
	var target := button_in(view, "PaletteTile_grass")
	if source and target:
		await drag_to("パレットの見本", source.get_global_rect().get_center(), target.get_global_rect().get_center())
	check("ドラッグで砂が草地より前に移る", palette.ids().find("sand") < palette.ids().find("grass"))
	await tile_menu("meadow", 0)
	check("右クリックで指定した見本だけ外す", not palette.ids().has("meadow") and palette.ids().size() == 9)
	await catalog("meadow", false)


# 境界をつまんで一段だけにし、格子の外へ出た見本をホイールで表示する。
func scroll_grid() -> void:
	var scroll := view.find_child("PaletteScroll", true, false) as ScrollContainer
	var handle := view.find_child("PaletteResize", true, false) as Control
	var initial := scroll.size.y
	var start := handle.get_global_rect().get_center()
	await motion(start, root.get_mouse_position())
	mouse(start, true)
	await motion(start - Vector2(0, 50), start, true)
	mouse(start - Vector2(0, 50), false)
	await settle()
	check("境界のドラッグでパレットの高さが縮む", scroll.size.y < initial)
	var pos := scroll.get_global_rect().get_center()
	await motion(pos, root.get_mouse_position())
	mouse(pos, true, false, false, false, MOUSE_BUTTON_WHEEL_DOWN)
	mouse(pos, false, false, false, false, MOUSE_BUTTON_WHEEL_DOWN)
	await settle()
	check("スクロールすると下の段に移る", scroll.scroll_vertical > 0)
	scroll.scroll_vertical = 0
	start = handle.get_global_rect().get_center()
	await motion(start, root.get_mouse_position())
	mouse(start, true)
	await motion(start + Vector2(0, 80), start, true)
	mouse(start + Vector2(0, 80), false)
	await settle()
	check("境界を下へ引いて元の高さ以上に広げられる", scroll.size.y >= initial)


# 地形で数字10個とAlt+1、高さで従来の1と二つの四角を確かめる。
func number_keys() -> void:
	ed.set_zoom_scale(1.5)
	if palette.ids().size() < 10:
		check("数字で選ぶ見本が10個", false)
		return
	var keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
	for i in keys.size():
		await key(keys[i])
		check("数字 %s で %s を選ぶ" % [OS.get_keycode_string(keys[i]), palette.ids()[i]], paint.current == palette.ids()[i] and ed.camera.zoom.x > 1)
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_1
		event.physical_keycode = KEY_1
		event.alt_pressed = true
		event.pressed = down
		root.push_input(event, true)
	await settle()
	check("地形のAlt+1で等倍", is_equal_approx(ed.camera.zoom.x, 1.0))
	var previous: String = paint.current
	await key(KEY_D)
	check("地形のDで選択を維持", paint.current == previous)
	await key(KEY_X)
	check("Xで9番に戻る", paint.current == palette.ids()[8])
	await key(KEY_X)
	check("再度Xで10番に戻る", paint.current == previous)
	ed.set_mode("height")
	ed.set_zoom_scale(1.5)
	await key(KEY_1)
	var fg := ed.find_child("ForegroundHeight", true, false) as Button
	var bg := ed.find_child("BackgroundHeight", true, false) as Button
	check("高さでは1が等倍で、描画・背景の四角が見える",
		is_equal_approx(ed.camera.zoom.x, 1.0) and paint.current == previous and fg.is_visible_in_tree() and bg.is_visible_in_tree())
	ed.set_mode("terrain")
	await settle()



# 見本から定義画面へ移り、定義一覧の別の地形を同じ世界のパレットへ引く。
func maker_drag() -> void:
	await tile_menu("rock", 3)
	var maker = ed.terrain_maker
	check("右クリックで岩場の定義を開く", ed.mode == "terrain_maker" and maker.selected_id == "rock")
	if ed.mode != "terrain_maker": return
	var search := maker.find_child("TerrainMakerSearch", true, false) as LineEdit
	search.text = "poison"
	search.text_changed.emit("poison")
	await settle()
	var tree := maker.find_child("TerrainMakerList", true, false) as Tree
	var row := tree.get_root().get_first_child().get_first_child()
	var target := maker.find_child("PaletteAdd", true, false) as Button
	if row and target and target.is_visible_in_tree():
		var pos := tree.get_global_transform_with_canvas() * tree.get_item_area_rect(row, 0).get_center()
		await drag_to("地形を作る一覧", pos, target.get_global_rect().get_center())
	check("定義一覧の毒沼が末尾に入る", palette.ids().back() == "poison")
	ed.set_mode("terrain")
	await settle()


# 埋め込み窓のローカル座標を主画面の座標に戻し、通常のクリックを送る。
func click_in_popup(button: Button) -> void:
	var window := button.get_window()
	var local := button.get_global_rect().get_center()
	var point := Vector2(window.position) + window.get_final_transform() * local
	await tap(point)


# マスの中心を、現在表示している片方の地図の画面座標に変換する。
func screen_cell(cell: Vector2i, side: String) -> Vector2:
	if side == "単画面": return pos_at(cell)
	var pane = ed.split_view.pane(side)
	return pane.global_position + pane.project(Vector2(cell) + Vector2.ONE * 0.5, ed.map.h_at(cell))


# 勾配の両端を地図に描く。単画面と2画面の両側で描画・スポイト・消去をする。
func gradient_and_paint() -> void:
	var a := Vector2i(13, 12)
	var b := Vector2i(19, 12)
	ed._height_ui.select_tool("gradient")
	await settle()
	await click_button(view, "PaletteTile_rock")
	await click_button(ed, "TerrainGradientEnd")
	var popup := ed.find_child("PaletteEndpointPopup", true, false)
	var snow := button_in(popup, "PaletteTile_snow") if popup else null
	check("勾配の終点ボタンを押すと雪原の見本が見える", snow != null and snow.is_visible_in_tree())
	if snow and snow.is_visible_in_tree(): await click_in_popup(snow)
	check("勾配の終わりをパレットから雪原に指定", palette.gradient_end == "snow" and paint.current == "rock")
	await click_button(ed, "TerrainGradientSwap")
	check("入れ替えで始点は雪原・終点は岩場", paint.current == "snow" and palette.gradient_end == "rock")
	var start := pos_at(a)
	var end := pos_at(b)
	await motion(start, root.get_mouse_position())
	mouse(start, true)
	await motion(end, start, true)
	mouse(end, false)
	await settle()
	check("勾配を引くと始点と終点の地形が地図に描かれる", ed.map.terrain[ed.map.idx(a)] == "snow" and ed.map.terrain[ed.map.idx(b)] == "rock")
	ed.undo()
	ed._height_ui.select_tool("brush")
	ed.set_brush_diameter(1)
	ed.begin_edit()
	ed.set_cell(b, "marsh", -1, -1)
	ed.end_edit()
	for side: String in ["単画面", "top", "iso"]:
		ed.split_view.set_enabled(side != "単画面")
		if side != "単画面": ed.split_view.activate_kind(side)
		ed.look_at_cell(Vector2(16.5, 12.5))
		await settle()
		await click_button(view, "PaletteTile_sand")
		await tap(screen_cell(a, side))
		check(side + "で選んだ砂浜を地図に塗る", ed.map.terrain[ed.map.idx(a)] == "sand")
		await tap(screen_cell(b, side), true)
		check(side + "でスポイトが湿地を1個だけ足して選ぶ", paint.current == "marsh" and palette.ids().count("marsh") == 1 and palette.ids().back() == "marsh")
		await key(KEY_E, false, true)
		await tap(screen_cell(a, side))
		check(side + "で背景レイヤーを消すと未設定", ed.map.terrain[ed.map.idx(a)] == "unset")
		await key(KEY_P)
	ed.layer_stack.add(ed)
	await click_button(view, "PaletteTile_rock")
	await tap(screen_cell(a, "iso"))
	var layer: Dictionary = ed.layer_stack.layers[ed.layer_stack.selected]
	var idx: int = ed.map.idx(a)
	check("上のレイヤーに岩場を描く", layer.terrain[idx] == "rock")
	await key(KEY_E, false, true)
	await tap(screen_cell(a, "iso"))
	check("上のレイヤーだけが透明に戻る", layer.terrain[idx] == "" and ed.map.terrain[idx] == "unset")
	await key(KEY_P)
	await RenderingServer.frame_post_draw
	check("2画面を保存", root.get_texture().get_image().save_png("user://task-105-split.png") == OK)


# 組の操作メニューから命名欄または削除確認を開いて確定する。
func group_action(action: int, title := "") -> void:
	var menu := view.find_child("PaletteGroupMenu", true, false) as MenuButton
	await tap(menu.get_global_rect().get_center())
	await press_item(menu.get_popup(), menu.get_popup().get_item_index(action))
	var id := "PaletteDeleteGroup" if action == 3 else "PaletteGroupDialog"
	var prompt := view.find_child(id, true, false) as AcceptDialog
	if not prompt or not prompt.visible:
		check("組の操作確認を開く " + id, false)
		return
	if action != 3:
		var field := prompt.find_child("PaletteGroupName", true, false) as LineEdit
		field.text = title
		field.text_changed.emit(title)
	await click_in_popup(prompt.get_ok_button())
	if prompt.visible:
		check("組の確定ボタンが閉じる " + id, false)
		await close_dialog(prompt)


# 選び欄を通して組を切り替える。
func select_group(title: String) -> void:
	var groups := view.find_child("PaletteGroups", true, false) as OptionButton
	await tap(groups.get_global_rect().get_center())
	for i in groups.item_count:
		if groups.get_item_text(i) == title:
			await press_item(groups.get_popup(), i)
			return
	groups.get_popup().hide()
	check("組の選択肢 " + title, false)


# 組と順番は世界に、選んだ組の名前だけは作業ファイルにも記録される。
func groups_and_save() -> void:
	var basic: Array = palette.ids().duplicate()
	await click_button(view, "PaletteTile_dirt")
	await group_action(0, "山")
	check("空の組を作成", palette.active_group == "山" and palette.ids().is_empty())
	await catalog("rock", false)
	await group_action(1, "山の写し")
	check("組の複製で岩場を引き継ぐ", palette.active_group == "山の写し" and palette.ids() == ["rock"] and paint.current == "rock")
	await group_action(2, "雪山")
	check("組を改名", palette.active_group == "雪山" and not palette.group_names().has("山の写し"))
	await catalog("snow", false)
	await select_group("山")
	check("複製元は岩場だけのまま", palette.ids() == ["rock"])
	await group_action(3)
	check("指定した組だけを削除", not palette.group_names().has("山") and palette.group_names().has("雪山"))
	await select_group("基本")
	check("基本に戻すと並びと直前の土を復元", palette.ids() == basic and paint.current == "dirt")
	await select_group("雪山")
	check("雪山に切り替え直すと雪原を復元", paint.current == "snow")
	var work := temp_dir.path_join("mountain.work.json")
	var game := temp_dir.path_join("mountain.json")
	check("作業ファイルを保存", ed._save(work))
	check("ゲーム用の地図を書き出す", ed._export_map(game))
	var work_data: Dictionary = ed.DataLoader.load_json(work)
	var game_data: Dictionary = ed.DataLoader.load_json(game)
	check("選んだ組の名前は作業ファイルにだけ入る", work_data.get("editor_palette_group") == "雪山" and not game_data.has("editor_palette_group"))
	ed.close_tab(ed.doc_i, true)
	ed.new_tab(16, 12)
	ed.map.world = "別の試験世界"
	ed.refresh_world_terrains()
	check("別の世界には基本の8個だけ", palette.group_names() == ["基本"] and palette.ids() == BASIC)
	ed.open_tab(work)
	ed.set_mode("terrain")
	await settle()
	check("作業ファイルを開き直すと世界の組・順番・名前が戻る", palette.active_group == "雪山" and palette.ids() == ["rock", "snow"] and paint.current == "snow")
	await select_group("基本")
	check("作業再開後も基本では土を選ぶ", paint.current == "dirt")
