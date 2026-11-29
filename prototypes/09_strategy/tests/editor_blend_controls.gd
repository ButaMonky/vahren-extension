# 地形メーカーで境目の素材と型を設定し、一時の世界に保存して再読する。
# どちらの表示メニューを使っても同じ表示状態になることを、画面のチェックで確かめる。
extends "res://tests/editor_gimp_keys.gd"

# 実際の選択肢から素材IDまたは型を選ぶ。
func select_entry(choice: OptionButton, id: String) -> void:
	for i in choice.item_count:
		if choice.get_item_metadata(i) == id:
			choice.select(i)
			choice.item_selected.emit(i)
			return
	check("選べる素材・型 " + id, false)


# 世界の設定を入力・保存し、別の地形に移ったあとに読み直して調べる。
func author() -> void:
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.refresh_world_terrains()
	ed.set_mode("terrain_maker")
	await settle()
	var maker = ed.terrain_maker
	maker.select_terrain("grass")
	maker.duplicate_terrain()
	var form = maker.form
	var toggle: Button = form.find_child("TerrainMakerBlend", true, false)
	var scroll: ScrollContainer = form.get_parent()
	scroll.ensure_control_visible(toggle)
	await settle()
	await tap(toggle.get_global_rect().get_center())
	check("境目の設定欄を開く", form.blend_group.is_visible_in_tree())
	check("未指定の順番は元のタイル順、幅は3px", form.blend_priority.value == form.tile.selected and form.blend_width.value == 3)
	form.blend_priority.value = -7
	form.blend_width.value = 5
	select_entry(form.blend_shape, "noise")
	select_entry(form.blend_tile, "sand")
	check("16枚素材の指定中は自動の型を休止", form.blend_shape.disabled)
	var id: String = maker.selected_id
	scroll.ensure_control_visible(form.blend_tile)
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://task-111-maker.png")
	await tap(maker._save.get_global_rect().get_center())
	maker.select_terrain("grass")
	maker.select_terrain(id)
	var record: Dictionary = maker.draft
	check("素材と順番・幅・型が再読後も同じ", record.get("blend_priority") == -7 and record.get("blend_width") == 5 and record.get("blend_shape") == "noise" and record.get("blend_tile") == "sand")
	select_entry(form.blend_tile, "")
	select_entry(form.blend_shape, "jagged")
	await tap(maker._save.get_global_rect().get_center())
	maker.select_terrain("grass")
	maker.select_terrain(id)
	check("素材を外して自動のぎざぎざに戻せる", maker.draft.get("blend_tile") == "" and maker.draft.get("blend_shape") == "jagged" and not form.blend_shape.disabled)


# 通常の表示メニューと地形モードのメニューの両方で切り替える。
func menus() -> void:
	ed.set_mode("terrain")
	ed.split_view.set_enabled(true)
	await settle()
	var before: Dictionary = ed.map.to_dict()
	var was_dirty: bool = ed.dirty
	var popup := get_popup("表示")
	var index := index_of(popup, "境目のなじませ")
	check("初期はなじませを表示", index >= 0 and popup.is_item_checked(index))
	if index < 0: return
	await press_item(popup, index)
	check("二画面でオフにしても地図は編集されない", not ed.terrain_blend_enabled and not ed.map.show_terrain_blend and ed.dirty == was_dirty and ed.map.to_dict() == before)
	ed.set_mode("object")
	await settle()
	var general: MenuButton
	for item in ed._top_bar.get_children():
		if item is MenuButton and item.text == "表示": general = item
	general.show_popup()
	popup = general.get_popup()
	index = index_of(popup, "境目のなじませ")
	check("通常の表示メニューのチェックもオフ", index >= 0 and not popup.is_item_checked(index))
	if index < 0: return
	await press_item(popup, index)
	check("通常メニューから両画面をオンに戻す", ed.terrain_blend_enabled and ed.map.show_terrain_blend)


# 一時の保存先で作者の設定と表示メニューの往復を確認する。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("vahren-blend-form-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	await author()
	await menus()
	ed.queue_free()
	await settle()
	print("境目の設定画面：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
