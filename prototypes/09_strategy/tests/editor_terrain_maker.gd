extends "res://tests/editor_gimp_keys.gd"

const Store := preload("res://scripts/terrain_world.gd")

# 実際のタブをクリックする。地図が2画面の状態でも同じ位置から開く。
func open_maker() -> void:
	var tabs = ed._mode_tabs
	await tap(tabs.get_global_transform_with_canvas()*tabs.get_tab_rect(6).get_center())

func _initialize() -> void:
	temp_dir = OS.get_temp_dir().path_join("vahren-maker-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	await start_editor()
	await fresh_map()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.refresh_world_terrains()
	var original: Dictionary = ed.map.to_dict().duplicate(true)
	for split in [false,true]:
		ed.set_mode("terrain")
		ed.split_view.set_enabled(split)
		await settle()
		await open_maker()
		check("地図2画面=%sから7番目のタブを開く"%split,ed.mode=="terrain_maker" and ed.terrain_maker.is_visible_in_tree() and not ed.minimap.is_visible_in_tree())
		ed.set_mode("terrain")
		check("定義画面から元の地図に戻る",ed.split_view.enabled==split and ed.map.to_dict()==original)
	await open_maker()
	var maker = ed.terrain_maker
	var initial: Dictionary = ed.data.terrains.magma.duplicate(true)
	maker.select_terrain("magma")
	maker.duplicate_terrain()
	var title_field: LineEdit = maker.find_child("TerrainMakerName",true,false)
	title_field.text = "熱くないマグマ"
	title_field.text_changed.emit(title_field.text)
	var popup: PopupMenu = maker.find_child("TerrainMakerEffects",true,false).get_popup()
	for i in popup.item_count:
		if popup.get_item_metadata(i)=="burn": popup.index_pressed.emit(i)
	var start := Time.get_ticks_usec()
	check("複製を今の世界へ保存",maker.save_current())
	print("地形定義の複製保存・一覧更新 %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	var copy_id: String = maker.selected_id
	check("複製には別ID・同じタイル・効果だけ独立",copy_id!="magma" and ed.data.terrains.has(copy_id) and ed.tileset.layer_of(copy_id)==ed.tileset.layer_of("magma") and initial.effects.any(func(effect):return effect.id=="burn") and not ed.data.terrains[copy_id].effects.any(func(effect):return effect.id=="burn") and ed.data.terrains.magma==initial)
	var ground = maker.find_child("TerrainPreviewGround",true,false)
	var swatch = maker.find_child("TerrainPreviewSwatch",true,false)
	var play = maker.find_child("TerrainPreviewPlay",true,false)
	check("中央に斜めの下見・真上の色・再生ボタン",ground!=null and ground.is_visible_in_tree() and swatch!=null and swatch.is_visible_in_tree() and play!=null and play.is_visible_in_tree())
	if play:
		await tap(play.get_global_rect().get_center())
		await settle()
		check("再生操作を受け取る", maker.find_child("TerrainMakerPreview",true,false).playing)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://task-104.png")
	ed.set_mode("terrain")
	ed._height_ui.select_tool("brush")
	await settle()
	var add = ed._height_ui.palette_view.find_child("PaletteAdd",true,false)
	var palette_scroll := ed._height_ui.palette_view.find_child("PaletteScroll",true,false) as ScrollContainer
	palette_scroll.ensure_control_visible(add)
	await settle()
	await tap(add.get_global_rect().get_center())
	var catalog = ed._height_ui.palette_view.find_child("PaletteCatalog",true,false)
	var found := false
	check("地形のパレットの一覧を画面に開く", catalog != null and catalog.is_visible_in_tree())
	if catalog and catalog.is_visible_in_tree():
		var entries: ItemList = catalog.find_child("PaletteTerrainList",true,false)
		for i in entries.item_count:
			if entries.get_item_metadata(i)==copy_id: found=true
		await tap(catalog.find_child("PaletteCloseCatalog",true,false).get_global_rect().get_center())
	check("保存直後に描画地形の一覧へ反映",found)
	ed.begin_edit()
	ed.set_cell(Vector2i(1,1),copy_id,-1,-1)
	ed.end_edit()
	await open_maker()
	maker.select_terrain(copy_id)
	maker.request_delete()
	await settle()
	var notified := false
	for node in maker.find_children("*","Label",true,false):
		if "1 マス" in node.text or "1マス" in node.text: notified=true
	for win_node in ed.find_children("*","AcceptDialog",true,false):
		if win_node.visible and ("1 マス" in win_node.dialog_text or "1マス" in win_node.dialog_text):
			notified=true
			win_node.hide()
			win_node.canceled.emit()
	check("使っている1マスを知らせて定義を保持",notified and Store.has_local("共通",copy_id,ed.terrain_library_root))
	maker.new_terrain()
	check("新規を保存",maker.save_current())
	var new_id: String = maker.selected_id
	check("新規IDは世界に保存される",new_id!=copy_id and Store.has_local("共通",new_id,ed.terrain_library_root))
	maker.request_delete()
	await settle()
	for win_node in ed.find_children("*","ConfirmationDialog",true,false):
		if win_node.visible:
			win_node.hide()
			win_node.confirmed.emit()
	await settle()
	check("使用していない自作地形を削除",not Store.has_local("共通",new_id,ed.terrain_library_root))
	preload("terrain_world_cases.gd").run(ed,check)
	ed.queue_free()
	await settle()
	print("地形を作る：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
