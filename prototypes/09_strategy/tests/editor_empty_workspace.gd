# 最後のタブを閉じた状態から、メニュー・キーで再び地図を開く試験。
# 未保存の地図はキャンセル・破棄・一時ファイルへの保存を区別する。
extends SceneTree

var ed
var passed := 0
var failed := 0
var temp_dir: String


# 操作の結果を一つずつ出力する。
func check(title: String, good: bool) -> void:
	if good: passed += 1
	else: failed += 1
	print("OK " if good else "NG ", title)


# 各画面の入力・描画・後片付けを待つ。
func settle() -> void:
	for i in 4: await process_frame


# ファイル選択窓を試験中は同じ画面に表示する。
func intercept(window: Node) -> void:
	if window is FileDialog: window.use_native_dialog = false


# キーを押し、同じ画面に解放まで送る。
func key(code: Key, ctrl := false, shift := false) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		e.pressed = down
		root.push_input(e,true)
	await settle()


# 空画面に見えている「ファイル」の項目を本当のEnterで実行する。
func file_item(title: String) -> void:
	var menu: MenuButton = ed.find_child("EmptyFileMenu",true,false)
	check("空画面にファイルメニューが見える",menu.is_visible_in_tree())
	menu.show_popup()
	await settle()
	var popup := menu.get_popup()
	for i in popup.item_count:
		if popup.get_item_text(i) == title:
			popup.set_focused_item(i)
			await key(KEY_ENTER)
			return
	check("ファイルメニューに"+title,false)


# 表示中の窓をタイトルで区別する。
func dialog(title: String) -> AcceptDialog:
	for window: AcceptDialog in ed.find_children("*","AcceptDialog",true,false):
		if window.visible and window.title == title: return window
	check("窓が開く："+title,false)
	return null


# 実際の新規作成窓から寸法を確定する。
func create_map() -> void:
	var window := dialog("新しい地図")
	if not window: return
	var fields := window.find_children("*","SpinBox",true,false)
	fields[0].value = 15
	fields[1].value = 11
	window.get_ok_button().grab_focus()
	await key(KEY_ENTER)
	check("新規のタブと15×11の地図を表示",ed.docs.size()==1 and ed.map.width==15 and ed.map.height==11 and not ed._empty_workspace.visible)


# ゼロ枚のとき、全描画と編集の入り口が止まっていることを調べる。
func empty_state() -> bool:
	return ed.docs.is_empty() and ed.doc_i == -1 and ed._map_tabs.tab_count == 0 and ed.map == null and ed.sim == null and ed.current_path.is_empty() and not ed.dirty and ed._empty_workspace.is_visible_in_tree()


# 各モードを最後に使用した状態から閉じ、空画面への操作と再開を試す。
func modes() -> void:
	for id: String in ["terrain","height","object","region","gimmick","assets"]:
		ed.set_mode(id)
		await settle()
		if id == "height": await key(KEY_W,true)
		else:
			if id == "region": ed.open_data_window()
			ed._map_tabs.tab_close_pressed.emit(0)
		await settle()
		check(id+"の最後の地図を閉じる",empty_state())
		if id == "region": check("閉じた地図のデータ窓も残らない",not is_instance_valid(ed.data_window))
		check(id+"の地図・道具・ミニマップを表示しない",not ed.view.visible and not ed.top_view.visible and not ed._tool_strip.is_visible_in_tree() and not ed.minimap.visible)
		var cell_click := InputEventMouseButton.new()
		cell_click.button_index = MOUSE_BUTTON_LEFT
		cell_click.position = root.get_visible_rect().get_center()
		for down in [true,false]:
			cell_click.pressed = down
			root.push_input(cell_click,true)
		for code in [KEY_P,KEY_DELETE,KEY_F2,KEY_TAB,KEY_6]:
			await key(code)
		await key(KEY_W,true,true)
		await key(KEY_S,true)
		ed.height_command("battle")
		check(id+"の空画面では編集・再度の終了・保存を受け付けない",empty_state() and ed.history.undo_count()==0)
		if id == "height": await file_item("新規作成")
		else: await key(KEY_N,true)
		await create_map()


# 編集面の指定マスへマウスを運び、押す・離すを別々に送る。
func map_button(cell: Vector2i, down: bool) -> void:
	var px: Vector2 = ed.get_canvas_transform() * ed.to_screen(cell.x+0.5,cell.y+0.5,0)
	root.warp_mouse(px)
	var motion := InputEventMouseMotion.new()
	motion.position = px
	motion.global_position = px
	root.push_input(motion,true)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = px
	event.global_position = px
	event.pressed = down
	root.push_input(event,true)
	await settle()


# マウスを離す前の一筆は閉じる確認より前に確定し、未確定の自由選択は次の地図に持ち越さない。
func partial_input() -> void:
	ed.set_mode("height")
	ed.set_view_mode("top")
	ed._height_ui.select_tool("pencil")
	ed._height_ui.set_paint_height(93)
	var c := Vector2i(6,5)
	ed.look_at_cell(Vector2(c))
	ed.camera.force_update_scroll()
	await settle()
	await map_button(c,true)
	check("マウスを離す前の鉛筆が地図を変更",ed.paint_input.drawing and ed.map.h_at(c)==93)
	ed.close_from_menu(false)
	await settle()
	var close := dialog("地図を閉じる")
	if not close: return
	check("書きかけの一筆を確定してから保存確認",not ed.paint_input.drawing and ed.dirty and ed.history.undo_count()==1 and ed.map.h_at(c)==93)
	close.custom_action.emit(&"discard")
	await settle()
	await file_item("新規作成")
	await create_map()
	await map_button(c,false)
	check("前の地図の解放イベントが新規地図を変更しない",ed.map.h_at(c)==4 and ed.history.undo_count()==0)
	ed._height_ui.select_tool("free")
	ed.set_bottom_panel(null)
	ed.look_at_cell(Vector2(c))
	ed.camera.force_update_scroll()
	await settle()
	await map_button(c,true)
	await map_button(c,false)
	check("閉じる前は自由選択の未確定頂点がある",not ed.selection_ui.freehand.points.is_empty())
	ed.close_from_menu(false)
	await settle()
	check("未確定の自由選択を残さず最後のタブを閉じる",empty_state() and ed.selection_ui.freehand.points.is_empty())
	await key(KEY_N,true)
	await create_map()
	check("次の地図には選択範囲も筆跡も残らない",not ed.selection_mask.active and ed.paint_input.anchor.x<0 and ed.history.undo_count()==0)


# 確認前の地図を保ち、保存を完了した時だけ閉じて空画面から読み戻せる。
func unsaved() -> void:
	ed.set_mode("height")
	ed.begin_edit()
	ed.set_cell(Vector2i(2,2),"",124,-1)
	ed.end_edit("保存する高さ")
	await key(KEY_W,true)
	var close := dialog("地図を閉じる")
	if not close: return
	close.get_cancel_button().grab_focus()
	await key(KEY_ENTER)
	check("閉じるのキャンセルは未保存の変更を保つ",ed.dirty and ed.map.h_at(Vector2i(2,2))==124)
	await key(KEY_W,true)
	close = dialog("地図を閉じる")
	if not close: return
	close.get_ok_button().grab_focus()
	await key(KEY_ENTER)
	var save := dialog("地図を保存") as FileDialog
	if not save: return
	save.hide()
	save.canceled.emit()
	await settle()
	check("保存先のキャンセルもタブを保つ",ed.dirty and ed.docs.size()==1)
	await key(KEY_W,true)
	close = dialog("地図を閉じる")
	if not close: return
	close.get_ok_button().grab_focus()
	await key(KEY_ENTER)
	save = dialog("地図を保存") as FileDialog
	if not save: return
	var path := temp_dir.path_join("saved.work.json")
	save.file_selected.emit(path)
	await settle()
	check("保存が成功してから最後のタブを閉じる",empty_state() and FileAccess.file_exists(path))
	await file_item("開く")
	var open := dialog("地図を開く") as FileDialog
	if not open: return
	open.hide()
	open.canceled.emit()
	await settle()
	check("開くのキャンセルは0枚を保つ",empty_state())
	await key(KEY_O,true)
	open = dialog("地図を開く") as FileDialog
	if not open: return
	open.file_selected.emit(path)
	await settle()
	check("空画面から既存地図を開くと保存した高さが戻る",ed.docs.size()==1 and ed.map.h_at(Vector2i(2,2))==124 and ed.current_path==path)
	ed.dirty = true
	await key(KEY_W,true,true)
	close = dialog("地図を閉じる")
	if close:
		close.custom_action.emit(&"discard")
		await settle()
		check("保存せず閉じるでも0枚になる",empty_state())


# 保存先と履歴ファイルを一時場所に分け、終了時に全て片付ける。
func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("vahren-empty-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept)
	ed=load("res://scenes/editor.tscn").instantiate()
	ed.files.recent_path=temp_dir.path_join("recent.json")
	ed._height_ui.settings.storage_path=temp_dir.path_join("settings.json")
	root.add_child(ed)
	await settle()
	await modes()
	await partial_input()
	await unsaved()
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("地図が0枚の編集画面の試験：成功 %d、失敗 %d" % [passed,failed])
	quit(1 if failed else 0)
