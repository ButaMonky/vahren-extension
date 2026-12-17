extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Palettes := preload("res://scripts/strategy/cutscene_color_palettes.gd")
const ColorNames := preload("res://scripts/strategy/cutscene_color_names.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const SceneFile := preload("res://scripts/strategy/cutscene_scene_file.gd")
const ENTRY := "本文のプリセット色を更新…"
const LABEL := "共有青"
const SECOND := "別名"
const TAG := "<#共有青>既存の作品"
var passed := 0
var failed := 0
var write_failure := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, label: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func _settle() -> void:
	await process_frame
	await process_frame


func _menu(switch: Control, slot: int, color: Color) -> PopupMenu:
	switch.edit_cell(slot, color)
	await _settle()
	return switch.cell_menu


func _entry(menu: PopupMenu) -> int:
	for index in menu.item_count:
		if menu.get_item_text(index) == ENTRY:
			return index
	return -1


func _action(switch: Control, slot: int, id: int, color: Color) -> void:
	var menu := await _menu(switch, slot, color)
	var index := menu.get_item_index(id)
	_check(menu.visible and index >= 0 and not menu.is_item_disabled(index), "既存の実メニューで選べる")
	menu.id_pressed.emit(id)
	menu.hide()
	await _settle()


func _name(switch: Control, slot: int, label: String, color: Color) -> void:
	await _action(switch, slot, switch.CELL_STORE, color)
	await _action(switch, slot, switch.CELL_NAME, color)
	switch.label_field.text = label
	switch.dialog.get_ok_button().pressed.emit()
	await _settle()


func _ask(switch: Control, slot: int) -> ConfirmationDialog:
	var menu := await _menu(switch, slot, Color.YELLOW)
	var index := _entry(menu)
	_check(menu.visible and index >= 0 and not menu.is_item_disabled(index), "保存済みの相違するマスに明示更新がある")
	if index < 0 or menu.is_item_disabled(index):
		menu.hide()
		return null
	menu.id_pressed.emit(menu.get_item_id(index))
	menu.hide()
	await _settle()
	var prompt := switch.get_node_or_null("StoryPaletteSharedTextConfirm") as ConfirmationDialog
	_check(prompt != null and prompt.visible, "実確認ダイアログが開く")
	return prompt


func _disabled(switch: Control, slot: int, label: String) -> void:
	var menu := await _menu(switch, slot, Color.YELLOW)
	var index := _entry(menu)
	_check(index < 0 or menu.is_item_disabled(index), label)
	menu.hide()
	await _settle()


func _key(view: Window, code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.ctrl_pressed = ctrl
		view.push_input(event, true)
	await _settle()


func _hint(box: TextEdit) -> String:
	box.grab_focus()
	box.set_caret_column(3)
	await _settle()
	await _key(root, KEY_SPACE, true)
	var menu := box.get_node_or_null("StoryColorTagHints") as PopupMenu
	if menu == null or not menu.visible:
		return ""
	var rgb := ""
	for index in menu.item_count:
		if menu.get_item_text(index) == LABEL:
			var icon := menu.get_item_icon(index) as GradientTexture2D
			if icon != null:
				rgb = icon.gradient.colors[0].to_html(false)
	menu.hide()
	await _settle()
	return rgb


func _ink(tag: String) -> String:
	var parsed := Message.reveal_text(tag, 0.0)
	var spans := Message.color_segments(parsed.text, 0, parsed.colors, Color.WHITE, Color.BLACK)
	return spans[0].ink.to_html(false) if spans.size() > 0 else ""


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		await _check_extent(extent.x)
	Palettes.use_folder("")
	ColorNames.use_file(ColorNames.FILE)
	print("共有の本文プリセット色 成功 %d 件、失敗 %d 件" % [passed, failed])
	print("共有表の実書込み拒否: %d" % write_failure)
	quit(int(failed > 0))


func _check_extent(width: int) -> void:
	var box_dir := "user://palette-shared-%d-%d" % [width, Time.get_ticks_usec()]
	var folder := box_dir.path_join("palettes")
	var table_dir := box_dir.path_join("shared")
	var table_file := table_dir.path_join("names.json")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(table_dir))
	Palettes.use_folder(folder)
	ColorNames.use_file(table_file)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "old", "kind": "text", "layer": 1, "start": 0.0, "end": 5.0, "properties": {"text": TAG}},
		{"id": "new", "kind": "text", "layer": 2, "start": 0.0, "end": 5.0,
			"properties": {"text": "<#共有青>編集中"}}]})
	board.select_track(1)
	board.seek(0.4)
	board._panel_layout._set_open("text", true)
	board._panel_layout._set_open("color", true)
	board._open_row_color("color")
	await _settle()
	var switch: Palettes = board._color_panel.palettes
	switch.names_path = table_file
	var editor: TextEdit = board._text_panel.text_box
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	var before := box_dir.path_join("before.vscene")
	var after := box_dir.path_join("after.vscene")
	_check(SceneFile.write_scene(before, SceneFile.snapshot(shot, "共有プリセットの比較")), "別の保存済み作品を用意")
	_check(ColorNames.store(SECOND, Color.RED) == OK, "同じRGBの別名を用意")
	await _name(switch, 8, LABEL, Color.RED)
	var rev := ColorNames.revision
	await _action(switch, 8, switch.CELL_STORE, Color.BLUE)
	_check(ColorNames.revision == rev and _ink(TAG) == "ff0000" and await _hint(editor) == "ff0000",
		"普通の色登録だけでは表、描画、候補を同期しない")
	var table := FileAccess.get_file_as_bytes(table_file)
	var palette_file := folder.path_join("default.palette")
	var palette := FileAccess.get_file_as_bytes(palette_file)
	var prompt := await _ask(switch, 8)
	if prompt == null:
		board.free()
		await _settle()
		return
	_check(prompt.dialog_text.contains(LABEL) and prompt.dialog_text.contains("#FF0000")
		and prompt.dialog_text.contains("#0000FF") and prompt.dialog_text.contains("別作品"),
		"対象名と旧・新RGBと別作品への影響が見える")
	_check(prompt.gui_get_focus_owner() == prompt.get_cancel_button(), "既定の焦点はキャンセル")
	await _key(prompt, KEY_ENTER)
	_check(not is_instance_valid(prompt) or not prompt.visible, "既定のEnterでキャンセルして閉じる")
	_check(ColorNames.revision == rev and FileAccess.get_file_as_bytes(table_file) == table
		and FileAccess.get_file_as_bytes(palette_file) == palette and board.get_edit_history() == history,
		"取消は表・改訂・パレット・履歴不変")
	prompt = await _ask(switch, 8)
	if prompt == null:
		board.free()
		return
	switch.load_palettes(folder)
	switch.names_path = table_file
	prompt.get_ok_button().pressed.emit()
	await _settle()
	_check(ColorNames.revision == rev and FileAccess.get_file_as_bytes(table_file) == table,
		"同名同セルでも再読込前の古い確認を拒否")
	if is_instance_valid(prompt):
		prompt.hide()
		await _settle()
	prompt = await _ask(switch, 8)
	if prompt == null:
		board.free()
		return
	# Another writer can replace the shared file without updating this process's static cache.
	var relocated := {LABEL: Color.GREEN, SECOND: Color.RED}
	_check(ColorNames.write_file(table_file, relocated) == OK, "隔離共有表の外部更新を用意")
	prompt.get_ok_button().pressed.emit()
	await _settle()
	_check(ColorNames.read_file(table_file) == relocated and ColorNames.lookup(LABEL) == Color.RED
		and ColorNames.revision == rev and is_instance_valid(prompt) and prompt.visible,
		"古い確認は外部更新を上書きせず、成功扱いにしない")
	if is_instance_valid(prompt):
		prompt.hide()
		await _settle()
	_check(ColorNames.write_file(table_file, {LABEL: Color.RED, SECOND: Color.RED}) == OK
		and FileAccess.get_file_as_bytes(table_file) == table, "隔離共有表だけ当初値に戻す")
	switch.names_path = table_dir.path_join("another-table.json")
	await _disabled(switch, 8, "選んだパレットと実行中の色名表が違う場合は同期しない")
	switch.names_path = table_file
	_check(ColorNames.path == table_file and ColorNames.revision == rev
		and not FileAccess.file_exists(table_dir.path_join("another-table.json")), "別表を開いたり上書きしたりしない")
	prompt = await _ask(switch, 8)
	if prompt == null:
		board.free()
		return
	if OS.has_feature("linux") and OS.get_environment("VAHREN_PALETTE_PERMISSION_CHECK") == "1":
		var mode := FileAccess.get_unix_permissions(table_dir)
		var read_mode := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_EXECUTE_OWNER
		var applied := FileAccess.set_unix_permissions(table_dir, read_mode)
		_check(applied == OK, "隔離テストのディレクトリだけ書込不可")
		if applied == OK:
			prompt.get_ok_button().pressed.emit()
			await _settle()
			var restored := FileAccess.set_unix_permissions(table_dir, mode)
			_check(restored == OK, "隔離テストの許可状態を元に戻す")
			_check(is_instance_valid(prompt) and prompt.visible and prompt.dialog_text.contains("保存できませんでした"),
				"共有表保存失敗で成功扱いにしない")
			_check(ColorNames.revision == rev and FileAccess.get_file_as_bytes(table_file) == table
				and FileAccess.get_file_as_bytes(palette_file) == palette, "書込エラー後は表・改訂・パレット不変")
			write_failure += 1
		if is_instance_valid(prompt):
			prompt.hide()
			await _settle()
		prompt = await _ask(switch, 8)
		if prompt == null:
			board.free()
			return
	prompt.get_ok_button().pressed.emit()
	await _settle()
	_check(not is_instance_valid(prompt) or not prompt.visible, "明示更新の確定で閉じる")
	_check(ColorNames.revision == rev + 1 and ColorNames.lookup(LABEL) == Color.BLUE
		and ColorNames.lookup(SECOND) == Color.RED, "改訂は一度、同じRGBの別名を書き換えない")
	var reloaded := SceneFile.read_scene(before)
	var named: String = reloaded.tracks[0].properties.text
	_check(_ink(named) == "0000ff" and _ink(editor.text) == "0000ff"
		and _ink("<#ff0000>HEX") == "ff0000" and _ink("<#別名>別タグ") == "ff0000"
		and await _hint(editor) == "0000ff", "同じ表の保存済み作品・編集中・入力候補だけ名前で新しい色を解決")
	_check(ColorNames.read_file(table_file) == {LABEL: Color.BLUE, SECOND: Color.RED}
		and FileAccess.get_file_as_bytes(palette_file) == palette, "実共有表の一件だけ保存、パレット不変")
	_check(SceneFile.write_scene(after, SceneFile.snapshot(board.shot, "共有プリセットの比較"))
		and FileAccess.get_file_as_bytes(before) == FileAccess.get_file_as_bytes(after)
		and board.shot == shot and board.get_edit_history() == history, "保存済み本文の生バイト、編集中作品と履歴は不変")
	await _disabled(switch, 8, "更新して同じ値になったマスは実行不能")
	await _disabled(switch, 63, "名前なしのマスは実行不能")
	board.free()
	await _settle()
