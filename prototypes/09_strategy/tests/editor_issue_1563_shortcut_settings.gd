# #1563 「ショートカットキーの設定」：既定のキーが今までどおり動くこと、変えたキー・消したキー、重なりの注意、保存を確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Shortcuts := preload("res://scripts/strategy/cutscene_shortcuts.gd")
const FRAME := 1.0 / 60.0

var passed := 0
var failed := 0
var board: Board


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for i in 3:
		await process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _event(text: String) -> InputEventKey:
	var code := OS.find_keycode_from_string(text)
	var event := InputEventKey.new()
	event.keycode = code & KEY_CODE_MASK
	event.shift_pressed = code & KEY_MASK_SHIFT != 0
	event.ctrl_pressed = code & KEY_MASK_CTRL != 0
	event.alt_pressed = code & KEY_MASK_ALT != 0
	event.pressed = true
	return event


# タイムラインにフォーカスを置いて、ルート窓へキーを届ける（実際の入力と同じ経路）。
func _key(text: String, target: Viewport = null) -> void:
	(target if target else root).push_input(_event(text), true)


func _layer() -> int:
	return int(board.shot.tracks[0].layer)


func _tracks() -> int:
	return board.shot.tracks.size()


# P／Shift＋P は中間点の追加・削除（#1645 で AviUtl2 と同じに戻った）。
func _keys() -> int:
	return board._current().get("midpoints", []).size()


func _reset_shot() -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "name": "A", "layer": 2, "kind": "text", "start": 0.0, "end": 4.0, "properties": {"text": "A", "x": 960.0, "y": 540.0}}]})
	board.select_track(0)
	board.channel = "x"
	board.pause()
	board.seek(1.0)
	board._timeline.grab_focus()


# 既定のキーで、#1502 までと同じ操作になる。
func _defaults() -> void:
	_reset_shot()
	_key("Right")
	_check(is_equal_approx(board.time, 1.0 + FRAME), "→で1コマ進む")
	_key("Left")
	_check(is_equal_approx(board.time, 1.0), "←で1コマ戻る")
	_key("PageDown")
	_check(is_equal_approx(board.time, 1.0 + FRAME * 5), "Page Downで5コマ進む")
	_key("PageUp")
	_check(is_equal_approx(board.time, 1.0), "Page Upで5コマ戻る")
	_key("End")
	_check(is_equal_approx(board.time, 8.0), "Endで末尾")
	_key("Home")
	_check(is_zero_approx(board.time), "Homeで先頭")
	board.seek(1.0)
	_key("Ctrl+Space")
	_check(board._playing, "Ctrl+Spaceで再生")
	_key("Ctrl+Space")
	_check(not board._playing, "Ctrl+Spaceで一時停止")
	_key("Space")
	_check(board._playing, "Spaceで再生")
	_key("Space")
	_check(not board._playing, "Spaceで停止")
	board.seek(1.0)
	var keys := _keys()
	_key("P")
	_check(_keys() == keys + 1, "Pで中間点を追加")
	_key("Shift+P")
	_check(_keys() == keys, "Shift+Pで中間点を削除")
	_key("Ctrl+Z")
	_check(_keys() == keys + 1, "Ctrl+Zで戻す")
	_key("Ctrl+Shift+Z")
	_check(_keys() == keys, "Ctrl+Shift+Zでやり直す")
	_key("Ctrl+Z")
	_key("Ctrl+Y")
	_check(_keys() == keys, "Ctrl+Yでやり直す")
	_key("S")
	_check(_tracks() == 2, "Sで分割")
	_key("Ctrl+Z")
	_check(_tracks() == 1, "分割を戻す")
	board.select_track(0)
	board._timeline.grab_focus()
	_key("Ctrl+Up")
	_check(_layer() == 1, "Ctrl+↑で上の段へ")
	_key("Ctrl+Down")
	_check(_layer() == 2, "Ctrl+↓で下の段へ")


# 割り当てを変えると新しいキーで動き、元のキーでは動かない。
func _reassigned() -> void:
	var map := Shortcuts.bindings()
	map["オブジェクトを分割"] = ["Q", ""]
	map["次のフレームに移動"] = ["J", "F8"]
	map["オブジェクトを上のレイヤーに移動"] = ["U", ""]
	map["元に戻す"] = ["", ""]
	map["プレビュー再生・停止"] = ["K", ""]
	_check(Shortcuts.conflicts(map).is_empty(), "重なりのない割り当て")
	_check(Shortcuts.save(map), "割り当てを保存")
	_check(Shortcuts.matches("オブジェクトを分割", _event("Q")) and not Shortcuts.matches("オブジェクトを分割", _event("S")), "matchesは今の割り当てを見る")
	_reset_shot()
	_key("S")
	_check(_tracks() == 1, "元のSでは分割しない")
	_key("Q")
	_check(_tracks() == 2, "新しいQで分割")
	board.select_track(0)
	board._timeline.grab_focus()
	_key("Ctrl+Z")
	_check(_tracks() == 2 and board.can_undo_edit(), "消したCtrl+Zでは戻さない")
	_key("Right")
	_check(is_equal_approx(board.time, 1.0), "元の→では進まない")
	_key("J")
	_check(is_equal_approx(board.time, 1.0 + FRAME), "新しいJで進む")
	_key("F8")
	_check(is_equal_approx(board.time, 1.0 + FRAME * 2), "予備のF8で1コマ進む")
	_key("Left")
	_check(is_equal_approx(board.time, 1.0 + FRAME), "ほかの操作の←はそのまま")
	_key("Space")
	_check(not board._playing, "消したSpaceでは再生しない")
	_key("K")
	_check(board._playing, "Kで再生")
	_key("Ctrl+Space")
	_check(not board._playing, "Ctrl+Spaceはそのまま")
	_key("Ctrl+Up")
	_check(_layer() == 2, "元のCtrl+↑では段を移さない")
	_key("U")
	_check(_layer() == 1, "新しいUで上の段へ")
	# 文字の入力欄では、変えたキーも文字として入る。
	var input := LineEdit.new()
	board.add_child(input)
	input.grab_focus()
	var event := _event("Q")
	event.unicode = 113
	root.push_input(event, true)
	_check(input.text == "q" and _tracks() == 2, "入力欄ではQを文字として扱う")
	input.free()


func _file_round_trip() -> void:
	var config := ConfigFile.new()
	_check(config.load(Shortcuts.path) == OK, "設定ファイルを読める")
	_check(config.get_section_keys("keys").size() == 5, "既定と違う操作だけを保存")
	var saved := Shortcuts.bindings()
	Shortcuts.load_settings()
	_check(Shortcuts.bindings() == saved, "読み直しても同じ割り当て")
	config.set_value("keys", "オブジェクトを分割", ["Shift+Ctrl+Q", ""])
	config.set_value("keys", "存在しない操作", ["X", ""])
	config.set_value("keys", "先頭のフレームに移動", "壊れた値")
	config.save(Shortcuts.path)
	Shortcuts.load_settings()
	var map := Shortcuts.bindings()
	_check(map["オブジェクトを分割"] == ["Ctrl+Shift+Q", ""] and not map.has("存在しない操作") and map["先頭のフレームに移動"] == ["Home", ""],
		"書き方をそろえ、知らない操作と壊れた値は無視")


# 設定メニューから画面を開き、欄をクリックしてキーを押す。
func _dialog() -> void:
	Shortcuts.save(Shortcuts.defaults())
	var bar := board.find_child("StoryMainMenu", true, false)
	var settings: PopupMenu = bar.get_child(3).get_popup()
	var index := settings.get_item_index(41430)
	_check(index >= 0 and settings.get_item_text(index) == "ショートカットキーの設定", "設定メニューにショートカットキーの設定")
	settings.about_to_popup.emit()
	_check(not settings.is_item_disabled(index), "ショートカットキーの設定を選べる")
	settings.index_pressed.emit(index)
	await _settle()
	var dialog := board.get_node_or_null(^"StoryShortcutDialog") as ConfirmationDialog
	_check(dialog != null and dialog.visible, "画面を開く")
	if dialog == null:
		return
	_check(dialog.cell("オブジェクトを分割", 0).text == "S" and dialog.cell("やり直し", 1).text == "Ctrl+Y", "既定のキーを表示")
	_check(dialog.cell("プレビュー再生・停止",0).text == "Space" and dialog.cell("プレビュー再生・一時停止",0).text == "Ctrl+Space", "実画面で再生の2行を確認")
	if OS.get_environment("VAHREN_BAND_CAPTURE"):
		var scroll := dialog.rows.get_parent() as ScrollContainer
		scroll.scroll_vertical = int(dialog.cell("プレビュー再生・停止",0).position.y) - 70
		await _settle()
		root.get_texture().get_image().save_png(OS.get_environment("VAHREN_BAND_CAPTURE"))
		scroll.scroll_vertical = 0
		await _settle()
	var split: Button = dialog.cell("オブジェクトを分割", 0)
	split.grab_focus()
	split.pressed.emit()
	_check(split.text == dialog.WAITING, "欄をクリックするとキーを待つ")
	_key("Shift", dialog)
	_check(split.text == dialog.WAITING, "Shiftだけでは決めない")
	_key("Ctrl+Q", dialog)
	_check(split.text == "Ctrl+Q" and dialog.map["オブジェクトを分割"][0] == "Ctrl+Q", "押したキーを割り当てる")
	# 重なり：分割に P を付けると「キーを追加」と重なる。
	split.pressed.emit()
	_key("P", dialog)
	_check(dialog.warning.text.contains("「P」") and dialog.warning.text.contains("オブジェクトを分割"), "重なりを注意する")
	dialog.get_ok_button().pressed.emit()
	await _settle()
	_check(dialog.visible and Shortcuts.bindings()["オブジェクトを分割"] == ["S", ""], "重なったままは決定できない")
	# Delete で消す、ボタンで消す。
	split.pressed.emit()
	_key("Delete", dialog)
	_check(split.text == dialog.NONE and dialog.warning.text.is_empty(), "Deleteで消すと重なりも消える")
	var spare: Button = dialog.cell("やり直し", 1)
	spare.pressed.emit()
	dialog.clear_button.pressed.emit()
	_check(dialog.map["やり直し"] == ["Ctrl+Shift+Z", ""], "キーを消すボタン")
	# 初期化で既定に戻す（保存は決定のとき）。
	dialog.custom_action.emit(&"reset")
	_check(dialog.map == Shortcuts.defaults() and split.text == "S", "初期化で既定に戻す")
	split.pressed.emit()
	_key("F9", dialog)
	dialog.get_cancel_button().pressed.emit()
	await _settle()
	_check(not dialog.visible and Shortcuts.bindings()["オブジェクトを分割"] == ["S", ""], "キャンセルでは保存しない")
	Shortcuts.open_dialog(board)
	await _settle()
	split.grab_focus()
	split.pressed.emit()
	_key("F9", dialog)
	dialog.get_ok_button().pressed.emit()
	await _settle()
	_check(not dialog.visible and Shortcuts.bindings()["オブジェクトを分割"] == ["F9", ""], "決定で保存")
	_reset_shot()
	_key("F9")
	_check(_tracks() == 2, "画面で変えたF9で分割")


func _playback_keys() -> void:
	var stop := "プレビュー再生・停止"
	var pause := "プレビュー再生・一時停止"
	var map := Shortcuts.defaults()
	_check(map[stop] == ["Space",""] and map[pause] == ["Ctrl+Space",""], "停止と一時停止を別の行に表示")
	map[stop] = ["F5","F6"]
	map[pause] = ["F7","F8"]
	Shortcuts.save(map)
	Shortcuts.load_settings()
	for command: String in [stop,pause]:
		for key: String in map[command]:
			_reset_shot()
			_key(key)
			_check(board._playing, key+" で再生開始")
			board._process(0.5)
			_key(key)
			var expected := 1.0 if command == stop else 1.5
			_check(not board._playing and is_equal_approx(board.time,expected), key+" "+command+"の位置")
	_reset_shot()
	for key in ["Space","Ctrl+Space"]:
		_key(key)
		_check(not board._playing,key+" の割り当てを解除")
	Shortcuts.save(Shortcuts.defaults())


func _run() -> void:
	Shortcuts.path = "user://test_issue_1563_shortcuts_%d.cfg" % Time.get_ticks_usec()
	Shortcuts.load_settings()
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	_check(Shortcuts.bindings() == Shortcuts.defaults(), "ファイルがなければ既定")
	_check(Shortcuts.translate(_event("S")).keycode == KEY_S, "既定のキーはそのまま")
	_check(Shortcuts.conflicts(Shortcuts.defaults()).is_empty(), "既定のキーは重ならない")
	var doubled := Shortcuts.defaults()
	doubled["オブジェクトを分割"] = ["P", ""]
	_check(Shortcuts.conflicts(doubled) == {"P": ["オブジェクトを分割", "オブジェクトの中間点を追加"]}, "重なりを見つける")
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reset_shot()
	await _settle()
	_defaults()
	_reassigned()
	_file_round_trip()
	_playback_keys()
	await _dialog()
	board.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Shortcuts.path))
	_check(not FileAccess.file_exists(Shortcuts.path), "試験の設定ファイルを消す")
	print("ショートカットキーの設定 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
