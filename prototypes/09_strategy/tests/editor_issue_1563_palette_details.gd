# #1563：色設定パネルの細部（C4〜C8）。
# パレットのマスの右クリック、同じ名前の上書きの確認、作成・プリセット名の窓のラベル欄、
# 対象が無いときの案内、透明度（A）の欄と8桁の色コードを外したことを確かめる。
extends "res://tests/editor_issue_1642_inspector_time.gd"

const Palettes := preload("res://scripts/strategy/cutscene_color_palettes.gd")


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	# パレットは試験専用の一時フォルダに置く（1パレット1ファイル）。
	var file := "user://test_palette_details_%d" % Time.get_ticks_usec()
	Palettes.use_folder(file)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	await _settle()
	var panel := board._color_panel
	board._panel_layout._set_open("color", true)
	await _settle()
	# C7：物を選んでいないとき、色の項目が無い物のとき、色の項目がある物のとき。
	_check(panel.hint.visible and panel.hint.text.contains("オブジェクトを選ぶ"), "物が無いときの案内")
	board.add_short_text()
	board.seek(0.4)
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(board._inspector.size.x) - 316
	await _settle()
	_check(not panel.hint.visible, "色の項目がある物では案内を出さない")
	var shot: Dictionary = board.shot.duplicate(true)
	shot.tracks.append({"id": "view", "kind": "camera", "start": 0.0, "end": 4.0})
	board.edit_shot(shot)
	board.select_track(1)
	await _settle()
	_check(panel.hint.visible and panel.hint.text.contains("色の項目がありません"), "色の項目が無い物の案内")
	board.select_track(0)
	await _settle()
	_check(not panel.hint.visible, "色の項目がある物に戻すと案内を消す")

	var switch := panel.palettes
	switch.copied = ""
	await _click(board._property_rows.color.input.get_global_rect().get_center())
	var picker := panel.picker
	_check(picker.is_visible_in_tree() and not panel.hint.visible, "色の欄を選ぶと色相環を出す")

	# C8：数値欄は R・G・B・H・S・V の6つだけ。色コードは6桁で見せる。
	var labels := []
	for field in picker.fields:
		labels.append(String(field.name))
	_check(labels == ["R", "G", "B", "H", "S", "V"], "透明度の欄が無い")
	var before := board.shot.duplicate(true)
	before.tracks[0].properties.color = "#ff000040"
	board.edit_shot(before.duplicate(true))
	board.select_track(0)
	await _settle()
	await _click(board._property_rows.color.input.get_global_rect().get_center())
	var row: Button = board._property_rows.color.input
	_check(picker.hex.text == "#ff0000" and row.code == "#ff0000", "前の8桁は6桁で見せる")
	_check(not row.tooltip_text.contains("α") and not row.code_button.tooltip_text.contains("RRGGBBAA"), "色の行に透明度を出さない")
	_check(picker.parse_code("#12345678", Color(1, 1, 1, 0.5)) == Color(Color("123456"), 0.5), "8桁は後ろの2桁を無視して読む")
	_check(picker.parse_code("#xyz", Color.RED) == Color.RED, "読めないコードは前の色のまま")
	var cell_point := picker.global_position + picker.palette.position + picker.palette.size * Vector2(0.5, 3.5) / 8
	await _click(cell_point)
	_check(board._current().properties.color == "#00ff0040", "RGBを変えても前の透明度はそのまま（描画は同じ）")
	board.undo_edit()
	await _settle()
	# 透明度0の色（名前の板の既定）は、色を選ぶと見えるようにする。
	var plate := board.find_child("TextNamePlate", true, false) as ColorPickerButton
	panel.bind_source(plate, "名前の板の色")
	await _settle()
	await _click(cell_point)
	_check(board._current().properties.get("name_plate_color", "") == "#00ff00ff", "透明度0の色は選ぶと不透明にする")
	board.undo_edit()
	await _settle()
	# 窓の物は「不透明度」で半透明にでき、前の色の透明度もそのまま残る。
	var window_defaults: Dictionary = board.Cuts.CHANNELS.message_window
	_check(window_defaults.has("opacity") and String(window_defaults.color).length() == 9, "窓は不透明度の項目を持ち、前の半透明の色を残す")
	await _click(board._property_rows.color.input.get_global_rect().get_center())

	# C4：マスの右クリックの項目と順番。
	await _right_click(picker.global_position + picker.palette.position + picker.palette.size * Vector2(2.5, 0.5) / 8)
	var menu: PopupMenu = switch.cell_menu
	_check(is_instance_valid(menu) and menu.visible, "マスの右クリックでメニュー")
	if not is_instance_valid(menu):
		quit(1)
		return
	var items := []
	for i in menu.item_count:
		items.append("-" if menu.is_item_separator(i) else menu.get_item_text(i))
	_check(items == ["現在の色を登録", "-", "コピー", "貼り付け", "-", "プリセット名を設定", "プリセット名を解除"], "項目の並び")
	_check(menu.is_item_disabled(menu.get_item_index(switch.CELL_PASTE)), "コピー前は貼り付けを選べない")
	_check(menu.is_item_disabled(menu.get_item_index(switch.CELL_UNNAME)), "名前の無いマスは解除を選べない")
	await _pick(menu, switch.CELL_STORE)
	_check(picker._cell(2, 0).to_html(false) == "ff0000" and switch.books[0].cells[2][1] == "", "現在の色を登録")
	_check(board.shot.tracks[0].properties.color == "#ff000040", "パレットの編集で作品を変えない")
	switch.edit_cell(8, picker.color)
	await _pick(switch.cell_menu, switch.CELL_COPY)
	_check(switch.copied == switch.books[0].cells[8][0], "マスの色をコピー")
	switch.edit_cell(3, picker.color)
	_check(not switch.cell_menu.is_item_disabled(switch.cell_menu.get_item_index(switch.CELL_PASTE)), "コピー後は貼り付けを選べる")
	await _pick(switch.cell_menu, switch.CELL_PASTE)
	_check(switch.books[0].cells[3][0] == switch.books[0].cells[8][0], "別のマスへ貼り付け")
	switch.edit_cell(0, picker.color)
	_check(not switch.cell_menu.is_item_disabled(switch.cell_menu.get_item_index(switch.CELL_UNNAME)), "名前のあるマスは解除を選べる")
	await _pick(switch.cell_menu, switch.CELL_UNNAME)
	_check(switch.books[0].cells[0][1] == "", "プリセット名を解除")

	# C6：プリセット名の窓は名前とラベルの2欄。
	switch.edit_cell(3, picker.color)
	await _pick(switch.cell_menu, switch.CELL_NAME)
	_check(switch.dialog.visible and switch.dialog.title == "プリセット名を設定 - 色設定", "プリセット名の窓")
	_check(is_instance_valid(switch.note_field) and switch.note_field.is_visible_in_tree(), "プリセット名の窓にラベル欄")
	# C5：同じ名前は確認し、「いいえ」で入力窓に戻り、「はい」で付け替える。
	switch.label_field.text = "red"
	switch.note_field.text = "警告の文字"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(is_instance_valid(switch.ask) and switch.ask.visible, "同じ名前なら確認")
	await _press(switch.ask, false)
	_check(not switch.ask.visible and switch.dialog.visible and switch.books[0].cells[3][1] == "", "いいえで入力窓に戻る")
	switch.dialog.confirmed.emit()
	await _settle()
	await _press(switch.ask, true)
	var cells: Array = switch.books[0].cells
	_check(not switch.dialog.visible and cells[3][1] == "red" and cells[3][2] == "警告の文字" and cells[8][1] == "", "はいで名前を付け替える")
	row = board._property_rows.color.input
	var presets: PopupMenu = row.presets.get_popup()
	board._prepare_color_presets(presets, "color")
	var named := []
	for i in presets.item_count:
		named.append(presets.get_item_text(i))
	_check(named.count("red") == 1, "プリセット名は1つだけ")

	# C6：パレットの作成は名前とラベル、名前の変更は名前だけ。
	switch._list()
	var list := switch.get_popup()
	_check(list.get_item_text(list.get_item_index(switch.CREATE)) == "新しいパレットを作成", "作成の項目名")
	switch._select(switch.CREATE)
	await _settle()
	_check(switch.dialog.title == "パレットを作成 - 色設定" and is_instance_valid(switch.note_field), "作成の窓にラベル欄")
	switch.label_field.text = "港町"
	switch.note_field.text = "第2章"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(switch.books.size() == 2 and switch.active == 1 and switch.books[1].label == "第2章", "ラベル付きで作成")
	switch._list()
	var chapter := list.get_item_submenu_node(1)
	_check(list.get_item_text(1) == "第2章" and chapter != null and chapter.get_item_text(0) == "港町", "ラベルは切り替えメニューの置き場所（子メニュー）")
	switch._select(switch.RENAME)
	await _settle()
	_check(switch.dialog.title == "パレット名を変更 - 色設定" and not is_instance_valid(switch.note_field), "名前の変更は名前だけ")
	switch.dialog.hide()
	# C5：同じ名前のパレットを作ると確認し、「はい」で上書きする。
	switch._select(switch.FIRST)
	switch._select(switch.CREATE)
	await _settle()
	switch.label_field.text = "港町"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(switch.ask.visible and switch.books.size() == 2, "同じ名前のパレットは確認")
	await _press(switch.ask, false)
	_check(switch.dialog.visible and switch.books.size() == 2, "いいえで作成の窓に戻る")
	switch.dialog.confirmed.emit()
	await _settle()
	await _press(switch.ask, true)
	_check(switch.books.size() == 2 and switch.active == 1 and switch.books[1].cells[3][1] == "red", "はいで同じ名前のパレットを上書き")
	switch.load_palettes(file)
	_check(switch.books.size() == 2 and switch.active == 1 and switch.books[0].cells[3][2] == "警告の文字", "ラベルも保存して読み直す")
	# ラベルの無いマス（「番号=色|プリセット名」の行）も読める。
	var folder := ProjectSettings.globalize_path(file)
	for entry in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(entry))
	var rows := PackedStringArray()
	for i in 64:
		rows.append("%d=112233%s" % [i, "|古い色" if i == 5 else ""])
	var plain := FileAccess.open(file.path_join("前の形.palette"), FileAccess.WRITE)
	plain.store_string("\r\n".join(rows) + "\r\n")
	plain.close()
	switch.load_palettes(file)
	_check(switch.books.size() == 1 and switch.books[0].name == "前の形" and switch.books[0].cells[5][1] == "古い色", "ラベルの無いマスを読む")
	switch.edit_cell(5, picker.color)
	await _pick(switch.cell_menu, switch.CELL_NAME)
	_check(switch.label_field.text == "古い色" and switch.note_field.text == "", "前の保存のマスも名前を直せる")
	switch.dialog.hide()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		root.get_texture().get_image().save_png(path)
	board.free()
	Palettes.use_folder("")
	for entry in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(entry))
	DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(folder + ".cfg")
	print("パレットの細部 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _right_click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event, true)
	await _settle()


# メニューの項目を選んだときと同じ通知を送る。
func _pick(menu: PopupMenu, id: int) -> void:
	menu.id_pressed.emit(id)
	menu.hide()
	await _settle()


# 確認窓の「はい」「いいえ」を実際に押す。
func _press(dialog: ConfirmationDialog, yes: bool) -> void:
	var button := dialog.get_ok_button() if yes else dialog.get_cancel_button()
	await _click(Vector2(dialog.position) + button.get_global_rect().get_center())
	await _settle()
