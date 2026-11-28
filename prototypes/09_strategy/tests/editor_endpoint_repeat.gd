# 坂・段々・形のドラッグを窓外まで続け、始めた画面で確定できるか確かめる。
# 地図の履歴と文字入力の履歴は、実際の押下・キーリピート・解放を通して区別する。
extends "res://tests/editor_number_slider.gd"

const START_CELL := Vector2i(15, 10)
const RETURN_CELL := Vector2i(22, 10)
const EDGE_CELL := Vector2i(31, 10)


func _initialize() -> void:
	await launch()
	var data: Dictionary = ed.BattleMap.blank_dict(32, 24)
	for y in 24: data.height[y] = "00".repeat(32)
	ed.replace_map(data, false)
	for layout in ["真上", "斜め", "左", "右"]:
		ed.split_view.set_enabled(layout in ["左", "右"])
		ed.set_view_mode("top" if layout in ["真上", "左"] else "iso")
		for id in ["ramp", "terrace", "shape"]:
			ed._height_ui.select_tool(id)
			ed.set_bottom_panel(null)
			ed.look_at_cell(Vector2(START_CELL) + Vector2.ONE * .5)
			await settle()
			if id == "shape":
				var tool = ed.tools[ed.tool_i]
				tool.kind = "sweep"
				tool.radius = 1
				tool.height = 40
			else:
				ed.tools[ed.tool_i].end_h = 40
			await endpoint_stroke(layout + " " + id, false)
			await endpoint_stroke(layout + " " + id, true)
	await history_repeat()
	await finish("画面外の終点と履歴の長押し")


# 地図の外側も同じ座標系で表し、表示枠・ウィンドウの境を確実に越える。
func point_on_plane(c: Vector2i) -> Vector2:
	var point := Vector2(c) + Vector2.ONE * .5
	if ed.split_view.enabled:
		var pane = ed.split_view.pane(ed.split_view.active)
		return pane.global_position + pane.project(point, 0)
	return ed.get_canvas_transform() * ed.to_screen(point.x, point.y, 0)


# 外で離す場合と、ボタンを押したまま戻って離す場合で、確定した終点を区別する。
func endpoint_stroke(title: String, reenter: bool) -> void:
	var start_px := point_on_plane(START_CELL)
	var outside := point_on_plane(Vector2i(4096, START_CELL.y))
	var ending := RETURN_CELL if reenter else EDGE_CELL
	var count: int = ed.history.undo_count()
	var initial_view: String = ed.view_mode
	var before: PackedInt32Array = ed.map.heights.duplicate()
	await motion(start_px, root.get_mouse_position())
	mouse(start_px, true)
	var previous := start_px
	if ed.split_view.enabled:
		var other: Rect2 = ed.split_view.area("iso" if initial_view == "top" else "top")
		previous = other.get_center()
		drag_event(start_px, previous)
		check(title + " 他方の画面の上でも元の投影を保持", ed._painting and ed.split_view.active == initial_view)
	drag_event(previous, outside)
	var preview_ok: bool = not root.get_visible_rect().has_point(outside) and ed._painting and ed._hover == EDGE_CELL and ed.view_mode == initial_view
	check(title + " 窓外でも始めた画面の端に下見", preview_ok)
	if not preview_ok:
		print("窓外位置 ", outside, " 投影 ", initial_view, " → ", ed.view_mode, " 一筆中 ", ed._painting, " 予告 ", ed._hover, " 座標を再計算 ", ed._selection_drag_cell(outside))
	var release_px := outside
	if reenter:
		release_px = point_on_plane(RETURN_CELL)
		drag_event(outside, release_px)
		check(title + " 戻ると下見も戻る", ed._painting and ed._hover == RETURN_CELL)
	mouse(release_px, false)
	await settle()
	check(title + (" 戻って確定" if reenter else " 窓外で確定"), not ed._painting and ed.map.h_at(ending) == 40 and ed.history.undo_count() == count + 1)
	if reenter:
		check(title + " 通過した端に塗り残しがない", ed.map.h_at(EDGE_CELL) == before[ed.map.idx(EDGE_CELL)])
	ed.undo()
	# 斜め画面の中心は地面の高さを使うため、復元後の投影更新を待つ。
	await settle()
	check(title + " 一度の取り消しで復元", ed.map.heights == before)


# OSから届く初回の押下と、その後のリピートを一つずつ送る。
func history_event(code: Key, down: bool, repeated := false, shifted := false) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.physical_keycode = code
	input.ctrl_pressed = true
	input.shift_pressed = shifted
	input.pressed = down
	input.echo = repeated
	root.push_input(input, true)


# 各リピートが一件進み、文字を編集中は地図の履歴が保持されることを確かめる。
func history_repeat() -> void:
	ed.split_view.set_enabled(false)
	ed._height_ui.select_tool("brush")
	var cell := Vector2i(3, 3)
	for level in [10, 20, 30]:
		ed.begin_edit()
		ed.set_cell(cell, "", level, -1)
		ed.end_edit()
	for code in [KEY_Z, KEY_Y]:
		for step in 3:
			history_event(code, true, step > 0)
			var height: int = [20, 10, 0][step] if code == KEY_Z else [10, 20, 30][step]
			check("長押し %s の%d回目" % [OS.get_keycode_string(code), step + 1], ed.map.h_at(cell) == height)
		history_event(code, false)
	# 前後の履歴を一件以上残して、取り消し・やり直しのどちらの横取りも検出する。
	ed.undo()
	var count: int = ed.history.undo_count()
	for field in [LineEdit.new(), TextEdit.new()]:
		ed._ui.add_child(field)
		field.grab_focus()
		for code in [KEY_Z, KEY_Y]:
			history_event(code, true)
			history_event(code, true, true)
			history_event(code, false)
			check("%s の入力中は地図の履歴を保持" % field.get_class(), field.has_focus() and ed.history.undo_count() == count and ed.map.h_at(cell) == 20)
		field.release_focus()
		field.queue_free()
	await settle()
