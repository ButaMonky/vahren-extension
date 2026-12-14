# #1644 保存直前の式が通常の Enter と同じ結果になるか、別名保存の取消を含めて検査する。
# 合成した2本のテキスト帯だけを使い、保存先は試験ごとに新設した user:// 配下に限定する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const TrackBar := preload("res://scripts/strategy/cutscene_track_bar.gd")

var _folder := ""
var _passed := 0
var _failed := 0


# ウィンドウや自動読み込みが揃ってから始める。
func _initialize() -> void:
	_run.call_deferred()


# 直接入力と保存窓が落ち着くのを待つ。
func _settle() -> void:
	for i in 4:
		await process_frame


# 失敗時にどの経路で違ったかを記録する。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: ", label)


# 実際のショートカット配送と同じく、押下と解放をウィンドウへ送る。
func _key(code: int, character := 0, ctrl := false, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.keycode = code
		event.unicode = character if down else 0
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		root.push_input(event, true)


# 中央の値をクリックし、欄の通常操作で全選択になってから文字を打つ。
func _click_value(row: TrackBar) -> void:
	var at: Vector2 = row.bar.get_global_transform_with_canvas() * (row.bar.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = at
		click.global_position = at
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
		await process_frame
	await _settle()


# 作品を新規作成し、倍率の異なる2帯を置く。実作品や見本データには依存しない。
func _fixture() -> Author:
	var doc := Author.new()
	doc.begin_new()
	doc.data.map_image = ""
	var shot := {"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "a", "kind": "text", "layer": 1, "start": 0.0, "end": 5.0,
			"properties": {"text": "A", "scale": 1.0}},
		{"id": "b", "kind": "text", "layer": 2, "start": 0.0, "end": 5.0,
			"properties": {"text": "B", "scale": 0.75}}]}
	doc.data.events = [{"id": "test", "name": "数式保存の試験", "start": "start", "nodes": [
		{"id": "start", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]}]
	return doc


# 読み込みの成功だけでなく、対象帯以外も含めた作品全体の一致を調べる。
func _matches(path: String, expected: Dictionary) -> bool:
	var saved := Author.new()
	return FileAccess.file_exists(path) and saved.open(path) == OK and saved.data == expected


# 別名保存窓を1回だけ操作する。出力先が隔離フォルダーでなければ中断する。
func _save_as(editor: Editor, dest: String, cancel: bool, label: String) -> bool:
	var dialog: FileDialog
	for child in editor.get_children():
		if child is FileDialog and child.visible and child.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
			dialog = child
	var shown := dialog != null and dialog.current_dir.simplify_path() == _folder.simplify_path()
	_check(shown and not FileAccess.file_exists(dest), label + " 別名保存窓")
	if not shown or FileAccess.file_exists(dest):
		return false
	if cancel:
		dialog.get_cancel_button().pressed.emit()
	else:
		dialog.current_file = dest.get_file()
		await _settle()
		if dialog.current_path.simplify_path() != dest.simplify_path() or FileAccess.file_exists(dest):
			_check(false, label + " 保存先の不一致")
			return false
		dialog.get_ok_button().pressed.emit()
	await _settle()
	_check(not is_instance_valid(dialog), label + " 保存窓を閉じる")
	return true

# 入力を実際の欄に送り、保存前後の値・履歴・対象外の帯を確認する。
func _verify(tag: String, text: String, finish: int, want: float, save_as := false, cancel := false) -> void:
	var path := _folder.path_join(tag + ".json")
	var dest := _folder.path_join(tag + "_copy.json")
	var doc := _fixture()
	if FileAccess.file_exists(path) or doc.save(path) != OK:
		_check(false, tag + " 原本作成")
		return
	var original := FileAccess.get_sha256(path)
	var editor := Editor.new()
	editor.initial_data = doc.data.duplicate(true)
	root.add_child(editor)
	await _settle()
	editor._load(path)
	await _settle()
	var events := editor._open_events("test", "start", 0, 1.0)
	await _settle()
	var board: Board = events._shot
	var before := editor.doc.data.duplicate(true)
	var expected := before.duplicate(true)
	expected.events[0].nodes[0].shot.tracks[0].properties.scale = want
	var row: TrackBar = board._property_rows.scale.input
	var field := row.get_line_edit()
	var history := 0 if want == 1.0 else 1
	_check(editor._path == path and not editor._dirty and board.selected == 0
		and board.get_edit_history().position == 0 and is_equal_approx(row.value, 100.0)
		and before.events[0].nodes[0].shot.tracks[1].properties.scale == 0.75, tag + " 初期状態")
	var changes: Array[float] = []
	row.value_changed.connect(func(v: float) -> void: changes.append(v))
	await _click_value(row)
	for character in text:
		_key(character.unicode_at(0), character.unicode_at(0))
	await _settle()
	var typing := field.has_focus() and row.editing and field.text == text
	_check(typing and editor.doc.data == before and changes.is_empty(), tag + " 入力中")
	if not typing:
		print("入力確認: ", field.text, " focus=", field.has_focus(), " editing=", row.editing)
		editor.free()
		return
	if finish != 0:
		_key(finish)
		await _settle()
	var files_before := DirAccess.get_files_at(_folder)
	_key(KEY_S, 0, true, save_as)
	await _settle()
	if save_as:
		_check(editor.doc.data == expected and editor._dirty and editor._path == path
			and FileAccess.get_sha256(path) == original, tag + " 窓を開いた時点で確定・原本不変")
		if not await _save_as(editor, dest, cancel, tag):
			editor.free()
			return
		_check(_matches(path, before) and FileAccess.get_sha256(path) == original, tag + " 原本不変")
	_check(editor.doc.data == expected and board.selected == 0
		and is_equal_approx(board._property_rows.scale.input.value, want * 100.0), tag + " 画面・両帯")
	_check(board.get_edit_history().position == history and changes.size() == history, tag + " 履歴と通知の回数")
	if cancel:
		_check(DirAccess.get_files_at(_folder) == files_before and editor._path == path and editor._dirty,
			tag + " 取消後も未保存・新規出力なし")
		var undone := board.undo_edit()
		await _settle()
		_check(undone and editor.doc.data == before and not editor._dirty
			and board.get_edit_history().position == 0 and FileAccess.get_sha256(path) == original, tag + " Undo 1回")
	else:
		var saved_path := dest if save_as else path
		_check(editor._path == saved_path and not editor._dirty and editor._status.text.begins_with("保存しました"),
			tag + " 保存済み表示")
		_check(_matches(saved_path, expected), tag + " 厳格再読込・両帯")
	editor.free()
	await _settle()


# 直接保存を通常の Enter 確定・取消、数値、無効な式と比べる。
func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://formula-save-%d" % Time.get_ticks_usec())
	if DirAccess.dir_exists_absolute(_folder) or DirAccess.make_dir_recursive_absolute(_folder) != OK:
		quit(2)
		return
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	await _verify("enter", "5^3", KEY_ENTER, 1.25)
	await _verify("direct", "5^3", 0, 1.25)
	await _verify("escape", "5^3", KEY_ESCAPE, 1.0)
	await _verify("plain", "125", 0, 1.25)
	await _verify("invalid", "5**3", 0, 1.0)
	await _verify("cancel", "5^3", 0, 1.25, true, true)
	await _verify("copy", "5^3", 0, 1.25, true)
	print("#1644 数式入力中の保存　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
