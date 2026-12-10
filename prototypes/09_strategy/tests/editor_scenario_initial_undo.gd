# イベント編集で、初期表示を取り消して既存の本文が消えないことを確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Data := preload("res://scripts/data_loader.gd")
const TEXTS: Array[String] = ["会話の先頭\n「夜明け」", "質問の先頭\n分岐を選ぶ？", "出撃前の先頭\n第一陣へ", "結末の先頭\n作戦成功。"]

var _ok: int = 0
var _ng: int = 0

func _initialize() -> void:
	_run.call_deferred()

# 失敗箇所を特定できる短い出力を残す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG ", label)
	return ok

# 実エディターから対象場面の長文欄を探す。
func _field(editor: Control, index: int, wanted: String) -> TextEdit:
	editor.select_node(index)
	await process_frame
	for item: Node in editor._fields.find_children("*", "TextEdit", true, false):
		var field: TextEdit = item as TextEdit
		if field.text == wanted:
			return field
	return null

# ウィンドウ内にだけキー入力を送り、OS側のクリップボードや入力設定に触れない。
func _key(code: Key, ctrl: bool, unicode_value: int = 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.unicode = unicode_value
		event.pressed = down
		root.push_input(event, true)
		await process_frame

# 画面と作業中のデータがともに期待値かを確かめる。
func _same(field: TextEdit, node: Dictionary, wanted: String) -> bool:
	return field.text == wanted and node.get("text") == wanted

# 4種類の本文と、別プロジェクトファイルへの保存を一続きで検査する。
func _run() -> void:
	var project: Dictionary = Data.load_json("res://data/strategy/rebuilt_pass.json")
	project.intro_events = {}
	project.events = [{"id": "undo_test", "name": "本文Undo試験", "start": "choose", "nodes": [
		{"id": "talk", "kind": "dialogue", "text": TEXTS[0], "speaker": "A", "next": "ending"},
		{"id": "choose", "kind": "choice", "text": TEXTS[1], "options": [{"label": "はい", "value": "yes", "next": "fight"}]},
		{"id": "fight", "kind": "battle", "base": project.bases[0].id, "text": TEXTS[2], "objective": "占領", "win": "ending", "lose": "ending"},
		{"id": "ending", "kind": "end", "text": TEXTS[3]}]}]
	var editor: Control = Editor.new()
	editor.scenario = project
	root.add_child(editor)
	await process_frame
	var nodes: Array = project.events[0].nodes
	var expected: Array[String] = TEXTS.duplicate()
	for i: int in TEXTS.size():
		var label := "欄%d" % i
		var field := await _field(editor, i, TEXTS[i])
		if not _check(field != null, label + "を開く"):
			continue
		field.grab_focus()
		await _key(KEY_Z, true)
		var node: Dictionary = nodes[i]
		_check(_same(field, node, TEXTS[i]), label + "は未編集Undoで変化しない")
		field.set_caret_line(field.get_line_count() - 1)
		field.set_caret_column(field.get_line(field.get_line_count() - 1).length())
		await _key(KEY_X, false, "追".unicode_at(0))
		expected[i] += "追"
		_check(_same(field, node, expected[i]), label + "への確定文字入力")
		await _key(KEY_Z, true)
		_check(_same(field, node, TEXTS[i]), label + "の通常Undo")
		await _key(KEY_Y, true)
		_check(_same(field, node, expected[i]), label + "の通常Redo")
		editor.select_node((i + 1) % TEXTS.size())
		await process_frame
		field = await _field(editor, i, expected[i])
		if _check(field != null, label + "へ戻る"):
			field.grab_focus()
			await _key(KEY_Z, true)
			_check(_same(field, node, expected[i]), label + "は再表示で以前の履歴を持ち込まない")
		for j: int in TEXTS.size():
			if j != i:
				_check(nodes[j].get("text") == expected[j], label + "の操作が別欄%dに波及しない" % j)
	var path := "user://editor_scenario_initial_undo_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(not FileAccess.file_exists(path), "保存先は一意")
	var writer := Document.new()
	writer.data = project
	var saved: Error = writer.save(path)
	var reader := Document.new()
	var opened: Error = reader.open(path) if saved == OK else ERR_CANT_OPEN
	if _check(saved == OK and opened == OK, "別名保存を別文書として厳格に再読込"):
		var restored: Array = reader.data.events[0].nodes
		for i: int in TEXTS.size():
			_check(restored[i].get("text") == expected[i], "再読込結果の欄%dが一致" % i)
	editor.queue_free()
	await process_frame
	print("INITIAL_UNDO_DONE PASS=%d FAIL=%d" % [_ok, _ng])
	quit(int(_ng != 0))
