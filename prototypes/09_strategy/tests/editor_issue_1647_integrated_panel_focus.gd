# 統合パネルを開閉しても、関係のない入力欄でキー入力を続けられることを確認する。
# 合成キーとGodotのWindow/Popupを使い、OSの物理フォーカスは測らない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Layout := preload("res://scripts/strategy/cutscene_panel_layout.gd")
var _passed := 0
var _failed := 0


# エディター生成を場面初期化の後に行う。
func _initialize() -> void:
	_run.call_deferred()


# レイアウトの組み直しと入力先の更新を待つ。
func _settle() -> void:
	await process_frame
	await process_frame


# 失敗がどの窓のどの経路かを標準出力に残す。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗 ", label)


# フォーカスしたWindowへTabや一般キーを送る。
func _key(window: Window, code: Key, unicode := 0, backwards := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.shift_pressed = backwards
		event.pressed = down
		window.push_input(event, true)
	await process_frame


# 前後の移動は無限に回さず、実際に到達した欄の一致を数える。
func _walk(window: Window, target: Control, backwards: bool, cap: int) -> int:
	for i in range(cap + 1):
		if window.gui_get_focus_owner() == target:
			return i
		if i < cap:
			await _key(window, KEY_TAB, 0, backwards)
	return -1


# 既存の画面・作品・履歴を入力の前後で読み取る。
func _state(board: Control) -> Dictionary:
	return {"shot": board.shot.duplicate(true), "time": board.time, "selected": board.selected,
		"history": board.get_edit_history().duplicate(true), "dirty": board.is_edit_dirty()}


# 素材を作らず、一覧内の文字移動用に空のフォルダだけを用意する。
func _fixture(pane: Control, folder: String) -> void:
	for leaf in ["Alpha", "Zeta"]:
		_check(DirAccess.make_dir_recursive_absolute(folder.path_join(leaf)) == OK, "一覧の試験用フォルダ " + leaf)
	pane.path.text = folder
	pane.path.text_submitted.emit(folder)
	pane.files.select(0)


# 後の試験を間違った入力や履歴へ巻き込まないように、旧版でだけ起きる本文編集を戻す。
func _undo_unwanted(board: Control, before: Dictionary) -> void:
	if board.shot != before.shot:
		board.undo_edit()
	await _settle()


# 実際の表示メニューに接続された副メニューを探す。
func _media_view_menu(board: Control) -> PopupMenu:
	var button := board.find_child("StoryPanelView", true, false) as MenuButton
	if button == null:
		return null
	var menu := button.get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i) == "メディアエクスプローラー":
			return menu.get_item_submenu_node(i)
	return null


# 実際の副メニュー選択と同じ発火先を使い、遅延された配置変更も待つ。
func _menu_switch(menu: PopupMenu, id: int) -> void:
	menu.about_to_popup.emit()
	menu.id_pressed.emit(id)
	await _settle()


# 1つの実エディターで表示切替、キー、別窓/Popupの境界を通す。
func _case(extent: Vector2i) -> void:
	var tag := str(extent)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "focus-test", "kind": "text", "start": 0.0, "end": 4.0, "layer": 1,
			"properties": {"text": "fixture"}}]})
	board.select_track(0)
	board.seek(1.5)
	var layout: Control = board._panel_layout
	for id in ["media1", "media2", "media3"]:
		layout._set_open(id, true)
	await _settle()
	var left: Control = layout._panels.media1
	var target: Control = layout._panels.media2
	var right: Control = layout._panels.media3
	var folder := ProjectSettings.globalize_path("user://focus-cases-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for pane: Control in [left, target, right]:
		_fixture(pane, folder.path_join(pane.panel_id))
	var menu := _media_view_menu(board)
	var menu_id := Layout.VIEW_IDS.find("media2")
	var menu_index := menu.get_item_index(menu_id) if menu != null else -1
	_check(menu_index >= 0 and menu.is_item_checkable(menu_index), tag + " 実際の表示副メニュー項目")
	if menu_index < 0:
		board.free()
		return
	var original := _state(board)
	var right_folder: String = right.path.text
	var right_history: Array = right.history.duplicate()
	var right_selection: PackedInt32Array = right.files.get_selected_items()
	var body := board.find_child("TextBody", true, false) as TextEdit
	_check(body != null and body.is_visible_in_tree() and body.text == "fixture", tag + " 本文対照")
	right.path.grab_focus()
	_check(root.gui_get_focus_owner() == right.path, tag + " 右の素材欄にフォーカス")
	var before_shift := await _walk(root, target.files, true, 8)
	_check(before_shift > 0, tag + " 変更前のShift+Tabは中央に到達")
	right.path.grab_focus()
	await _menu_switch(menu, menu_id)
	_check(root.gui_get_focus_owner() == right.path, tag + " 中央閉じ直後も右の入力欄")
	right.path.grab_focus()
	await _menu_switch(menu, menu_id)
	_check(root.gui_get_focus_owner() == right.path, tag + " 中央再表示後も右の入力欄")
	var after_shift := await _walk(root, target.files, true, before_shift + 1)
	_check(after_shift == before_shift and root.gui_get_focus_owner() == target.files,
		tag + " Shift+Tabは従来の順番のまま中央へ")
	if root.gui_get_focus_owner() == target.files:
		await _key(root, KEY_Z, 122)
		var chosen: PackedInt32Array = target.files.get_selected_items()
		_check(chosen.size() == 1 and target.files.get_item_text(chosen[0]) == "Zeta", tag + " 中央で文字選択")
	else:
		_check(false, tag + " 中央で文字選択")
	_check(_state(board) == original, tag + " 移動だけで本文・時刻・選択・履歴・変更印を変えない")
	_check(right.path.text == right_folder and right.history == right_history
		and right.files.get_selected_items() == right_selection, tag + " 右の素材フォルダと選択・履歴を維持")
	await _undo_unwanted(board, original)

	left.files.grab_focus()
	var before_tab := await _walk(root, target.files, false, 9)
	_check(before_tab > 0, tag + " 変更前のTabは中央に到達")
	left.files.grab_focus()
	await _menu_switch(menu, menu_id)
	await _menu_switch(menu, menu_id)
	_check(root.gui_get_focus_owner() == left.files, tag + " 左の別枠も閉開で維持")
	var after_tab := await _walk(root, target.files, false, before_tab)
	_check(after_tab == before_tab and _state(board) == original, tag + " Tabも従来の順番")
	await _undo_unwanted(board, original)

	print("FOCUS_PHASE explicit ", tag)
	# 新しくツリーへ戻る実シグナルの中で、別の有効な入力先を選ぶ。
	right.path.grab_focus()
	var signal_focus: Array[bool] = []
	var focus_during_arrange := func():
		left.path.grab_focus()
		signal_focus.append(root.gui_get_focus_owner() == left.path)
	left.path.tree_entered.connect(focus_during_arrange, CONNECT_ONE_SHOT)
	await _menu_switch(menu, menu_id)
	_check(signal_focus == [true] and root.gui_get_focus_owner() == left.path,
		tag + " 再配置途中で選ばれた明示フォーカスを奪わない")
	await _menu_switch(menu, menu_id)

	# 自動表示などの共通入口は、明示選択の保持を新たに行わない。
	right.path.grab_focus()
	layout._set_open("media2", false)
	await _settle()
	_check(not target.is_visible_in_tree() and root.gui_get_focus_owner() == null,
		tag + " 従来入口で閉じる場合のフォーカスは変えない")
	right.path.grab_focus()
	layout._set_open("media2", true)
	await _settle()
	_check(target.is_visible_in_tree() and root.gui_get_focus_owner() == null,
		tag + " 従来入口で開く場合のフォーカスは変えない")
	target.files.grab_focus()
	await _menu_switch(menu, menu_id)
	_check(root.gui_get_focus_owner() == null, tag + " 閉じた中央自身に戻さない")
	await _menu_switch(menu, menu_id)
	_check(root.gui_get_focus_owner() == null, tag + " 最初に焦点なしなら作らない")

	print("FOCUS_PHASE separate ", tag)
	# 旧パネルのフォーカスは別のGodot Windowの責任。
	layout._detach("media3")
	await _settle()
	var detached: Window = right.get_window()
	right.files.grab_focus()
	await _settle()
	_check(detached != root and detached.visible and detached.gui_get_focus_owner() == right.files,
		tag + " 別窓の実コントロールが入力先")
	await _menu_switch(menu, menu_id)
	await _menu_switch(menu, menu_id)
	_check(detached.gui_get_focus_owner() == right.files, tag + " 統合側の開閉で別窓の焦点を奪わない")
	layout._integrate("media3")
	await _settle()

	print("FOCUS_PHASE popup ", tag)
	# Popup自身に所有がある状態を実ガイドと別に測る。
	left.path.grab_focus()
	var popup := PopupPanel.new()
	popup.visible = false
	popup.transient = true
	popup.exclusive = true
	root.add_child(popup)
	var popup_field := LineEdit.new()
	popup_field.text = "popup"
	popup.add_child(popup_field)
	popup.popup(Rect2i(90, 70, 220, 120))
	await _settle()
	popup_field.grab_focus()
	await _settle()
	_check(popup.visible and popup.gui_get_focus_owner() == popup_field, tag + " 所有のある実Popupと入力欄")
	await _menu_switch(menu, menu_id)
	await _menu_switch(menu, menu_id)
	_check(popup.gui_get_focus_owner() == popup_field and root.gui_get_focus_owner() != left.path,
		tag + " Popupの入力先を統合枠に奪わせない")
	popup.hide()
	popup.queue_free()
	await _settle()

	print("FOCUS_PHASE body ", tag)
	body = board.find_child("TextBody", true, false) as TextEdit
	if body != null:
		body.grab_focus()
		body.set_caret_column(0)
		await _key(root, KEY_TAB, 9)
	_check(body != null and board.shot.tracks[0].properties.text == "\tfixture"
		and board.get_edit_history().position == int(original.history.position) + 1, tag + " 意図した本文Tabは編集を1回だけ記録")
	_check(board.undo_edit() and board.shot == original.shot and board.time == original.time
		and board.selected == original.selected and not board.is_edit_dirty(), tag + " 意図した編集は従来どおりUndo")
	for pane: Control in [left, target, right]:
		for leaf in ["Alpha", "Zeta"]:
			DirAccess.remove_absolute(folder.path_join(pane.panel_id).path_join(leaf))
		DirAccess.remove_absolute(folder.path_join(pane.panel_id))
	DirAccess.remove_absolute(folder)
	board.free()
	await _settle()


# 2つの論理寸法を同じ初期条件で検証する。
func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		printerr("この検査はDummy音声で実行します。")
		quit(2)
		return
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _case(extent)
	print("統合パネル焦点 成功 %d 失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
