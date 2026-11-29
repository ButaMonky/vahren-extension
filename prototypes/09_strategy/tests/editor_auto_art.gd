# 地形メーカーの重み・範囲を実際の入力欄から保存して再読する。
# 真上・斜めの表示は、木の足元に対応する画面の画素を表示・非表示・削除の前後で比べる。
extends "res://tests/editor_gimp_keys.gd"

const Actions := preload("res://scripts/editor/auto_object_actions.gd")
const CELL := Vector2i(16, 12)


# 描画が済んだフレームの同じ画素を比較する。
func capture() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# 足元の周辺で変わった画素を数える。HUDや離れた場所の動きは数えない。
func changed(a: Image, b: Image, point: Vector2) -> int:
	var box := Rect2i(Vector2i(point) - Vector2i(22, 45), Vector2i(45, 58)).intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	var count := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if a.get_pixel(x, y) != b.get_pixel(x, y): count += 1
	return count


# 実際の編集欄と保存ボタンで、種類・比率・数値範囲を世界に記録する。
func author() -> String:
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.refresh_world_terrains()
	ed.set_mode("terrain_maker")
	await settle()
	var maker = ed.terrain_maker
	maker.select_terrain("forest")
	maker.duplicate_terrain()
	var field: LineEdit = maker.form.title_field
	field.text = "試験用の混合林"
	field.text_changed.emit(field.text)
	var id: String = maker.selected_id
	var controls = maker.form.auto_objects
	var toggle: Button = controls.get_child(0)
	var scroll: ScrollContainer = maker.form.get_parent()
	scroll.ensure_control_visible(toggle)
	await settle()
	await tap(toggle.get_global_rect().get_center())
	check("自動で置く物の欄をクリックして開く", controls._options.is_visible_in_tree())
	var removes: Array = controls._types.get_children()
	(removes.back().get_child(2) as Button).pressed.emit()
	var add: Button = controls.find_child("AutoAddType", true, false)
	add.pressed.emit()
	var row = controls._types.get_child(2)
	var choice: OptionButton = row.get_child(0)
	for item in choice.item_count:
		if choice.get_item_metadata(item) == "scenery_tree_pine":
			choice.select(item)
			choice.item_selected.emit(item)
			break
	(row.get_child(1) as SpinBox).value = 55
	for settings in [["density",100],["scale_min",90],["scale_max",115],["angle_min",-12],["angle_max",18],["seed",21],["edge_distance",2]]:
		(controls._numbers[settings[0]] as SpinBox).value = settings[1]
	scroll.ensure_control_visible(controls._numbers.edge_distance)
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://task-110-maker.png")
	await tap(maker._save.get_global_rect().get_center())
	maker.select_terrain("grass")
	maker.select_terrain(id)
	var rule: Dictionary = maker.draft.get("auto_objects", {})
	check("保存・再読で木の種類と割合を維持", rule.get("types",[]).size() == 3 and rule.types[2].id == "scenery_tree_pine" and rule.types[2].weight == 55)
	check("密度・大きさ・角度・種・端の距離を維持", rule.get("density") == 1.0 and rule.get("scale_min") == .9 and rule.get("scale_max") == 1.15 and rule.get("angle_min") == -12 and rule.get("angle_max") == 18 and rule.get("seed") == 21 and rule.get("edge_distance") == 2)
	return id


# 二つのカメラで同時に見えている木を消し、草花や石を描く仕組みとの二重表示も調べる。
func pictures() -> void:
	var raw: Dictionary = ed.BattleMap.blank_dict(32, 24)
	raw.terrain_palette = {"g":"dirt","f":"forest"}
	raw.terrain.fill("g".repeat(32))
	raw.terrain[CELL.y] = "g".repeat(CELL.x) + "f" + "g".repeat(31 - CELL.x)
	raw.terrain_overrides = {"forest":{"auto_objects":{"density":1, "types":[{"id":"scenery_tree_round", "weight":1}]}}}
	ed.replace_map(raw, false)
	ed.set_mode("object")
	ed.set_view_mode("top")
	ed.split_view.set_enabled(true)
	ed.split_view.look_at(Vector2(CELL))
	await settle()
	var source: Dictionary = ed.map.auto_object_at(ed.map.idx(CELL))
	check("木が1本だけで、旧方式の木は描かない", ed.map.auto_object_count() == 1 and not ed.view.renderer.decos.any(func(d): return d.id.begins_with("tree")))
	if source.is_empty(): return
	var foot := Vector2(CELL) + Vector2(0.5 + source.dx, 0.5 + source.dy)
	var centers := []
	for kind in ["top","iso"]:
		var pane = ed.split_view.pane(kind)
		centers.append(pane.get_global_transform_with_canvas() * pane.project_ground(foot))
	var visible_image := await capture()
	visible_image.save_png("user://task-110-split.png")
	Actions.show_objects(ed, false)
	var hidden_image := await capture()
	for i in 2:
		print(["真上","斜め"][i], centers[i], "・変化画素 ", changed(visible_image, hidden_image, centers[i]))
		check(["真上","斜め"][i]+"の木を足元の画素で識別", changed(visible_image, hidden_image, centers[i]) > 10)
	Actions.show_objects(ed, true)
	ed.map.remove_auto_object(ed.map.idx(CELL))
	var removed_image := await capture()
	for i in 2:
		check(["真上","斜め"][i]+"で消した木の絵も消える", changed(hidden_image, removed_image, centers[i]) == 0)
	ed.map.clear_auto_exclusions()
	ed.split_view.set_enabled(false)
	ed.set_view_mode("iso")
	ed.camera.zoom = Vector2.ONE
	ed.look_at_cell(Vector2(CELL))
	ed.camera.force_update_scroll()
	await settle()
	var screen: Vector2 = ed.get_canvas_transform() * ed.to_screen(foot.x, foot.y, ed.view.renderer.ground_at(foot.x, foot.y))
	var normal_image := await capture()
	print("木の足元 ", screen)
	Actions.show_objects(ed, false)
	var ground_image := await capture()
	check("単画面の斜め表示でも同じ木が見える", changed(normal_image, ground_image, screen) > 10)
	Actions.show_objects(ed, true)
	ed.map.fix_auto_object(ed.map.idx(CELL))
	ed.view._add_statics()
	var tree: Dictionary = ed.map.objects.back()
	var fixed_image := await capture()
	check("固定しても旧素材と同じ画素位置に残る", changed(normal_image, fixed_image, screen) == 0)
	tree.state = "burning"
	ed.view.on_object_state(tree, "burning")
	var fire_image := await capture()
	check("燃えた木の絵と火の表示が変わる", changed(fixed_image, fire_image, screen) > 10 and not ed.view._fires.is_empty())
	tree.state = "broken"
	ed.view.on_object_state(tree, "broken")
	for child in ed.view.get_children():
		if child is GPUParticles2D: child.hide()
	var broken_image := await capture()
	check("壊れた木の絵が消える", changed(ground_image, broken_image, screen) == 0)


# 設定ファイルには一時の素材フォルダーを使う。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("vahren-auto-art-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	await author()
	await pictures()
	ed.queue_free()
	await settle()
	print("木の設定と表示：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
