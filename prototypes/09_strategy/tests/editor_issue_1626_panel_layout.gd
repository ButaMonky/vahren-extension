# カットシーンの三つのパネルを実画面で動かし、領域の位置と境界の操作を調べる。
# 配置を変えても選択中の字幕、台本、取り消し履歴が変わらないことを確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var _passed := 0
var _failed := 0
var _preview: Control
var _timeline: Control
var _inspector: Control


# ルートの準備後に実際の編集画面を開く。
func _initialize() -> void:
	_run.call_deferred()


# 一つの字幕を追加して、空の履歴では検出できない初期化も調べる。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = resolution
		await _settle()
		print("配置確認 %s" % resolution)
		_check(root.size == resolution, "指定した解像度で表示する")
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
		await _exercise(board)
		board.free()
		await process_frame
	print("ウィンドウ配置　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 容器の組み替え後に子の位置と画面描画が揃うまで待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 移動前に取得したパネル自体が配置変更後も表示されているかを調べる。
func _exercise(board: Board) -> void:
	_preview = board.find_child("StoryPanelPreview", true, false) as Control
	_timeline = board.find_child("StoryPanelTimeline", true, false) as Control
	_inspector = board.find_child("StoryPanelInspector", true, false) as Control
	var columns := board.find_child("StoryColumnSplit", true, false) as HSplitContainer
	var rows := board.find_child("StoryTimelineSplit", true, false) as VSplitContainer
	if not _check(_preview != null and _timeline != null and _inspector != null
			and columns != null and rows != null, "三つのパネルと縦横の境界がある"):
		return
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	_check(board.selected == 0 and original.tracks.size() == 1 and history.position == 1,
		"追加した字幕一つが選択され、履歴に残る")
	_check(_side_column(false), "左の下見の下に時間軸が並び、右の設定は全高を使う")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty() and root.size == Vector2i(1920, 1080):
		_check(root.get_texture().get_image().save_png(capture) == OK, "初期配置の画面を保存する")
	await _open_menu(board)
	var width := _inspector.size.x
	await _drag(columns, Vector2(-70, 0))
	_check(_inspector.size.x > width + 20 and _side_column(false), "左右の境界で設定を広げる")
	var height := _timeline.size.y
	await _drag(rows, Vector2(0, -60))
	_check(_timeline.size.y > height + 20 and _side_column(false), "上下の境界で時間軸を広げる")
	board.channel = "opacity"
	board._open_band_menu(0)
	var band := board.find_child("StoryBandMenu", true, false) as PopupMenu
	_check(board.channel == "opacity" and band != null and band.find_child("StoryWindowPlacement", true, false) == null,
		"帯のメニューは配置を含まず、選択中の項目を変えない")
	if band:
		band.hide()
	await _settle()
	board.shot.tracks[0].locked = true
	board._open_band_menu(0)
	var locked_menu := board.find_child("StoryBandMenu", true, false) as PopupMenu
	var placement_present := false
	var delete_disabled := false
	if locked_menu:
		for i in locked_menu.item_count:
			if locked_menu.get_item_text(i) == "ウィンドウ配置":
				placement_present = true
			if locked_menu.get_item_text(i) == "削除":
				delete_disabled = locked_menu.is_item_disabled(i)
	_check(not placement_present and delete_disabled, "鍵付き帯では配置なし、削除は無効")
	if locked_menu:
		locked_menu.hide()
	await _settle()
	board._panel_layout.open_menu("timeline")
	await _settle()
	var timeline_menu := board.find_child("StoryPanelMenu", true, false) as PopupMenu
	_check(timeline_menu != null and timeline_menu.visible and not timeline_menu.is_item_disabled(0)
		and timeline_menu.get_item_submenu_node(0) != null and timeline_menu.get_item_text(0) == "ウィンドウ配置"
		and board.shot.tracks[0].locked and board.channel == "opacity", "施錠と選択を維持してパネルから配置を開ける")
	if timeline_menu:
		timeline_menu.hide()
	board.shot.tracks[0].erase("locked")
	await _settle()
	board._panel_layout.open_menu("inspector")
	var placement := board.find_child("StoryWindowPlacement", true, false) as PopupMenu
	if _check(placement != null and placement.is_item_checked(1), "設定の所属先は右側"):
		placement.id_pressed.emit(0)
		placement.get_parent().hide()
	await _settle()
	_check(_side_column(true), "設定を左列へ移しても全高を使う")
	board._panel_layout.move_panel("inspector", 2)
	await _settle()
	_check(_visible_panels() and _beside(_preview, _inspector),
		"上側エリアは実機と同じく下見の右に設定が並ぶ")
	_check(board.selected == 0 and board.shot == original and board.get_edit_history() == history,
		"設定の移動後も字幕の選択と台本と履歴が残る")
	board._panel_layout.reorder_panel("inspector", 0)
	await _settle()
	_check(_visible_panels() and _beside(_inspector, _preview),
		"上の領域の先頭へ設定を移すと下見と順序が入れ替わる")
	var area := board.find_child("StoryArea2", true, false) as HSplitContainer
	if _check(area != null, "同じ上側エリアの二枚の間に境界がある"):
		await _drag(area, Vector2(-_inspector.size.x - 16.0, 0))
		_check(_visible_panels() and _beside(_preview, _inspector),
			"境界を設定の左端より外まで引くと順序が戻る")
	board._panel_layout.move_panel("inspector", 4)
	await _settle()
	_check(_visible_panels() and _above(_preview, _inspector) and _above(_inspector, _timeline),
		"中央の領域では下見と時間軸の間に設定が並ぶ")
	board._panel_layout.move_panel("inspector", 1)
	await _settle()
	_check(_side_column(false), "設定を右列へ戻せる")
	_check(board.selected == 0 and board.shot == original and board.get_edit_history() == history,
		"並べ替えて戻しても字幕の選択と台本と履歴が残る")
	_check(board.undo_edit() and board.shot.tracks.is_empty(), "一度の取り消しで字幕が消える")
	_check(board.redo_edit() and board.shot == original, "一度のやり直しで台本を復元できる")


# 表示領域からはみ出したり、隠れたりしたパネルを合格にしない。
func _visible_panels() -> bool:
	for panel: Control in [_preview, _timeline, _inspector]:
		if not panel.is_visible_in_tree() or not panel.get_global_rect().has_area():
			return false
		if not root.get_visible_rect().grow(1.0).encloses(panel.get_global_rect()):
			return false
	return true


# 同じ幅の上下二段で重ならないことを確認する。
func _above(upper: Control, lower: Control) -> bool:
	var a := upper.get_global_rect()
	var b := lower.get_global_rect()
	return a.end.y <= b.position.y and absf(a.position.x - b.position.x) <= 1.0 and absf(a.end.x - b.end.x) <= 1.0


# 設定の上下端は下見の上端、時間軸の下端に一致する。
func _side_column(on_left: bool) -> bool:
	var settings := _inspector.get_global_rect()
	var stage := _preview.get_global_rect()
	var line := _timeline.get_global_rect()
	var apart := settings.end.x <= stage.position.x if on_left else stage.end.x <= settings.position.x
	return _visible_panels() and apart and _above(_preview, _timeline) \
		and absf(settings.position.y - stage.position.y) <= 1.0 and absf(settings.end.y - line.end.y) <= 1.0


# 下見で実際に右クリックし、配置の子メニューを探す。
func _open_menu(board: Board) -> void:
	var point := _preview.get_global_transform_with_canvas() * (_preview.size * 0.25)
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	root.push_input(hover, true)
	_button(point, MOUSE_BUTTON_RIGHT, true)
	_button(point, MOUSE_BUTTON_RIGHT, false)
	await _settle()
	var popup := board.find_child("StoryPanelMenu", true, false) as PopupMenu
	var found := false
	if popup != null and popup.visible:
		for index in popup.item_count:
			if popup.get_item_text(index) == "ウィンドウ配置":
				found = popup.get_item_submenu_node(index) != null
		popup.hide()
	_check(found, "下見の右クリックでウィンドウ配置の子メニューが出る")
	await _settle()


# 境界のつまみの中心で左ボタンを押し、移動して離す。
func _drag(split: SplitContainer, delta: Vector2) -> void:
	var handle: Control = split.get_drag_area_controls()[0]
	var start := handle.get_global_transform_with_canvas() * (handle.size * 0.5)
	_button(start, MOUSE_BUTTON_LEFT, true)
	var motion := InputEventMouseMotion.new()
	motion.position = start + delta
	motion.global_position = motion.position
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	await process_frame
	_button(start + delta, MOUSE_BUTTON_LEFT, false)
	await _settle()


# 個々の部品に直接渡さず画面全体にボタン入力を送る。
func _button(point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.global_position = point
	event.pressed = pressed
	root.push_input(event, true)


# 失敗した条件を示し、残りの検査も続ける。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)
	return ok

# 上側エリア内では左右に並び、レイヤー編集はその下を使う。
func _beside(left: Control, right: Control) -> bool:
	var a := left.get_global_rect()
	var b := right.get_global_rect()
	return a.end.x <= b.position.x and is_equal_approx(a.position.y, b.position.y) \
		and is_equal_approx(a.end.y, b.end.y) and a.end.y <= _timeline.get_global_rect().position.y
