# 色設定の見出しから対象を切り替え、値と履歴を検査する。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.seek(0.4)
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(board._inspector.size.x) - 316
	await _settle()
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _click(board._property_rows.color.input.get_global_rect().get_center())
		var panel := board._color_panel
		var selector := panel.targets
		var menu := selector.get_popup()
		await _click(selector.get_global_rect().get_center())
		_check(menu.visible and menu.item_count == 3, "見出しに3色")
		_check(menu.is_item_checked(0) and menu.get_item_text(0) == "文字の色", "文字の色を選択中")
		_check(menu.get_item_text(1) == "縁取りの色" and menu.get_item_text(2).begins_with("名前の板"), "設定欄の並び")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _pick_color(menu, 1)
		_check(board.channel == "outline_color" and panel.picker.color == Color.BLACK, "縁取りに切替")
		_check(board.shot == before, "切替だけでは作品を変更しない")
		panel.picker.color_changed.emit(Color.RED)
		await _settle()
		var props: Dictionary = board._current().properties
		_check(props.outline_color == "#ff0000ff" and props.get("color", "#ffffffff") == "#ffffffff", "縁だけを変更")
		await _click(selector.get_global_rect().get_center())
		_check(menu.is_item_checked(1), "選択マークが移る")
		await _pick_color(menu, 2)
		_check(panel.source.name == "TextNamePlate", "専用の色欄へ切替")
		_check(board.undo_edit() and board.shot == before, "変更を1回で戻す")
		await _settle()
	var shot := before.duplicate(true)
	shot.tracks[0].keys = {"color": [[0.0, "#000000ff"], [1.0, "#ffffffff"]]}
	board.edit_shot(shot)
	board.select_track(0)
	board.seek(0.5)
	await _settle()
	var panel := board._color_panel
	await _click(panel.targets.get_global_rect().get_center())
	await _pick_color(panel.targets.get_popup(), 0)
	_check(panel.source == null, "キー間で誤接続しない")
	board.seek(1.0)
	await _click(panel.targets.get_global_rect().get_center())
	await _pick_color(panel.targets.get_popup(), 0)
	_check(panel.source.name == "StoryTextKey_color" and panel.title.text.contains("文字の色"), "キー上で色名を表示")
	await _click(panel.targets.get_global_rect().get_center())
	board.select_track(-1)
	await _settle()
	_check(panel.targets.disabled and not panel.targets.get_popup().visible and panel.source == null, "解除時に候補を破棄")
	board.free()
	print("色対象 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _pick_color(menu: PopupMenu, index: int) -> void:
	await create_timer(0.22).timeout
	var point := Vector2(menu.position) + Vector2(72, (index + 0.5) * menu.size.y / menu.item_count)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = Vector2(2, 5)
	root.push_input(motion, true)
	await process_frame
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
		await process_frame
	await _settle()
	_check(not menu.visible, "候補をクリックすると閉じる")
