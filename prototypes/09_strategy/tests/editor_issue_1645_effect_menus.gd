extends "res://tests/editor_issue_1645_band_menu.gd"

const Order := preload("res://scripts/strategy/cutscene_menu_order.gd")
const FILTER := "オブジェクトにフィルタ効果を追加"


func _tree(menu: PopupMenu) -> Array:
	var result := []
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		var label := menu.get_item_text(i)
		if child:
			result.append([label, _tree(child)])
		else:
			result.append(label)
	return result


func _expand(menu: PopupMenu, label: String) -> PopupMenu:
	menu.set_focused_item(_index(menu, label))
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	root.push_input(key, true)
	key = key.duplicate()
	key.pressed = false
	root.push_input(key, true)
	await create_timer(0.32).timeout
	await _settle()
	var child := _sub(menu, label)
	_check(child.visible, label + " を右キーで開く")
	return child


func _verify(board: Control, expected: Array) -> void:
	var panel: Control = board._inspector
	for key in ["effects", "title"]:
		if key == "effects":
			panel.effects.pressed.emit()
		else:
			panel._popup(key)
		await _settle()
		var popup := board.find_child("StoryInspectorMenu", true, false) as PopupMenu
		_check(popup != null and popup.visible, key + " 表示")
		if popup:
			var menu := popup if key == "effects" else _sub(popup, "フィルタ効果を追加")
			_check(_tree(menu) == expected, key + " と帯の項目が一致")
			popup.hide()
			await _settle()


func _run() -> void:
	var previous := Order.prefix
	Order.prefix = "user://effect_menu_%d_" % Time.get_ticks_usec()
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var audio := [["音声効果", ["音量フェード", "モノラル化", "音量調整",
		# 実機に無い自前の音の効果（#1389、作者の決定）。
		"エコー", "残響", "音の高さ"]]]
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		board.edit_shot({"duration": 6.0, "layer_order": "free", "tracks": [
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":4.0,"properties":{"text":"渡し場"}},
			{"id":"b","kind":"audio","name":"波の音","source":"","properties":{},"layer":2,"start":0.0,"end":4.0}]})
		board.select_track(0)
		await _settle()
		var before := board.shot.duplicate(true)
		var popup := await _open(board, 1)
		popup.position = Vector2i(120, 20)
		var effects := await _expand(popup, FILTER)
		_check(board.selected == 0 and _tree(effects) == audio, "未選択の音声を右クリック")
		if effects.item_count == 1:
			await _expand(effects, "音声効果")
			if path:
				root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		popup.hide()
		await _settle()
		board.select_track(1)
		await _settle()
		await _verify(board, audio)
		board.select_track(0)
		await _settle()
		popup = await _open(board, 0)
		var visual := _tree(_sub(popup, FILTER))
		_check(visual.size() == 15 and visual[0][0] == "色調整", "画像用の分類に戻る")
		popup.hide()
		await _settle()
		await _verify(board, visual)
		_check(board.shot == before, "開閉しても内容不変")
	var dialog := Order.open(board, "object")
	await _settle()
	for row in dialog.rows.get_children():
		match row.get_child(1).text:
			"音量調整":
				row.get_child(2).text = "会話\\声"
				dialog.rows.move_child(row, 0)
			"モノラル化":
				row.get_child(0).button_pressed = false
	dialog.confirmed.emit()
	await _settle()
	board.select_track(1)
	await _settle()
	var expected := [["会話",[["声",["音量調整"]]]],["音声効果",["音量フェード","エコー","残響","音の高さ"]]]
	var custom := await _open(board, 1)
	_check(_tree(_sub(custom, FILTER)) == expected, "表示順・二階層・非表示を反映")
	custom.hide()
	await _settle()
	await _verify(board, expected)
	for hidden in [true, false]:
		dialog = Order.open(board, "object")
		await _settle()
		for row in dialog.rows.get_children():
			if row.get_child(1).text in ["音量フェード", "音量調整", "エコー", "残響", "音の高さ"]:
				row.get_child(0).button_pressed = not hidden
		dialog.confirmed.emit()
		await _settle()
		_check(board._inspector.effects.disabled == hidden, "選択中に＋の有効状態を更新")
		custom = await _open(board, 1)
		_check(_disabled(custom, FILTER) == hidden, "帯メニューの全非表示と復帰")
		custom.hide()
		await _settle()
	board.free()
	Order.prefix = previous
	print("フィルタ効果メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
