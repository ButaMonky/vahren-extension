extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const VERTICAL := "マウスホイールで縦スクロール(レイヤー)"
const PLAYHEAD := "マウスホイールの拡大縮小を現在のフレーム基準にする"


func _open(board: Control) -> PopupMenu:
	board._open_add_menu(2, 1.0)
	await _settle()
	return board.find_child("StoryAddObjectMenu", true, false) as PopupMenu


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := board._timeline
	var scroll := board._timeline_scroll
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		board.edit_shot({"duration": 120.0, "layer_order": "free", "tracks": [
			{"id": "last", "kind": "text", "layer": 2, "start": 3.0, "end": 5.0, "properties": {"text": "霧の渡し場"}},
			{"id": "below", "kind": "text", "layer": 24, "start": 6.0, "end": 10.0, "properties": {"text": "夜明け"}}]})
		await _settle()
		line.set_scale_level(20)
		line.scroll_to_time(0.0)
		scroll.scroll_vertical = 0
		var menu := await _open(board)
		var media := _sub(menu, "メディアオブジェクトを追加")
		var options := _sub(menu, "オプション")
		_check(media.item_count == 14 and options.item_count == 23, "実機の階層")
		_check(_sub(menu, "フィルタオブジェクトを追加").item_count == 11 and _sub(menu, "フィルタ効果を追加").item_count == 17, "フィルタの分類")
		_check(_sub(media, "オブジェクト制御").get_item_text(2) == "カメラ制御", "制御メニュー")
		_check(menu.is_item_disabled(_index(menu, "貼り付け")) and menu.is_item_disabled(_index(menu, "オブジェクト選択")), "空のクリップボードと選択")
		_check(menu.is_item_checked(_index(menu, "音声波形の表示")), "初期波形")
		_check(not options.is_item_checked(_index(options, VERTICAL)) and options.is_item_checked(_index(options, PLAYHEAD)), "初期ホイール設定")
		menu.position = Vector2i(120, 180)
		menu.set_focused_item(0)
		var key := InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.pressed = true
		root.push_input(key, true)
		await create_timer(0.35).timeout
		await _settle()
		_check(media.visible, "方向キーでメディア階層を開く")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_choose(media, "テキスト")
		menu.hide()
		await _settle()
		var added := board._current()
		_check(added.kind == "text" and added.layer == 2 and added.start == 1.0 and added.end == 3.0, "次の帯まで配置")
		var history: int = board.get_edit_history().position
		board._open_add_menu(3, 1.0)
		await _settle()
		menu = board.find_child("StoryAddObjectMenu", true, false)
		options = _sub(menu, "オプション")
		_choose(menu, "音声波形の表示")
		_choose(options, VERTICAL)
		_choose(options, PLAYHEAD)
		menu.hide()
		await _settle()
		var wheel := InputEventMouseButton.new()
		wheel.position = Vector2(496, 80)
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		line._wheel(wheel)
		_check(scroll.scroll_vertical == 32 and line._view_start == 0, "縦送りに切替")
		wheel.alt_pressed = true
		line._wheel(wheel)
		_check(is_equal_approx(line._view_start * 60, 50), "Altで横送り")
		var at: float = line.time_at(496)
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.alt_pressed = false
		wheel.ctrl_pressed = true
		line._wheel(wheel)
		_check(absf(line.pixel(at) - 496) <= 3.0, "ポインター基準に変更")
		menu = await _open(board)
		options = _sub(menu, "オプション")
		_check(not menu.is_item_checked(_index(menu, "音声波形の表示")) and options.is_item_checked(_index(options, VERTICAL)) and not options.is_item_checked(_index(options, PLAYHEAD)), "再表示で設定を維持")
		_choose(menu, "音声波形の表示")
		_choose(options, VERTICAL)
		_choose(options, PLAYHEAD)
		menu.hide()
		await _settle()
		board._open_add_menu(2, 1.0, true)
		await _settle()
		menu = board.find_child("StoryAddObjectMenu", true, false)
		_check(not menu.is_item_disabled(_index(menu, "オブジェクト選択")), "Ctrlで選択メニューを有効にする")
		_choose(_sub(menu, "オブジェクト選択"), "全てのオブジェクトを選択")
		_check(board._band_selection.size() == 3 and board.get_edit_history().position == history, "全選択と表示操作は履歴に残さない")
		menu.hide()
		await _settle()
	board._band_selection.clear()
	board.select_track(0)
	board._copy_bands()
	var original := board._band_clipboard.duplicate(true)
	board._open_add_menu(5, 6.0)
	await _settle()
	var popup := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	_choose(popup, "貼り付け")
	popup.hide()
	await _settle()
	_check(board._current().layer == 5 and board._current().start == 6.0 and board._band_clipboard == original, "貼付位置と元のコピー")
	board._band_selection = {"last": true, "below": true}
	board._store_bands(Board.BandClipboard.capture(board.shot, board._band_selection))
	board._open_add_menu(7, 9.0)
	await _settle()
	popup = board.find_child("StoryAddObjectMenu", true, false)
	_choose(popup, "貼り付け")
	popup.hide()
	await _settle()
	_check(board._current().layer == 7 and board._current().start == 9.0 and board._band_selection.size() == 2, "複数の帯をまとめて貼る")
	board._last_copy_was_bands = false
	popup = await _open(board)
	_check(popup.is_item_disabled(_index(popup, "貼り付け")), "別のコピー後に古い帯を貼らない")
	popup.hide()
	await _settle()
	var parent := {"duration": 10.0, "layer_order": "free", "tracks": []}
	var child := {"duration": 3.0, "tracks": []}
	var project := {"events": [
		{"id": "main", "name": "本編", "nodes": [{"id": "parent", "title": "親", "kind": "shot", "shot": parent}]},
		{"id": "sub", "name": "別場面", "nodes": [{"id": "child", "title": "子", "kind": "shot", "shot": child}]}]}
	board.edit_shot(parent, project, "main", "parent")
	await _settle()
	popup = await _open(board)
	_choose(_sub(popup, "メディアオブジェクトを追加"), "シーン")
	popup.hide()
	await _settle()
	var dialog := board.find_child("StoryCompositionChoice", true, false)
	if dialog:
		while not dialog is ConfirmationDialog:
			dialog = dialog.get_parent()
		(dialog as ConfirmationDialog).confirmed.emit()
		await _settle()
	_check(not parent.tracks.is_empty() and board._current().layer == 2 and board._current().start == 1.0, "参照先の決定まで位置を保持")
	await _check_preview_route(board)
	board.free()
	print("空白メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 追加メニューのラベルを再生の設定名にしても、効果の有効状態と本物の操作を混同しない。
func _check_preview_route(board: Board) -> void:
	const Order := preload("res://scripts/strategy/cutscene_menu_order.gd")
	const CLICK := "プレビュー再生をクリックで停止"
	var previous := Order.prefix
	Order.prefix = "user://blank_route_%d_" % Time.get_ticks_usec()
	board.edit_shot({"duration": 6.0, "layer_order": "free", "tracks": [
		{"id": "caption", "kind": "text", "layer": 1, "start": 0.0, "end": 5.0, "properties": {"text": "灯り"}}]})
	board.select_track(0)
	board.seek(0.75)
	await _settle()
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	var line := board._timeline
	var dialog := Order.open(board, "object")
	await _settle()
	for row in dialog.rows.get_children():
		match row.get_child(1).text:
			"色調補正": row.get_child(2).text = CLICK
			"単色化": row.get_child(2).text = "オプション\\" + CLICK
	dialog.confirmed.emit()
	await _settle()
	_check(not dialog.visible and FileAccess.file_exists(Order.file("object")), "表示設定を保存")
	var config := FileAccess.get_sha256(Order.file("object"))
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var menu := await _open(board)
		var effects := _sub(menu, "フィルタ効果を追加")
		for nested in [false, true]:
			var branch := _sub(effects, "オプション") if nested else effects
			var folder := _sub(branch, CLICK)
			var label := "単色化" if nested else "色調補正"
			var i := _index(folder, label)
			_check(not branch.is_item_checkable(_index(branch, CLICK)), label + " の分類に再生チェックなし")
			_check(i == 0 and not folder.is_item_disabled(i) and not folder.is_item_radio_checkable(i), label + " は追加できる効果")
		for step in [[1, 1], [2, 2], [2, -1], [0, 0]]:
			var options := _sub(menu, "オプション")
			var modes := _sub(options, CLICK)
			_choose(modes, ["停止", "一時停止", "クリックした位置へ移動"][step[0]])
			menu.hide()
			await _settle()
			menu = await _open(board)
			options = _sub(menu, "オプション")
			modes = _sub(options, CLICK)
			_check(line.preview_click == step[1] and options.is_item_checked(_index(options, CLICK)) == (step[1] != -1), "本物の親チェック")
			for i in 3:
				_check(modes.is_item_radio_checkable(i) and modes.is_item_checked(i) == (i == step[1]), "再生の3設定と解除")
		menu.hide()
		await _settle()
		_check(board.shot == original and board.get_edit_history() == history and not board.is_edit_dirty()
			and board.selected == 0 and board.time == 0.75, "作品・履歴・選択・時刻を維持")
		# 再生設定の確認後、同名の分類から効果を追加する。取消履歴を次の確認へ持ち込まない。
		for nested in [false, true]:
			menu = await _open(board)
			effects = _sub(menu, "フィルタ効果を追加")
			var branch := _sub(effects, "オプション") if nested else effects
			var label := "単色化" if nested else "色調補正"
			var before_mode: int = line.preview_click
			_choose(_sub(branch, CLICK), label)
			menu.hide()
			_check(board._current().get("kind") == "effect_band" and board._current().get("filter_name") == label, label + " を独立した帯で追加")
			_check(line.preview_click == before_mode, label + " で再生設定を変えない")
			_check(board.undo_edit() and board.shot == original, label + " の追加取消")
			board.edit_shot(original.duplicate(true))
			board.select_track(0)
			board.seek(0.75)
			await _settle()
		_check(FileAccess.get_sha256(Order.file("object")) == config, "表示設定を維持")
	Order.prefix = previous
