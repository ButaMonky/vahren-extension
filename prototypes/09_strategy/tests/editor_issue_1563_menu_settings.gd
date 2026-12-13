# #1563 設定メニューの4つのメニュー設定（並び順・階層・表示）を確認する。
# 保存先は試験専用の user:// の名前に切り替え、最後に消す。
extends "res://tests/editor_issue_1643_movement_menu.gd"

const MenuOrder := preload("res://scripts/strategy/cutscene_menu_order.gd")
const BlankMenu := preload("res://scripts/strategy/cutscene_blank_menu.gd")
const Palettes := preload("res://scripts/strategy/cutscene_color_palettes.gd")
const MOVES := ["移動無し", "直線移動", "直線移動(時間制御)", "直線移動(回転)", "補間移動", "補間移動(時間制御)", "補間移動(回転)", "ランダム移動", "瞬間移動", "移動量指定", "反復移動", "回転", "グループ化 [X,Y,Z]", "参照式", "エイリアスを作成"]


func _run() -> void:
	var original_prefix := MenuOrder.prefix
	MenuOrder.prefix = "user://test_menu_%d_" % Time.get_ticks_usec()
	# 色の候補は既定のパレットだけにする（試験専用の一時フォルダ）。
	Palettes.use_folder(MenuOrder.prefix + "palettes")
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

	# 1. 設定メニューの4項目が有効で、正しい題名の画面を開く。
	var bar := board.find_child("StoryMainMenu", true, false)
	var settings: PopupMenu = bar.get_child(3).get_popup()
	settings.about_to_popup.emit()
	var expected_rows := {"object": 144, "movement": 15, "color": 8, "font": OS.get_system_fonts().size()}
	for key: String in MenuOrder.MENUS:
		var title: String = MenuOrder.MENUS[key]
		var index := -1
		for i in settings.item_count:
			if settings.get_item_text(i) == title:
				index = i
		_check(index >= 0 and not settings.is_item_disabled(index), "有効 " + title)
		if index < 0:
			continue
		settings.index_pressed.emit(index)
		await _settle()
		var dialog := board.get_node_or_null("StoryMenuSettings_" + key) as ConfirmationDialog
		_check(dialog != null and dialog.visible and dialog.title == title, "画面を開く " + title)
		if dialog:
			_check(dialog.rows.get_child_count() == expected_rows[key], "%s の項目数 %d" % [title, dialog.rows.get_child_count()])
			dialog.hide()
	var object_dialog := board.get_node("StoryMenuSettings_object") as ConfirmationDialog
	var particle := _row(object_dialog, "パーティクル出力")
	_check(particle != null and particle.get_child(2).text == "パーティクル", "未保存の項目は元の階層をラベルに表示")
	_check(_row(object_dialog, "カウンター").get_child(2).text == "カスタムオブジェクト", "元の階層 カスタムオブジェクト")
	_check(_row(object_dialog, "画像ファイル").get_child(2).text == "", "直下の項目は階層なし")

	# 2. 既定では移動方法メニューは元の順序のまま。
	var menu := await _open(board)
	_check(menu != null and menu.item_count == 15, "既定15項目")
	if menu == null:
		_finish(board, original_prefix)
		return
	var same := true
	for i in MOVES.size():
		same = same and menu.get_item_text(i) == MOVES[i]
	_check(same, "既定は元の順序")
	menu.hide()
	await _settle()

	# 3. 設定画面で並べ替え・非表示・階層を付けて保存すると、メニューに反映される。
	var dialog := MenuOrder.open(board, "movement")
	await _settle()
	dialog.rows.move_child(_row(dialog, "直線移動"), 0)
	(_row(dialog, "瞬間移動").get_child(0) as CheckBox).button_pressed = false
	_row(dialog, "補間移動").get_child(2).text = "補間\\詳細"
	_row(dialog, "補間移動(時間制御)").get_child(2).text = "補間"
	dialog.confirmed.emit()
	await _settle()
	_check(not dialog.visible and FileAccess.file_exists(MenuOrder.file("movement")), "設定を保存")
	menu = await _open(board)
	var texts := _texts(menu)
	print("並べ替え後 ", texts)
	_check(texts[0] == "直線移動" and texts[1] == "移動無し", "並べ替えを反映")
	_check(not texts.has("瞬間移動"), "非表示の項目はない")
	var folder := _submenu(menu, "補間")
	_check(folder != null and texts.find("補間") == 4, "ラベルが子メニューになる")
	if folder == null:
		_finish(board, original_prefix)
		return
	var nested := _submenu(folder, "詳細")
	_check(nested != null and folder.get_item_index(5) >= 0, "補間\\詳細 は2段の階層")
	_check(nested != null and nested.get_item_text(0) == "補間移動" and nested.get_item_id(0) == 4, "2段目に補間移動")
	_check(menu.is_item_checked(texts.find("移動無し")) and menu.is_item_checked(texts.find("グループ化 [X,Y,Z]")), "チェック状態を保つ")
	# 移動方法4種がつながったので、まだ未接続の「参照式」で無効のままを確かめる。
	_check(menu.is_item_disabled(texts.find("参照式")) and not folder.is_item_disabled(folder.get_item_index(5)), "未接続の項目は無効のまま、つながった項目は有効")
	# 階層内の項目を選んでも移動方法が変わる。
	nested.id_pressed.emit(4)
	menu.hide()
	await _settle()
	_check(board._current().keys.has("x") and board._current().keys.x[0][2] == "spline", "階層内の補間移動を適用")
	_check(board.undo_edit(), "補間移動を戻す")
	await _settle()
	await _choose(await _open(board), 12)
	menu = await _open(board)
	await _choose(menu, 1)
	_check(board._current().keys.x.size() == 2 and board._current().keys.x[0][2] == "linear", "直下の直線移動を適用")
	_check(board.undo_edit(), "直線移動を戻す")
	await _settle()

	# 4. 保存に無い項目は末尾に、知らない名前は無視する。
	var config := ConfigFile.new()
	config.set_value("menu", "items", [
		{"name": "反復移動", "folder": "", "shown": true},
		{"name": "存在しない項目", "folder": "", "shown": true},
		{"name": "移動無し", "folder": "", "shown": false},
	])
	config.save(MenuOrder.file("movement"))
	menu = await _open(board)
	texts = _texts(menu)
	_check(texts.size() == 14 and texts[0] == "反復移動" and texts[1] == "直線移動" and texts[-1] == "エイリアスを作成", "新しい項目は末尾、知らない名前は無視")
	_check(not texts.has("移動無し") and not texts.has("存在しない項目"), "非表示と未知の項目")
	menu.hide()
	await _settle()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MenuOrder.file("movement")))
	menu = await _open(board)
	_check(_texts(menu) == MOVES, "設定を消すと元に戻る")
	menu.hide()
	await _settle()

	# 5. オブジェクト追加メニュー（余白メニューのメディア・フィルタの枝）。
	var tree: Array = JSON.parse_string(FileAccess.get_file_as_string(BlankMenu.MENU))
	var media: Array = tree[0][1]
	_check(MenuOrder.object_tree(BlankMenu.MEDIA, media) == media, "既定のオブジェクト追加メニューはそのまま")
	dialog = MenuOrder.open(board, "object")
	await _settle()
	dialog.rows.move_child(_row(dialog, "図形"), 0)
	(_row(dialog, "テキスト").get_child(0) as CheckBox).button_pressed = false
	_row(dialog, "画像ファイル").get_child(2).text = "よく使う\\静止画"
	(_row(dialog, "ぼかし").get_child(0) as CheckBox).button_pressed = false
	dialog.confirmed.emit()
	await _settle()
	var blank := BlankMenu.build(board, 3, 0.0, true)
	var add := _submenu(blank, BlankMenu.MEDIA)
	_check(add != null, "メディアオブジェクトを追加")
	if add == null:
		_finish(board, original_prefix)
		return
	var add_texts := _texts(add)
	print("メディア ", add_texts)
	_check(add_texts[0] == "図形" and not add_texts.has("テキスト"), "並べ替えと非表示")
	_check(_submenu(add, "パーティクル") != null and _submenu(add, "パーティクル").get_item_text(0) == "パーティクル出力", "保存前の階層を保つ")
	var picture := _submenu(_submenu(add, "よく使う"), "静止画") if _submenu(add, "よく使う") else null
	_check(picture != null and picture.get_item_text(0) == "画像ファイル", "よく使う\\静止画 の2段")
	var filters := _submenu(blank, BlankMenu.FILTER)
	var blur := _submenu(filters, "ぼかし") if filters else null
	_check(blur != null and not _texts(blur).has("ぼかし") and _texts(blur).has("レンズブラー"), "フィルタの枝にも同じ設定")
	if picture:
		var count: int = board.shot.tracks.size()
		picture.index_pressed.emit(0)
		await _settle()
		_check(board.shot.tracks.size() == count + 1 and board.shot.tracks[-1].kind == "background", "階層内の画像ファイルを追加")
		_check(board.undo_edit(), "追加を戻す")
		await _settle()
	blank.queue_free()

	# 6. プリセット色メニュー。階層内から選んでも色が入る。
	var palettes = board._color_panel.palettes
	var colors := PopupMenu.new()
	board.add_child(colors)
	palettes.fill_presets(colors)
	_check(_texts(colors) == MenuOrder.color_labels(palettes.books), "既定の色の並び")
	dialog = MenuOrder.open(board, "color")
	await _settle()
	dialog.rows.move_child(_row(dialog, "black"), 0)
	(_row(dialog, "red").get_child(0) as CheckBox).button_pressed = false
	_row(dialog, "blue").get_child(2).text = "寒色"
	dialog.confirmed.emit()
	await _settle()
	var color_menu: PopupMenu = board._property_rows.outline_color.input.presets.get_popup()
	board._prepare_color_presets(color_menu, "outline_color")
	var color_texts := _texts(color_menu)
	_check(color_texts[0] == "black" and not color_texts.has("red") and color_texts.has("寒色"), "色の並べ替えと非表示")
	var cold := _submenu(color_menu, "寒色")
	_check(cold != null and cold.get_item_text(0) == "blue" and palettes.preset_color(color_menu, cold.get_item_id(0)) is Color, "色の階層")
	if cold:
		var before := board.shot.duplicate(true)
		cold.id_pressed.emit(cold.get_item_id(0))
		await _settle()
		_check(String(board._current().properties.outline_color).begins_with("#0000ff"), "階層内の色を適用")
		_check(board.undo_edit() and board.shot == before, "色を戻す")
		await _settle()
	color_menu = board._property_rows.outline_color.input.presets.get_popup()
	board._prepare_color_presets(color_menu, "outline_color")
	board._prepare_color_presets(color_menu, "outline_color")
	await _settle()
	_check(color_menu.get_children(true).filter(func(n: Node) -> bool: return n.has_meta("menu_order")).size() == 1, "開き直しで古い階層を残さない")
	colors.queue_free()

	# 7. フォントメニューの設定は保存できる（文字オブジェクトの書体選択欄はまだない）。
	dialog = MenuOrder.open(board, "font")
	await _settle()
	dialog.confirmed.emit()
	await _settle()
	_check(FileAccess.file_exists(MenuOrder.file("font")), "フォントメニューの設定を保存")
	_finish(board, original_prefix)


func _finish(board: Control, original_prefix: String) -> void:
	for key: String in MenuOrder.MENUS:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MenuOrder.file(key)))
	var folder := ProjectSettings.globalize_path(MenuOrder.prefix + "palettes")
	for entry in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(entry))
	DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(folder + ".cfg")
	Palettes.use_folder("")
	MenuOrder.prefix = original_prefix
	board.free()
	print("メニュー設定 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _row(dialog: ConfirmationDialog, label: String) -> Control:
	for row: Control in dialog.rows.get_children():
		if (row.get_child(1) as Button).text == label:
			return row
	return null


func _texts(menu: PopupMenu) -> Array:
	var result := []
	for i in menu.item_count:
		if not menu.is_item_separator(i):
			result.append(menu.get_item_text(i))
	return result


func _submenu(menu: PopupMenu, label: String) -> PopupMenu:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return menu.get_item_submenu_node(i)
	return null
