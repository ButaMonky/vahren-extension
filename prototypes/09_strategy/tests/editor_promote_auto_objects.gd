# 自動の物を二画面で選び、そのまま手置きの性質を変えて保存する。
extends "res://tests/editor_split_overlays.gd"

const TREE_A := Vector2i(14, 11)
const TREE_B := Vector2i(17, 12)
const TREE_OUTSIDE := Vector2i(20, 14)
const MANUAL := Vector2i(12, 10)


func _initialize() -> void:
	await launch()
	await _run_work()
	await finish("自動の物を選んで手で置いた物にする")


func _run_work() -> void:
	ed.map.terrain_defs.forest.auto_objects = {"types":[{"id":"scenery_tree_round","weight":1}],
		"density":1.0,"seed":17,"edge_distance":0}
	ed.map.refresh_auto_objects()
	for c in [TREE_A, TREE_B, TREE_OUTSIDE]: _terrain(c, "forest")
	ed.begin_edit()
	var placed: bool = ed.place_object("tree_round", MANUAL)
	ed.end_edit("試験の手置き")
	var first: Dictionary = _automatic(TREE_A).duplicate(true)
	var second: Dictionary = _automatic(TREE_B).duplicate(true)
	var outside: Dictionary = _automatic(TREE_OUTSIDE).duplicate(true)
	check("自動配置の三本と手置きの一本を用意", placed and not first.is_empty() and not second.is_empty() and not outside.is_empty())
	if first.is_empty() or second.is_empty() or outside.is_empty(): return
	ed.set_mode("object")
	ed.split_view.set_enabled(true)
	ed.split_view.look_at(Vector2(16, 12))
	await settle()
	var entry := ed.find_child("ObjectSelectToggle", true, false) as Button
	entry.pressed.emit()
	await settle()
	var tool = ed.tools[ed.tool_i]
	await _point(pixel(MANUAL, "top"))
	check("通常の物を選ぶ道具で手置きの木は従来どおり選べる", tool.object_selection.selected == [0])
	var only := ed.find_child("ObjectSelectFilter", true, false) as OptionButton
	var auto_index := -1
	for i in only.item_count:
		if only.get_item_text(i) == "自動の物": auto_index = i
	var promote := ed.find_child("ObjectPromoteAutomatic", true, false) as Button
	check("選ぶ対象に「自動の物」と確定ボタンがある", auto_index >= 0 and promote != null)
	if auto_index < 0 or promote == null: return
	only.select(auto_index)
	only.item_selected.emit(auto_index)
	await settle()
	check("まだ選んでいないと確定できない", promote.disabled)
	var visibility := ed.find_child("ShowAutoObjects", true, false) as CheckButton
	visibility.button_pressed = false
	await _point(pixel(TREE_A, "top"))
	check("非表示の自動配置は拾わず、元の木も消さない", tool.object_selection.selected.is_empty()
		and promote.disabled and _automatic(TREE_A) == first)
	visibility.button_pressed = true
	await _point(pixel(MANUAL, "top"))
	check("自動に絞っている間は手置きの木を選ばない", tool.object_selection.selected.is_empty() and promote.disabled)
	var before: Dictionary = ed.map.to_dict()
	var undo_before: int = ed.history.undo_count()
	await _point(pixel(TREE_A, "top"))
	check("真上で自動の木を一つ選べる", tool.object_selection.selected == [ed.map.idx(TREE_A)] and not promote.disabled)
	var rect := _footprint(TREE_B, "iso").grow(1.0)
	await _drag(rect.end, rect.position, true)
	var expected := [ed.map.idx(TREE_A), ed.map.idx(TREE_B)]
	check("斜めの枠とShiftで二本目を足し、範囲外は選ばない", tool.object_selection.selected == expected)
	check("自動物の選択だけでは地図も履歴も変わらない", ed.map.to_dict() == before and ed.history.undo_count() == undo_before)
	var capture := OS.get_environment("VAHREN_AUTO_PROMOTE_PNG")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check("両方の選択を有画面で記録", root.get_texture().get_image().save_png(capture) == OK)
	promote.pressed.emit()
	await settle()
	check("確定は履歴一回で、範囲外の自動配置を保つ", ed.history.undo_count() == undo_before + 1
		and _automatic(TREE_A).is_empty() and _automatic(TREE_B).is_empty() and _automatic(TREE_OUTSIDE) == outside)
	check("位置、ずれ、大きさ、向きを保って二本を手置きにする", _same_appearance(TREE_A, first) and _same_appearance(TREE_B, second))
	check("通常の選択に戻り二本とも性質の欄に入る", only.selected == 0 and tool.object_selection.selected == [1, 2])
	ed.undo()
	await settle()
	check("元に戻す一回で二本とも自動配置に戻る", ed.map.to_dict() == before and _automatic(TREE_A) == first and _automatic(TREE_B) == second)
	ed.redo()
	await settle()
	check("やり直す一回で二本ともまた手置きになる", _same_appearance(TREE_A, first) and _same_appearance(TREE_B, second))
	await _point(pixel(TREE_A, "top"))
	var flip := ed.find_child("InspectorFlip", true, false) as Button
	var scale := ed.find_child("Inspector大きさ", true, false) as Range
	check("確定後の木は通常の裏返しと倍率を使える", flip != null and scale != null)
	if flip == null or scale == null: return
	flip.pressed.emit()
	await settle()
	scale = ed.find_child("Inspector大きさ", true, false) as Range
	check("裏返した後もその木を選んだまま倍率を変えられる", scale != null)
	if scale == null: return
	scale.value = 1.75
	await settle()
	check("選んだ一本だけが裏返り、大きさが変わる", _changed(TREE_A) and _same_appearance(TREE_B, second))
	_terrain(TREE_A, "sand")
	_terrain(TREE_B, "sand")
	_terrain(TREE_OUTSIDE, "sand")
	check("同じ地形を塗り直すと自動の一本だけが消える", _changed(TREE_A)
		and _same_appearance(TREE_B, second) and _automatic(TREE_OUTSIDE).is_empty())
	var path: String = temp_dir.path_join("自動から手置き.json")
	ed._save(path)
	check("手置きにした地図を保存する", FileAccess.file_exists(path))
	ed._open_path(path)
	await settle()
	check("開き直しても手置きの位置・裏返し・大きさと除外印を維持する", _changed(TREE_A)
		and _same_appearance(TREE_B, second) and ed.map.auto_exclusions.has(ed.map.idx(TREE_A))
		and ed.map.auto_exclusions.has(ed.map.idx(TREE_B)))


func _terrain(cell: Vector2i, id: String) -> void:
	ed.begin_edit()
	ed.set_cell(cell, id, -1, -1)
	ed.end_edit("試験の地形")


func _automatic(cell: Vector2i) -> Dictionary:
	return ed.map.auto_object_at(ed.map.idx(cell))


func _same_appearance(cell: Vector2i, original: Dictionary) -> bool:
	var k: int = ed._object_at(cell)
	if k < 0: return false
	var ob: Dictionary = ed.map.objects[k]
	return ob.id == original.id and is_equal_approx(ob.dx, original.dx) and is_equal_approx(ob.dy, original.dy) 		and is_equal_approx(ob.get("scale", 1.0), original.scale) and is_equal_approx(ob.get("angle", 0.0), original.angle)


func _changed(cell: Vector2i) -> bool:
	var k: int = ed._object_at(cell)
	if k < 0: return false
	var ob: Dictionary = ed.map.objects[k]
	return ob.id == "scenery_tree_round" and ob.get("flip", false) and is_equal_approx(ob.get("scale", 1.0), 1.75)


func _footprint(cell: Vector2i, side: String) -> Rect2:
	var pane = ed.split_view.pane(side)
	var first: Vector2 = pane.global_position + pane.project_ground(Vector2(cell))
	var box := Rect2(first, Vector2.ZERO)
	for offset in [Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		box = box.expand(pane.global_position + pane.project_ground(Vector2(cell) + offset))
	return box


# 物理ポインターを移動せず、組み込みの地図入力を使う。
func _point(at: Vector2) -> void:
	await _drag(at, at)


func _drag(a: Vector2, b: Vector2, add := false) -> void:
	var move := InputEventMouseMotion.new()
	move.position = a
	move.global_position = a
	root.push_input(move, true)
	await settle()
	mouse(a, true, false, add)
	if a != b:
		move = InputEventMouseMotion.new()
		move.position = b
		move.global_position = b
		move.relative = b - a
		move.shift_pressed = add
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move, true)
	mouse(b, false, false, add)
	await settle()