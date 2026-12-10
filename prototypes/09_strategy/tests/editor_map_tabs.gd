# TASK-042。谷と城を実際に開き、タイトル・タブ操作と各地図の編集状態を照合する。
# 保存・最近の地図の履歴は試験専用の一時ファイルを使う。
extends SceneTree

const VALLEY := "res://data/maps/valley.json"
const CASTLE := "res://data/maps/castle.json"
const A_NAME := "試作：嵐の谷"
const B_NAME := "試作：石の城"
const CELL := Vector2i(10, 9)
const SECOND_CELL := Vector2i(11, 9)

var ed
var tabs: TabBar
var good := 0
var bad := 0
var recent_path: String
var save_path: String
var no_name_path: String


# 期待値と比較し、どの地図の何が違ったかを記録する。
func check(label: String, actual, expected) -> void:
	if actual == expected:
		good += 1
		print("OK ", label)
	else:
		bad += 1
		print("NG ", label, "　結果=", actual, "　期待=", expected)


# 入力・再配置・遅延解放を待つ。
func settle() -> void:
	for i in 3:
		await process_frame


# 9：エディターの実ウィンドウで試し、終了時に画面と一時ファイルを解放する。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	await settle()
	root.size = Vector2i(1920, 1080)
	var prefix := "user://test_map_tabs_%s" % Crypto.new().generate_random_bytes(12).hex_encode()
	recent_path = prefix + "_recent.json"
	save_path = prefix + "_save.json"
	no_name_path = prefix + "_no_name.json"
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	ed.files.recent_path = recent_path
	root.add_child(ed)
	await settle()
	var mouse_before := root.get_mouse_position()
	tabs = ed.find_child("MapTabs", true, false) as TabBar
	check("地図のタブ MapTabs が画面にある", tabs != null and tabs.is_visible_in_tree(), true)
	var ready := true
	for method in ["open_tab", "new_tab", "switch_tab", "close_tab"]:
		check("地図の公開操作 " + method, ed.has_method(method), true)
		ready = ready and ed.has_method(method)
	if tabs != null and ready:
		await test_open()
		if ed.docs.size() == 2:
			await test_edits()
			await test_local_state()
			await test_keys_and_close()
	root.warp_mouse(mouse_before)
	ed.queue_free()
	await settle()
	check("エディターを解放", is_instance_valid(ed), false)
	for path in [save_path, no_name_path, recent_path]:
		if FileAccess.file_exists(path):
			check("一時ファイルを片付ける " + path.get_file(), DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
	print("地図のタブの試験：成功 %d、失敗 %d" % [good, bad])
	quit(0 if bad == 0 else 1)


# 直接キー処理を呼ばず、通常のウィンドウ入力へ渡す。
func keypress(code: Key, ctrl := false, shift := false, alt := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.alt_pressed = alt
		event.pressed = down
		root.push_input(event, true)
	await settle()


# 画面上の座標にマウスを動かして、地図道具が参照する位置と一致させる。
func move_to(pixel: Vector2, held := false) -> void:
	root.warp_mouse(pixel)
	var event := InputEventMouseMotion.new()
	event.position = pixel
	event.global_position = pixel
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)
	await settle()


# 左ボタンの押下・解放を処理する。
func button_at(pixel: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


# 画面のタブ、ボタンや地図を通常のクリックで操作する。
func click_at(pixel: Vector2) -> void:
	await move_to(pixel)
	button_at(pixel, true)
	button_at(pixel, false)
	await settle()


# タブの名前部分を画面の座標に変換して押す。
func click_tab(i: int) -> void:
	var rect := tabs.get_tab_rect(i)
	await click_at(tabs.get_global_transform_with_canvas() * (rect.position + rect.size * Vector2(0.3, 0.5)))


# 1：初期の谷と城をタイトル・パス・実際の地図まで照合する。
func test_open() -> void:
	check("起動時は表示も文書も谷一枚", [tabs.tab_count, ed.docs.size(), tabs.current_tab, ed.doc_i], [1, 1, 0, 0])
	check("最初のタブは谷の地図名", tabs.get_tab_title(0), A_NAME)
	check("起動時のパスと寸法", [ed.current_path, ed.map.width, ed.map.height], [VALLEY, 96, 64])
	var modes: TabBar = ed.find_child("ModeTabs", true, false)
	var file_menu: MenuButton
	for item: MenuButton in ed.find_children("*", "MenuButton", true, false):
		if item.text == "ファイル" and item.is_visible_in_tree():
			file_menu = item
			break
	var can_open := false
	if file_menu:
		var popup := file_menu.get_popup()
		for i in popup.item_count:
			if popup.get_item_text(i) == "開く": can_open = not popup.is_item_disabled(i)
	check("地図を開けるメニュー帯とモードの間に地図タブを表示", can_open and modes != null and file_menu.get_global_rect().end.y <= tabs.get_global_rect().position.y and tabs.get_global_rect().end.y <= modes.get_global_rect().position.y, true)
	var b: int = ed.open_tab(CASTLE)
	await settle()
	check("城を開くと二番目を選ぶ", [b, ed.doc_i, tabs.current_tab, tabs.tab_count, ed.docs.size()], [1, 1, 1, 2, 2])
	if tabs.tab_count != 2:
		return
	check("二番目のタブは城の地図名", tabs.get_tab_title(1), B_NAME)
	check("城のパスと寸法", [ed.current_path, ed.map.width, ed.map.height], [CASTLE, 72, 52])
	ed.switch_tab(0)
	var reopened: int = ed.open_tab(CASTLE)
	await settle()
	check("谷から同じ城を開き直すと既存のタブへ", [reopened, ed.doc_i, tabs.current_tab, tabs.tab_count, ed.docs.size()], [1, 1, 1, 2, 2])
	check("再度開いた地図のパス", ed.current_path, CASTLE)
	for doc in ed.docs:
		check("各文書は MapDoc を使用", doc.get_script().resource_path, "res://scripts/editor/map_doc.gd")


# 高さを変え、通常の道具と同じ手続きで履歴を一件確定する。
func edit_cell(c: Vector2i, height: int, label: String) -> void:
	ed.begin_edit()
	ed.set_cell(c, "", height, -1)
	ed.end_edit(label)


# 2・3・6：二つの谷の編集と一つの城の編集を独立に戻す・やり直す。
func test_edits() -> void:
	var castle_before: Dictionary = ed.map.to_dict().duplicate(true)
	var castle_height: int = ed.map.h_at(CELL)
	await click_tab(0)
	var old_height: int = ed.map.h_at(CELL)
	var old_second: int = ed.map.h_at(SECOND_CELL)
	edit_cell(CELL, 91, "谷の一手目")
	ed.switch_tab(1)
	check("谷を変えた後も城の地図全体は元のまま", ed.map.to_dict() == castle_before, true)
	check("谷のみに未保存の印", [tabs.get_tab_title(0), tabs.get_tab_title(1), ed.dirty], [A_NAME + "＊", B_NAME, false])
	await click_tab(0)
	check("タブの名前をクリックすると谷の編集が戻る", [ed.current_path, ed.map.h_at(CELL), ed.history.undo_count(), ed.dirty], [VALLEY, 91, 1, true])
	edit_cell(SECOND_CELL, 87, "谷の二手目")
	check("谷は二手、やり直しは空", [ed.history.undo_count(), ed.history.redo_count(), ed.history.undo_label()], [2, 0, "谷の二手目"])
	var valley_after: Dictionary = ed.map.to_dict().duplicate(true)
	await click_tab(1)
	edit_cell(CELL, 74, "城の一手")
	check("城は独自の一手だけ", [ed.history.undo_count(), ed.history.redo_count(), ed.history.undo_label()], [1, 0, "城の一手"])
	ed.undo()
	check("城の取り消しで城全体が元の地図に戻る", ed.map.to_dict() == castle_before, true)
	check("城には取り消した一手を残す", [ed.map.h_at(CELL), ed.history.undo_count(), ed.history.redo_count()], [castle_height, 0, 1])
	ed.switch_tab(0)
	check("城で戻しても谷の地図全体を保持", ed.map.to_dict() == valley_after, true)
	check("城で戻しても谷の履歴は二件", [ed.history.undo_count(), ed.history.redo_count()], [2, 0])
	ed.undo()
	check("谷で二手目だけ取り消せる", [ed.map.h_at(CELL), ed.map.h_at(SECOND_CELL)], [91, old_second])
	ed.undo()
	check("谷で一手目も取り消せる", ed.map.h_at(CELL), old_height)
	ed.redo()
	ed.redo()
	ed.switch_tab(1)
	check("谷の操作は城のやり直しに干渉しない", [ed.history.redo_count(), ed.history.redo_label()], [1, "城の一手"])
	ed.redo()
	check("城でやり直すと城の編集を復元", [ed.map.h_at(CELL), ed.history.undo_count(), ed.history.redo_count()], [74, 1, 0])
	check("保存前は城のタブにも印", tabs.get_tab_title(1), B_NAME + "＊")
	ed._save(save_path)
	await settle()
	check("保存した城だけ未保存の印が消える", [tabs.get_tab_title(0), tabs.get_tab_title(1), ed.current_path, ed.dirty], [A_NAME + "＊", B_NAME, save_path, false])
	if FileAccess.file_exists(save_path):
		var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		check("保存先に編集済みの城が書かれた", [written.name, String(written.height[CELL.y]).substr(CELL.x*2, 2).hex_to_int()], [B_NAME, 74])
	else:
		check("城を指定したファイルへ保存", false, true)


# 真上の地図上の指定したマスの中心を入力に使う。
func cell_pixel(c: Vector2i) -> Vector2:
	return ed.get_canvas_transform() * ed.to_screen(c.x + 0.5, c.y + 0.5, 0.0)


# A・B で違うカメラ、守り、選択、断面を設定する。線と矩形は実画面で指定する。
func mark_document(center: Vector2i, zoom: int, guarded: Array[Vector2i], area: Rect2i, ends: Array[Vector2i]) -> void:
	ed.zoom_i = zoom - 1
	ed._apply_zoom()
	ed.camera.position = (Vector2(center) + Vector2(0.5, 0.5)) * 16
	ed.camera.force_update_scroll()
	ed.mask_set(guarded, true)
	await keypress(KEY_H, false, false, ed.mode == "height")
	var draw_line: Button
	for child: Button in ed._section.find_children("*", "Button", true, false):
		if child.is_visible_in_tree() and child.text == "線を引く":
			draw_line = child
			break
	check("断面の線を画面から指定できる", draw_line != null, true)
	if draw_line != null:
		await click_at(draw_line.get_global_rect().get_center())
		await click_at(cell_pixel(ends[0]))
		await click_at(cell_pixel(ends[1]))
	await keypress(KEY_C, false, false, true)
	var first := cell_pixel(area.position)
	var last := cell_pixel(area.end - Vector2i.ONE)
	await move_to(first)
	button_at(first, true)
	await move_to(last, true)
	button_at(last, false)
	await settle()


# 現在の地図のカメラ、全守り、矩形、線の端と線上のマスを別々に照合する。
func verify_marks(title: String, center: Vector2i, zoom: int, guarded: Array[Vector2i], area: Rect2i, ends: Array[Vector2i]) -> void:
	check(title + "のカメラの中心", ed.camera.position, (Vector2(center) + Vector2(0.5, 0.5)) * 16)
	check(title + "の拡大段階と倍率", [ed.zoom_i, ed.camera.zoom], [zoom - 1, Vector2.ONE * zoom])
	var expected := PackedByteArray()
	expected.resize(ed.map.width * ed.map.height)
	for c in guarded:
		expected[c.x + ed.map.width * c.y] = 1
	check(title + "の守りがマス全体で一致", ed.mask == expected, true)
	var selection
	for item in ed.tools:
		if item.title == "範囲を選ぶ":
			selection = item
			break
	check(title + "の選択矩形", selection.rect if selection != null else null, area)
	check(title + "の断面の向きと二つの端点", [ed._section.line_mode, ed._section.line_a, ed._section.line_b], ["line", ends[0], ends[1]])
	check(title + "の断面に並んだマス", ed._section.cells(), [ends[0], ends[0] + Vector2i.RIGHT, ends[1]])


# 4・5：一方で変えた共通設定が、他方固有のカメラや選択の復元で巻き戻らない。
func test_local_state() -> void:
	ed.switch_tab(0)
	ed.set_view_mode("top")
	var ac := Vector2i(21, 20)
	var bc := Vector2i(30, 24)
	var am: Array[Vector2i] = [ac, ac + Vector2i.RIGHT]
	var bm: Array[Vector2i] = [bc + Vector2i.UP]
	var ar := Rect2i(ac - Vector2i(1, 1), Vector2i(4, 3))
	var br := Rect2i(bc - Vector2i(2, 2), Vector2i(3, 4))
	var al: Array[Vector2i] = [ac, ac + Vector2i(2, 0)]
	var bl: Array[Vector2i] = [bc - Vector2i(1, 0), bc + Vector2i(1, 0)]
	await mark_document(ac, 2, am, ar, al)
	verify_marks("谷で指定した直後", ac, 2, am, ar, al)
	ed.switch_tab(1)
	check("城の守りは谷から引き継がない", ed.mask_count(), 0)
	await mark_document(bc, 3, bm, br, bl)
	verify_marks("城で指定した直後", bc, 3, bm, br, bl)
	await keypress(KEY_H, false, false, ed.mode == "height")
	ed._set_brush(4)
	ed.display.flags = 9
	ed.view.set_grid(true)
	await click_tab(0)
	verify_marks("城から戻った谷", ac, 2, am, ar, al)
	check("谷へ戻っても共通のモード・道具・視点", [ed.mode, ed.tools[ed.tool_i].title, ed.view_mode], ["height", "高さ", "top"])
	check("谷へ戻っても共通のブラシ・表示の印・格子", [ed.brush, ed.display.flags, ed.view.show_grid], [4, 9, true])
	await click_tab(1)
	verify_marks("谷から戻った城", bc, 3, bm, br, bl)
	await keypress(KEY_F2)
	ed.set_mode("terrain")
	ed._set_brush(2)
	ed.display.flags = 4
	ed.view.set_grid(false)
	await click_tab(0)
	check("城で切り替えた斜め表示と地形モードは谷でも共通", [ed.mode, ed.tools[ed.tool_i].title, ed.view_mode], ["terrain", "地形を塗る", "iso"])
	check("二度目のブラシ・表示の印・格子も共通", [ed.brush, ed.display.flags, ed.view.show_grid], [2, 4, false])


# 確認窓の表示内容を取り出す。表示されなければ呼び出し元で失敗とする。
func confirmation() -> ConfirmationDialog:
	for dlg: ConfirmationDialog in ed.find_children("*", "ConfirmationDialog", true, false):
		if dlg.visible:
			return dlg
	return null


# 地図名の無いファイルを用意して、タイトルの代替表示と×による実際の閉じ方を確認する。
func test_filename_and_x() -> void:
	var data: Dictionary = ed.BattleMap.blank_dict(12, 10)
	data.erase("name")
	var file := FileAccess.open(no_name_path, FileAccess.WRITE)
	check("名前の無い一時地図を書ける", file != null, true)
	if file == null:
		return
	file.store_string(ed.BattleMap.dict_to_text(data))
	file.close()
	var i: int = ed.open_tab(no_name_path)
	await settle()
	check("地図名が無ければファイル名を表示", tabs.get_tab_title(i), no_name_path.get_file())
	var count := tabs.tab_count
	var rect := tabs.get_tab_rect(i)
	var margin := tabs.get_theme_stylebox("tab_selected").get_content_margin(SIDE_RIGHT)
	var icon := tabs.get_theme_icon("close")
	var center := Vector2(rect.end.x - margin - icon.get_width() * 0.5, rect.get_center().y)
	await click_at(tabs.get_global_transform_with_canvas() * center)
	check("画面の×で指定した地図を閉じる", [tabs.tab_count, ed.docs.size()], [count - 1, count - 1])
	var titles := []
	for index in tabs.tab_count:
		titles.append(tabs.get_tab_title(index))
	check("×で閉じた名前が帯から消える", titles.has(no_name_path.get_file()), false)


# 7・8：三枚で進む向きと両端の折返しを区別し、確認と強制終了を検査する。
func test_keys_and_close() -> void:
	var fresh: int = ed.new_tab(17, 11)
	await settle()
	check("新規は指定寸法の三枚目", [fresh, ed.doc_i, tabs.current_tab, tabs.tab_count, ed.map.width, ed.map.height], [2, 2, 2, 3, 17, 11])
	check("新規のタブ名", tabs.get_tab_title(fresh), "新しい地図")
	await keypress(KEY_TAB, true)
	check("Ctrl+Tab は末尾から谷へ", [ed.doc_i, tabs.current_tab, ed.current_path], [0, 0, VALLEY])
	await keypress(KEY_TAB, true)
	check("Ctrl+Tab は谷から城へ", [ed.doc_i, tabs.current_tab, ed.current_path], [1, 1, save_path])
	await keypress(KEY_TAB, true, true)
	check("Ctrl+Shift+Tab は城から谷へ", [ed.doc_i, tabs.current_tab, ed.current_path], [0, 0, VALLEY])
	await keypress(KEY_TAB, true, true)
	check("Ctrl+Shift+Tab は谷から末尾へ", [ed.doc_i, tabs.current_tab, ed.current_path], [2, 2, ""])
	await test_filename_and_x()
	ed.switch_tab(0)
	var refused: bool = ed.close_tab(0)
	await settle()
	check("未保存の谷は確認前に閉じない", [refused, tabs.tab_count, ed.doc_i, ed.map.h_at(CELL)], [false, 3, 0, 91])
	var dialog := confirmation()
	check("閉じる前に保存するか尋ねる", dialog != null and dialog.dialog_text.contains("保存"), true)
	if dialog != null:
		dialog.get_cancel_button().pressed.emit()
		await settle()
	check("確認を取り消すと谷の編集と名前を保持", [ed.map.h_at(CELL), tabs.get_tab_title(0), tabs.tab_count], [91, A_NAME + "＊", 3])
	check("強制指定なら未保存の谷を閉じられる", ed.close_tab(0, true), true)
	await settle()
	check("谷を閉じても城と新規のタブが残る", [tabs.tab_count, tabs.get_tab_title(0), tabs.get_tab_title(1)], [2, B_NAME, "新しい地図"])
	ed.switch_tab(0)
	check("番号が詰まった城は保存済みの編集を保持", [ed.current_path, ed.map.h_at(CELL), ed.dirty], [save_path, 74, false])
	check("もう一枚を閉じられる", ed.close_tab(1, true), true)
	var closed: bool = ed.close_tab(0, true)
	await settle()
	check("最後の一枚を閉じると地図もタブも残らない", [closed, tabs.tab_count, ed.docs.size(), ed.doc_i, tabs.current_tab], [true, 0, 0, -1, -1])
	check("最後を閉じれば保存先と履歴も空に戻る", [ed.map, ed.current_path, ed.history.undo_count()], [null, "", 0])
