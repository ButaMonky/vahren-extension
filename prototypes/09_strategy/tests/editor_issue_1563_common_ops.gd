# #1563 「共通操作の設定」：中ボタン・Alt+左クリックを右クリックとして扱う切り替えを確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const CommonOps := preload("res://scripts/strategy/cutscene_common_ops.gd")

const NAMES := {MOUSE_BUTTON_RIGHT: "右クリック", MOUSE_BUTTON_MIDDLE: "中ボタン", MOUSE_BUTTON_LEFT: "Alt+左クリック"}
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for i in 3:
		await process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


# 画面上の見えているメニューを数える。
func _popups(board: Control) -> Array:
	return board.find_children("*", "PopupMenu", true, false).filter(func(menu: PopupMenu) -> bool: return menu.visible)


func _close_popups(board: Control) -> void:
	for menu: PopupMenu in _popups(board):
		menu.hide()
	await _settle()


func _mouse(point: Vector2, button: MouseButton, pressed: bool, alt := false, mask := 0) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = pressed
	event.alt_pressed = alt
	event.button_mask = mask
	root.push_input(event, true)


func _move(point: Vector2, mask := 0, alt := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.button_mask = mask
	motion.alt_pressed = alt
	root.push_input(motion, true)


# 押す・(動かす)・離すを順に送る。
func _gesture(start: Vector2, end: Vector2, button: MouseButton, alt := false) -> void:
	var bit := 1 << (button - 1)
	_move(start, 0, alt)
	await process_frame
	_mouse(start, button, true, alt, bit)
	await process_frame
	if end != start:
		_move(start.lerp(end, 0.5), bit, alt)
		_move(end, bit, alt)
		await process_frame
	_mouse(end, button, false, alt, 0)
	await _settle()


func _check_ctrl_click(board: Control, stage: String) -> void:
	var line: Control = board._timeline
	var win := line.get_window()
	var at := line.get_global_rect().position + Vector2(line.LABELS + 50, line.HEADER + line.row_height * 1.5)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.alt_pressed = true
	motion.ctrl_pressed = true
	win.push_input(motion, true)
	await process_frame
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		event.alt_pressed = true
		event.ctrl_pressed = true
		win.push_input(event, true)
	await _settle()
	var menus := _popups(board)
	var selectable := false
	if menus.size() == 1 and menus[0].name == &"StoryAddObjectMenu" and menus[0].get_parent().get_window() == win:
		var popup: PopupMenu = menus[0]
		for i in popup.item_count:
			if popup.get_item_text(i) == "オブジェクト選択":
				selectable = not popup.is_item_disabled(i)
	_check(selectable, stage + "のCtrl＋Alt＋左で空白のオブジェクト選択を使える")
	await _close_popups(board)


# メニューが離す操作を受けた場合でも、新しい押下を前の代用として扱わない。
func _check_new_source_after_popup(board: Control, spot: Vector2) -> void:
	for source: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
		CommonOps.save({CommonOps.WHEEL: true, CommonOps.ALT: true})
		_move(spot)
		await _settle()
		_mouse(spot, source, true, source == MOUSE_BUTTON_LEFT, 1 << (source - 1))
		await _settle()
		var menus := _popups(board)
		_check(menus.size() == 1 and menus[0].name == &"StoryPanelMenu", "%sで下見の時計メニューを開く" % NAMES[source])
		if menus.size() != 1 or menus[0].name != &"StoryPanelMenu":
			await _close_popups(board)
			continue
		var popup: PopupMenu = menus[0]
		var release := InputEventMouseButton.new()
		release.position = Vector2(7, 7)
		release.global_position = release.position
		release.button_index = source
		release.alt_pressed = source == MOUSE_BUTTON_LEFT
		popup.push_input(release, true)
		await _close_popups(board)
		# ポインターを動かさず、Altなし、またはホイール代用を切った設定で押す。
		CommonOps.save({CommonOps.WHEEL: false, CommonOps.ALT: true})
		_mouse(spot, source, true, false, 1 << (source - 1))
		await _settle()
		_check(_popups(board).is_empty(), "%sの新規押下で前回の右クリックを繰り返さない" % NAMES[source])
		await _close_popups(board)
		_mouse(spot, source, false)
		_move(spot)
		await _settle()
	CommonOps.save({CommonOps.WHEEL: true})


func _run() -> void:
	CommonOps.path = "user://test_issue_1563_common_ops_%d.cfg" % Time.get_ticks_usec()
	CommonOps.load_settings()
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	# 設定の保存と読み直し。
	_check(CommonOps.values() == {CommonOps.WHEEL: false, CommonOps.ALT: false}, "既定はどちらも切")
	_check(CommonOps.save({CommonOps.WHEEL: true, CommonOps.ALT: false}), "設定を保存")
	CommonOps.load_settings()
	_check(CommonOps.enabled(CommonOps.WHEEL) and not CommonOps.enabled(CommonOps.ALT), "保存した設定を読み直す")
	CommonOps.save({})
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "name": "A", "layer": 1, "kind": "text", "start": 0.0, "end": 3.0, "properties": {"text": "A", "x": 960.0, "y": 540.0}}]})
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false)
	var converters := bar.get_children(true).filter(func(node: Node) -> bool: return node.get_script() == CommonOps)
	_check(converters.size() == 1 and bar.get_child(3) is MenuButton, "読み替えはメニューの並びを変えずに置く")
	# 設定メニューから開き、チェックして決定。
	var settings: PopupMenu = bar.get_child(3).get_popup()
	var index := settings.get_item_index(41442)
	_check(index >= 0 and settings.get_item_text(index) == "共通操作の設定", "設定メニューに共通操作の設定")
	settings.about_to_popup.emit()
	_check(not settings.is_item_disabled(index), "共通操作の設定を選べる")
	settings.index_pressed.emit(index)
	await _settle()
	var dialog := board.get_node_or_null(^"StoryCommonOpsDialog") as ConfirmationDialog
	_check(dialog != null and dialog.visible and not dialog.wheel.button_pressed and not dialog.alt.button_pressed, "画面を開くと今の設定")
	if dialog == null:
		quit(1)
		return
	dialog.wheel.button_pressed = true
	dialog.get_cancel_button().pressed.emit()
	_check(not CommonOps.enabled(CommonOps.WHEEL), "キャンセルでは保存しない")
	CommonOps.open_dialog(board)
	dialog.wheel.button_pressed = true
	dialog.alt.button_pressed = true
	dialog.get_ok_button().pressed.emit()
	await _settle()
	_check(not dialog.visible and CommonOps.enabled(CommonOps.WHEEL) and CommonOps.enabled(CommonOps.ALT), "決定で両方を保存")
	var spot := board._preview_row.clock.get_global_rect().get_center()
	var line: Control = board._timeline
	var blank := line.get_global_rect().position + Vector2(line.size.x * 0.8, line.HEADER + line.row_height * 2.5)
	# 有効：中ボタンと Alt+左が、右クリックと同じメニューを開く。
	for button: MouseButton in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_LEFT]:
		await _gesture(spot, spot, button, button == MOUSE_BUTTON_LEFT)
		var menus := _popups(board)
		_check(menus.size() == 1 and menus[0].name == &"StoryPanelMenu", "下見の時計で%sがパネルのメニューを開く" % NAMES[button])
		await _close_popups(board)
	var surface := board._preview_stage.get_global_rect().get_center()
	for button: MouseButton in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_LEFT]:
		await _gesture(surface, surface, button, button == MOUSE_BUTTON_LEFT)
		_check(_popups(board).size() == 1, "映像面の%sはメニューを開く" % NAMES[button])
		await _close_popups(board)
	await _gesture(blank, blank, MOUSE_BUTTON_LEFT, true)
	_check(_popups(board).size() == 1, "タイムラインの空き段で Alt+左クリックが追加メニューを開く")
	await _close_popups(board)
	await _check_ctrl_click(board, "統合")
	board._panel_layout._detach("timeline")
	await _settle()
	_check(line.get_window() != root, "タイムラインを別窓へ")
	await _check_ctrl_click(board, "別窓")
	board._panel_layout._integrate("timeline")
	await _settle()
	_check(line.get_window() == root, "タイムラインを元の窓へ戻す")
	await _check_ctrl_click(board, "再統合")
	blank = line.get_global_rect().position + Vector2(line.size.x * 0.8, line.HEADER + line.row_height * 2.5)
	# 例外：レイヤー編集（タイムライン）では中ボタンは右ボタンにならない。右ドラッグのような横移動もしない。
	line._view_start = 0.0
	var scroll_before: float = line._view_start
	var time_before: float = board.time
	var shot_before: Dictionary = board.shot.duplicate(true)
	await _gesture(blank, blank, MOUSE_BUTTON_MIDDLE)
	await _gesture(blank, blank + Vector2(-200, 0), MOUSE_BUTTON_MIDDLE)
	_check(_popups(board).is_empty() and line._view_start == scroll_before and board.time == time_before and board.shot == shot_before,
		"タイムラインの中ボタンは元の動作のまま")
	_check(line._view_drag.origin == Vector2.INF, "タイムラインの中ボタンで右ドラッグを始めない")
	# 例外：カメラの案内図は中ボタンのドラッグで表示を動かす。
	var guide: Control = board._camera_guide
	guide.show()
	guide._base_view = Transform2D.IDENTITY
	await _settle()
	var center := guide.get_global_rect().get_center()
	_move(center)
	await process_frame
	var hovered := root.gui_get_hovered_control()
	_check(hovered == guide or guide.is_ancestor_of(hovered), "カメラの案内図の上にカーソル")
	_mouse(center, MOUSE_BUTTON_MIDDLE, true, false, MOUSE_BUTTON_MASK_MIDDLE)
	await process_frame
	_check(guide._drag == "view", "案内図の中ボタンは表示の移動のまま")
	_mouse(center, MOUSE_BUTTON_MIDDLE, false)
	await _settle()
	_check(_popups(board).is_empty(), "案内図の中ボタンでメニューを開かない")
	guide.hide()
	await _close_popups(board)
	# 無効：中ボタン・Alt+左ではメニューを開かない。
	CommonOps.save({})
	for button: MouseButton in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_LEFT]:
		await _gesture(spot, spot, button, button == MOUSE_BUTTON_LEFT)
		_check(_popups(board).is_empty(), "無効のときは%sでメニューを開かない" % ("中ボタン" if button == MOUSE_BUTTON_MIDDLE else "Alt+左クリック"))
		await _close_popups(board)
	await _gesture(blank, blank, MOUSE_BUTTON_LEFT, true)
	_check(_popups(board).is_empty(), "無効のときはタイムラインの Alt+左クリックでメニューを開かない")
	await _close_popups(board)
	# 片方だけ有効。
	CommonOps.save({CommonOps.WHEEL: true})
	await _gesture(spot, spot, MOUSE_BUTTON_LEFT, true)
	_check(_popups(board).is_empty(), "ホイールだけ有効なら Alt+左は読み替えない")
	await _close_popups(board)
	await _gesture(spot, spot, MOUSE_BUTTON_MIDDLE)
	_check(_popups(board).size() == 1, "ホイールだけ有効でも中ボタンは読み替える")
	await _close_popups(board)
	await _check_new_source_after_popup(board, spot)
	board.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CommonOps.path))
	_check(not FileAccess.file_exists(CommonOps.path), "試験の設定ファイルを消す")
	print("共通操作の設定 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
