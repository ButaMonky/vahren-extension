# 「データ」の警告行から一画面と二画面を移動し、物の選択と座標のない行も確かめる。
extends "res://tests/editor_split_overlays.gd"

const HILL := Vector2i(31, 23)
const TREES := Vector2i(44, 24)
const ORIGIN := Vector2(11.5, 12.5)


func _initialize() -> void:
	root.gui_embed_subwindows = true
	await launch()
	ed.replace_map(ed.BattleMap.blank_dict(62, 42), false)
	ed.begin_edit()
	for y in range(HILL.y, HILL.y + 3):
		for x in range(HILL.x, HILL.x + 3):
			ed.set_cell(Vector2i(x, y), "", 40, -1)
	ed.end_edit()
	ed.map.deploy = [
		{"name": "攻め", "role": "attack", "dir": "west", "team": -1, "rect": Rect2i(2, 3, 4, 4)},
		{"name": "守り", "role": "defend", "team": -1, "rect": Rect2i(8, 3, 4, 4)},
	]
	for index in 2:
		ed.map.objects.append(ed.make_object("tree_round", TREES, -1, 0))
	ed.map.rebuild_objects()
	ed.open_data_window(0)
	await settle()
	var run := _button_for("地図を検査する")
	if check_result(run != null, "データの「この地図」から地図検査を開く"):
		_click_row(run)
		await settle()
		await _check_places()
	await finish("地図検査の案内")


# 一画面と二画面の条件を入れ替え、毎回同じ警告行を実際に押す。
func _check_places() -> void:
	var panel = ed._map_panel
	var hill: Dictionary = _result(panel.results, "island")
	var overlap: Dictionary = _result(panel.results, "object_overlap")
	if not check_result(not hill.is_empty() and not overlap.is_empty(),
			"座標のある高台と、物が重なっている警告を検査で見つける"):
		return
	var hill_button := _button_for(String(hill.message))
	var object_button := _button_for(String(overlap.message))
	if not check_result(hill_button != null and object_button != null, "両方の警告行を表示する"):
		return
	var target := Vector2(hill.cells[0]) + Vector2(0.5, 0.5)
	for kind: String in ["top", "iso"]:
		ed.set_view_mode(kind)
		ed.look_at_cell(ORIGIN)
		await settle()
		await _click_warning(String(hill.message))
		await settle()
		var height: float = ed.view.renderer.ground_at(target.x, target.y)
		var position: Vector2 = ed.to_screen(target.x, target.y, height)
		check("一画面の%sで高台の警告位置へ移動" % kind, ed.camera.position.distance_to(position) < 0.5)
	var split = ed.split_view
	split.set_enabled(true)
	for linked in [true, false]:
		split.set_linked(linked)
		for kind: String in ["top", "iso"]:
			split.activate_kind("top" if kind == "iso" else "iso")
			ed.look_at_cell(ORIGIN + Vector2(7, 2))
			split.activate_kind(kind)
			ed.look_at_cell(ORIGIN)
			await settle()
			var saved: Dictionary = split.snapshot()
			await _click_warning(String(hill.message))
			await settle()
			check("%sから連動%sで押して両方に高台を示す" % [kind, linked], _both_at(target))
			var now: Dictionary = split.snapshot()
			check("%sから連動%sで押して連動・選択中の画面・ズームを保持" % [kind, linked],
				now.linked == saved.linked and now.active == saved.active and now.zooms == saved.zooms)
	await _click_warning(String(overlap.message))
	await settle()
	var object_target := Vector2(overlap.cells[0]) + Vector2(0.5, 0.5)
	var tool = ed.tools[ed.tool_i]
	check("物の警告は両画面に場所を示し、当てはまる二つの物を選ぶ",
		_both_at(object_target) and ed.mode == "object" and tool.object_selection.selected.size() == 2)
	check("移動した地図をデータ窓で隠さない", not ed.data_window.visible)
	var capture := OS.get_environment("VAHREN_MAP_CHECK_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	ed.map.deploy.clear()
	ed.open_data_window(0)
	await settle()
	_click_row(_button_for("地図を検査する"))
	await settle()
	var no_deploy: Dictionary = _result(panel.results, "no_deploy")
	if not check_result(not no_deploy.is_empty(), "座標のない配置区域の警告を検査で見つける"):
		return
	var warning := _button_for(String(no_deploy.message))
	if not check_result(warning != null, "座標のない警告も一覧に表示する"):
		return
	var before: Dictionary = split.snapshot()
	check("座標のない行は位置なしと分かり、ボタンが無効", warning.disabled and warning.text.contains("位置なし"))
	_click_row(warning)
	await settle()
	check("無効の警告をクリックしても、画面と物の選択を変えない",
		ed.data_window.visible and split.snapshot().centers == before.centers and tool.object_selection.selected.size() == 2)


# 別の投影でも同じマスにあり、表示枠のほぼ中央に来ていることを確認する。
func _both_at(cell: Vector2) -> bool:
	for kind: String in ["top", "iso"]:
		var pane = ed.split_view.pane(kind)
		var position: Vector2 = pane.project_ground(cell)
		if ed.split_view.center(kind).distance_to(cell) >= 0.1 or position.distance_to(pane.size * 0.5) >= 2.0:
			return false
	return true


# 検査結果の種類を選ぶ。警告の文言が変わっても同じ地図条件を使える。
func _result(results: Array, kind: String) -> Dictionary:
	for result: Dictionary in results:
		if result.kind == kind:
			return result
	return {}


# 検査を更新したとき、古い行を選ばないよう除く。
func _button_for(caption: String) -> Button:
	for button: Button in ed.data_window.find_children("*", "Button", true, false):
		if not button.is_queued_for_deletion() and button.is_visible_in_tree() and button.text.contains(caption):
			return button
	return null


# 位置を示した後に再び開き、前の検査結果から次の場所を押せる。
func _click_warning(caption: String) -> void:
	if not ed.data_window.visible:
		ed.open_data_window(0)
		await settle()
	var warning := _button_for(caption)
	if warning != null:
		_click_row(warning)


# 埋め込まれたデータ窓の画面位置へマウスの押下と解放を送る。
func _click_row(button: Button) -> void:
	var center := Vector2(ed.data_window.position) + button.get_global_rect().get_center()
	var hover := InputEventMouseMotion.new()
	hover.position = center
	hover.global_position = center
	root.push_input(hover, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = center
		click.global_position = center
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)


# 確認結果を共通の集計へ渡し、必須の部品が無ければその場で呼び出しを終える。
func check_result(value: bool, label: String) -> bool:
	check(label, value)
	return value
