# 地形モードの専用アイコンで道幅の曲線を開き、現在のレイヤーへ塗る。
extends "res://tests/editor_path_easing_tracks.gd"


func _initialize() -> void:
	await launch()
	root.gui_embed_subwindows = true
	var pointer := root.get_mouse_position()
	var stack = ed.layer_stack
	stack.add(ed)
	ed.begin_edit()
	ed.set_cell(Vector2i(10, 12), "", 21, -1)
	ed.end_edit()
	ed.set_mode("terrain")
	var terrain: Array = ed.map.terrain.duplicate()
	var paint: String = ed.terrain_ids().filter(func(id): return id != terrain[0])[0]
	ed._height_ui.set_paint_terrain(paint)
	var tool = ed.path_tool
	tool.command("新規")
	var model = tool.Model
	var line := {"closed":false, "nodes":[model.node(Vector2(4.25,12.5)), model.node(Vector2(28.25,12.5))],
		"width_range":[11.,11.], "soft_range":[7.,7.], "absolute_height_range":[30.,60.]}
	tool.active().lines = [line]
	tool.line_index = 0
	var before_line: Dictionary = line.duplicate(true)
	var before_layers: Array = stack.layers.duplicate(true)
	var heights: PackedInt32Array = ed.map.heights.duplicate()
	var history_count: int = ed.history.undo_count()
	ed.split_view.set_enabled(true)
	ed.split_view.look_at(Vector2(16.5,12.5))
	await settle()
	var icon := ed._height_ui.grid.get_node_or_null("Group_path_terrain") as Button
	check("地形モードにベジェパスの専用アイコンがある", icon != null and icon.is_visible_in_tree())
	if icon:
		await accessible(icon)
		await tap(icon.get_global_rect().get_center())
		form = tool.profile_window
		if is_instance_valid(form):
			var tracks = form.tracks_panel
			check("地形で表示する曲線は幅だけ", tracks.visible_ids == ["width"] and tracks.active_id == "width" and not tracks.compare.is_visible_in_tree() and not tracks.relative.is_visible_in_tree() and form.find_child("Track_soft", true, false) == null)
			check("既存の高さ道具の幅11とは独立した初期幅", form.track_range("width") == Vector2(6,6))
			check("測点の間でも片幅6マスの境界上の中心は塗り、その外は保つ", ed.map.terrain[ed.map.idx(Vector2i(10,18))]==paint and ed.map.terrain[ed.map.idx(Vector2i(10,19))]==terrain[ed.map.idx(Vector2i(10,19))])
			await edit_width()
			await check_stations()
			var picture:=await view_picture()
			picture.save_png("user://terrain-path-width.png")
			check("キャンセル前の地形を下見できる", ed.map.terrain != terrain)
			await press_form_button(form, form.get_cancel_button())
			check("キャンセルで地形・高さ・層・曲線・履歴を復元", ed.map.terrain == terrain and ed.map.heights == heights and stack.layers == before_layers and tool.current_line() == before_line and ed.history.undo_count() == history_count)
		else:
			check("アイコンから既存パスの幅を開く", false)
		if await open_terrain_form():
			await edit_width()
			var painted: Array = ed.map.terrain.duplicate()
			var selected: Dictionary = stack.layers[1]
			var two_values: bool = selected.terrain.all(func(value): return value == "" or value == paint)
			check("狭い側の幅外を保ち、広い側では同じ距離まで塗る", painted[ed.map.idx(Vector2i(9,12))] == paint and painted[ed.map.idx(Vector2i(9,16))] == terrain[ed.map.idx(Vector2i(9,16))] and painted[ed.map.idx(Vector2i(24,16))] == paint and painted[ed.map.idx(Vector2i(24,22))] == terrain[ed.map.idx(Vector2i(24,22))])
			check("選択中の層だけに地形を二値で塗る", two_values and selected.terrain.has(paint) and stack.layers.size() == 2 and stack.layers[0] == before_layers[0])
			check("全マスの高さと選択中の層の高さ・影響度を保つ", ed.map.heights == heights and selected.heights == before_layers[1].heights and selected.influence == before_layers[1].influence)
			var saved := settings_for("width")
			await press_form_button(form, form.get_ok_button())
			check("適用結果は下見した全マスと同じ", not is_instance_valid(form) and ed.map.terrain == painted and ed.map.heights == heights and tool.current_line().get("terrain_width_curve")==saved[0])
			var changed: Dictionary = tool.current_line().duplicate(true)
			check("地形専用の幅曲線と範囲を記録", changed.get("terrain_width_curve") == saved[0] and changed.get("terrain_width_range") == [saved[1].x,saved[1].y])
			changed.erase("terrain_width_curve")
			changed.erase("terrain_width_range")
			check("高さ用の道幅・ぼかし・高さ曲線の設定を保持", changed == before_line)
			if await open_terrain_form():
				check("開き直して保存した幅の形と上下限を復元", settings_for("width") == saved)
				await press_form_button(form, form.get_cancel_button())
			ed.undo()
			check("一度戻すと全マスと二つの層が元通り", ed.map.terrain == terrain and ed.map.heights == heights and stack.layers == before_layers and tool.current_line()==before_line and ed.history.undo_count()==history_count)
			ed.redo()
			check("やり直すと同じ道幅で地形が戻る", ed.map.terrain == painted and ed.map.heights == heights)
	root.warp_mouse(pointer)
	await finish("地形パスの道幅とレイヤー")


func open_terrain_form() -> bool:
	var opener := find_button(ed._height_ui._preview, "幅を決めて地形を塗る")
	if opener:
		await accessible(opener)
		await tap(opener.get_global_rect().get_center())
	form = ed.path_tool.profile_window
	var ready: bool = is_instance_valid(form) and form.visible
	check("道具の設定から幅を開く", ready)
	return ready


func edit_width() -> void:
	await drag_limit("TrackMinimum", 1)
	await drag_limit("TrackMaximum", 8)
	await accessible(form.width_editor.canvas)
	await place_knot("width", Vector2(.28,.12))
	await settle()


func check_stations() -> void:
	for kind: String in ["top","iso"]:
		var x := 9 if kind == "top" else 24
		var expected := (x - 4) / 24.
		await tap(pixel(Vector2i(x,12), kind))
		check(kind + "の地図をクリックした位置が幅曲線の測点になる", absf(form.tracks_panel.station - expected) < .04)
