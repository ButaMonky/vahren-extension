# 検査結果を作った後で選択肢が動いても、行き先を直す欄を取り違えない。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var first := {"label": "出撃", "value": "first", "next": "missing"}
	var second := {"label": "出撃", "value": "second", "next": "missing"}
	var choices: Array = [first, second]
	editor.doc.data.events = [{"id": "start", "name": "門", "start": "choice", "nodes": [
		{"id": "choice", "title": "出発", "text": "どうしますか？", "kind": "choice", "options": choices},
		{"id": "end", "kind": "end", "title": "終了", "text": ""}]}]
	editor.doc.data.intro_events = {"blue": "start", "red": "start"}
	_check(Menu.press_item(editor, "作品の検査…"), "通常の作品検査を開く")
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var rows := _rows(list)
	if _check(rows.size() == 2, "同名でも欠落が2行出る"):
		await _repair_and_remove(editor, list, rows, choices, first, second)
	editor.free()
	print("選択肢の参照修復　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 診断を保持したまま編集中の行を移し、今の並びにある入力欄を使う。
func _repair_and_remove(editor: Control, list: ItemList, rows: Array[int], choices: Array,
		first: Dictionary, second: Dictionary) -> void:
	var old_first: Dictionary = list.get_item_metadata(rows[0])
	var old_second: Dictionary = list.get_item_metadata(rows[1])
	var workspace = editor._open_events("start", "choice")
	var mover := workspace._fields.get_node_or_null("EventChoiceMove1/Down") as Button
	if not _check(mover != null and not mover.disabled, "実際の選択肢編集で下へ動かせる"):
		return
	mover.pressed.emit()
	_close(workspace)
	await process_frame
	_check(is_same(choices[1], first) and is_same(list.get_item_metadata(rows[0]), old_first),
		"下へ移動しても開いていた検査行は元の順のまま")
	_go(list, rows[0])
	await process_frame
	await process_frame
	var events := editor.get_child(editor.get_child_count() - 1)
	var picker := events.find_child("EventChoiceDestination2", true, false) as OptionButton
	if not _check(picker != null and picker.has_focus(), "古い1行目から現在の2行目へ移る"):
		return
	for index in picker.item_count:
		if picker.get_item_text(index).ends_with("終了"):
			picker.select(index)
			picker.item_selected.emit(index)
			break
	_check(first.next == "end" and second.next == "missing", "選んだ1行だけが直る")
	var fresh := Inspector.inspect(editor.doc.data)
	_check(Inspector.current_issue(fresh, old_first).is_empty() and not Inspector.current_issue(fresh, old_second).is_empty(),
		"再検査では直した行だけが消える")
	second.next = "another_missing"
	_check(Inspector.current_issue(Inspector.inspect(editor.doc.data), old_second).is_empty(),
		"同じ行でも参照先を別の欠落先に変えた後は古い指摘を使わない")
	second.next = "missing"
	_close(events)
	await process_frame
	# 値も表示も同一の新しい行が同じ場所に入っても、古い行からは開かない。
	choices[0] = second.duplicate(true)
	_go(list, rows[1])
	await process_frame
	await process_frame
	_check(Inspector.current_issue(Inspector.inspect(editor.doc.data), old_second).is_empty(),
		"外された行は同じ内容に置き換えても一致しない")
	_check(_rows(list).size() == 1 and not is_instance_valid(events), "古い行から開かず一覧を更新する")


# 作者画面の「地図に戻る」を使う。
func _close(workspace: Node) -> void:
	for button: Button in workspace.find_children("*", "Button", true, false):
		if button.text == "地図に戻る":
			button.pressed.emit()
			return


func _rows(list: ItemList) -> Array[int]:
	var result: Array[int] = []
	for index in list.item_count:
		var issue: Dictionary = list.get_item_metadata(index)
		if issue.get("node") == "choice" and "つながる場面" in String(issue.message):
			result.append(index)
	return result


func _go(list: ItemList, row: int) -> void:
	list.select(row)
	for button: Button in list.get_window().find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			return


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG " + message)
	return ok
