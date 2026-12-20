# 既存3メニューの割当て表示と、もともとの実行経路を独立に確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Keys := preload("res://scripts/strategy/cutscene_shortcuts.gd")
const BandMenu := preload("res://scripts/strategy/cutscene_band_menu.gd")
const PreviewMenu := preload("res://scripts/strategy/cutscene_preview_context.gd")
const SPLIT := "オブジェクトを分割"
const PLAY := "プレビュー再生・一時停止"
var passed := 0
var failed := 0
var board: Board

func _initialize() -> void:
	_run.call_deferred()

func _settle() -> void:
	for i: int in 4:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)

func _find(menu: PopupMenu, label: String) -> Array:
	for i: int in menu.item_count:
		if menu.get_item_text(i) == label:
			return [menu, i]
		var child: PopupMenu = menu.get_item_submenu_node(i)
		if child != null:
			var hit := _find(child, label)
			if not hit.is_empty():
				return hit
	return []

func _main(label: String) -> Array:
	var bar := board.find_child("StoryMainMenu", true, false)
	for child: Node in bar.get_children():
		if child is MenuButton:
			var hit := _find(child.get_popup(), label)
			if not hit.is_empty():
				return hit
	return []

func _key(text: String) -> InputEventKey:
	var code: int = OS.find_keycode_from_string(text)
	var event := InputEventKey.new()
	event.keycode = code & KEY_CODE_MASK
	event.ctrl_pressed = (code & KEY_MASK_CTRL) != 0
	event.shift_pressed = (code & KEY_MASK_SHIFT) != 0
	event.alt_pressed = (code & KEY_MASK_ALT) != 0
	event.meta_pressed = (code & KEY_MASK_META) != 0
	event.pressed = true
	return event

func _shown(row: Array) -> String:
	if row.is_empty():
		return "NO_ROW"
	var menu: PopupMenu = row[0]
	var i: int = row[1]
	var shortcut := menu.get_item_shortcut(i)
	if shortcut != null:
		return shortcut.get_as_text()
	var raw := menu.get_item_accelerator(i)
	return OS.get_keycode_string(raw) if raw != KEY_NONE else ""

func _inspect(context: String, label: String, row: Array, expected: String) -> void:
	_check(not row.is_empty(), context+" row available")
	if row.is_empty():
		return
	var menu: PopupMenu = row[0]
	var index: int = row[1]
	_check(menu.get_item_text(index) == label, context + "の項目名")
	_check(_shown(row) == expected, context + "の右欄：期待「" + expected + "」、実測「" + _shown(row) + "」")
	_check(menu.get_item_accelerator(index) == KEY_NONE, context + "は既存の実行にキーを重複登録しない")
	if not expected.is_empty():
		var activations: Array[int] = []
		menu.index_pressed.connect(func(i: int) -> void: activations.append(i), CONNECT_ONE_SHOT)
		_check(not menu.activate_item_by_event(_key(expected)) and activations.is_empty(), context + "の表示から発火しない")


# 実メニューを同じ窓で開き直し、主副・解除が前回の表示を残さないことを調べる。
func _triplet(name: String, split_key: String, play_key: String, split_disabled := false) -> void:
	var top := _main(SPLIT)
	if not top.is_empty():
		var main_popup: PopupMenu = top[0]
		main_popup.popup()
		await _settle()
		_inspect(name + " 上部", SPLIT, top, split_key)
		_check(main_popup.is_item_disabled(top[1]) == split_disabled, name + "の上部分割の有効状態")
		main_popup.hide()
		await _settle()
	else:
		_check(false, name + "で上部の分割が見つかる")
	var band := BandMenu.build(board, 0, board.time)
	board._panel_layout.add_child(band)
	band.popup()
	await _settle()
	var band_split := _find(band, "分割")
	_inspect(name + " 帯", "分割", band_split, split_key)
	if not band_split.is_empty():
		_check(band.is_item_disabled(band_split[1]) == split_disabled, name + "の帯分割の有効状態")
	band.free()
	await _settle()
	PreviewMenu._open_transport(board)
	await _settle()
	var preview := board.find_child("StoryPanelMenu", true, false) as PopupMenu
	var play := _find(preview, "再生") if preview != null else []
	_inspect(name + " プレビュー", "再生", play, play_key)
	if preview != null:
		var stop := _find(preview, "停止")
		_check(not stop.is_empty() and _shown(stop).is_empty(), name + "は対象外の停止に表示しない")
		_check(not play.is_empty() and not preview.is_item_disabled(play[1]), name + "の再生が有効")
		preview.hide()
		await _settle()


func _send(key: String) -> void:
	for down: bool in [true, false]:
		var event := _key(key)
		event.physical_keycode = event.keycode
		event.pressed = down
		root.push_input(event, true)


# 表示は実キーの編集を増やさず、従来の項目選択シグナルを残す。
func _execution(before: Dictionary, position: int) -> void:
	var bindings := Keys.defaults()
	bindings[SPLIT] = ["F9", ""]
	bindings[PLAY] = ["F10", ""]
	Keys._bindings = bindings
	board._timeline.grab_focus()
	await _settle()
	_send("S")
	await _settle()
	_check(board.shot == before and board.get_edit_history().position == position, "旧Sは追加の編集をしない")
	_send("F9")
	await _settle()
	_check(board.shot.tracks.size() == 2 and board.get_edit_history().position == position + 1, "再割当の実入力は帯を1回だけ分割")
	_check(board.undo_edit() and board.shot == before, "1回の取消で戻る")
	board.select_track(0)
	board.seek(0.75)
	board._timeline.grab_focus()
	await _settle()
	_send("F10")
	_check(board._playing, "再割当の実入力で再生が始まる")
	board.pause()
	board.seek(0.75)
	await _settle()
	var top := _main(SPLIT)
	if not top.is_empty():
		var original_position: int = board.get_edit_history().position
		(top[0] as PopupMenu).index_pressed.emit(top[1])
		await _settle()
		_check(board.shot.tracks.size() == 2 and board.get_edit_history().position == original_position + 1,
			"通常項目の選択シグナルで1回だけ編集")
		_check(board.undo_edit() and board.shot == before, "通常項目の1回の取消で戻る")
	else:
		_check(false, "通常項目の分割を選択できる")


func _run() -> void:
	var loaded := Keys._loaded
	var bindings := Keys._bindings
	Keys._bindings = Keys.defaults()
	Keys._loaded = true
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var logical := Vector2i(1366, 768) if "--small" in OS.get_cmdline_user_args() else Vector2i(1920, 1080)
	root.size = logical
	root.content_scale_size = logical
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
		{"id":"a", "name":"A", "layer":1, "kind":"text", "start":0.0, "end":3.0, "properties":{"text":"A", "x":960.0, "y":540.0}}]})
	board.select_track(0)
	board.seek(0.75)
	await _settle()
	var before := board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history().duplicate(true)
	var at: float = board.time
	await _triplet("既定", "S", "Ctrl+Space")
	Keys._bindings[SPLIT] = ["Ctrl+Shift+F9", "F9"]
	Keys._bindings[PLAY] = ["Alt+F10", "Shift+F7"]
	_check(Keys.matches(SPLIT, _key("Ctrl+Shift+F9")) and Keys.matches(PLAY, _key("Alt+F10")), "複合キーは既存の操作設定にも一致")
	await _triplet("主割当", "Ctrl+Shift+F9", "Alt+F10")
	Keys._bindings[SPLIT] = ["", "F7"]
	Keys._bindings[PLAY] = ["", "Ctrl+F8"]
	await _triplet("副割当", "F7", "Ctrl+F8")
	Keys._bindings[SPLIT] = ["", ""]
	Keys._bindings[PLAY] = ["", ""]
	await _triplet("解除", "", "")
	_check(board.shot == before and board.time == at and board.get_edit_history() == history, "表示のみで作品・時刻・履歴が変わらない")
	Keys._bindings = Keys.defaults()
	board.seek(4.0)
	await _settle()
	await _triplet("帯の範囲外", "S", "Ctrl+Space", true)
	board.seek(0.75)
	await _execution(before, history.position)
	_check(root.content_scale_size == logical, "試験の論理寸法を途中で変えていない")
	board.free()
	Keys._bindings = bindings
	Keys._loaded = loaded
	print("メニュー右側の割当て 成功 ", passed, " 失敗 ", failed, " 論理寸法 ", root.content_scale_size)
	quit(int(failed > 0))
