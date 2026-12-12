# #1197：選んだ場面からの下見では前の選択や勝敗を引き継がないことを、ボタンの近くと下見中の画面で知らせるか確かめる。
# 同じ選択肢の条件へ、冒頭から選んで着いた場合と途中から始めた場合で行き先が違い、その違いが説明と一致することも見る。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")

var passed := 0
var failed := 0
var edits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "gate", "name": "見張りの話", "start": "ask", "nodes": [
		{"id": "ask", "title": "見張りを助けるか", "kind": "choice", "text": "見張りが倒れている。", "options": [
			{"label": "助ける", "value": "go", "next": "check"},
			{"label": "見過ごす", "value": "stay", "next": "check"}]},
		{"id": "check", "title": "助けたか調べる", "kind": "branch", "lua": "return choice_value() == 'go'", "yes": "east", "no": "west"},
		{"id": "east", "title": "東門", "kind": "end", "text": "東門へ"},
		{"id": "west", "title": "西門", "kind": "end", "text": "西門へ"}]}]
	data.intro_events = {"blue": "gate"}
	var before := data.duplicate(true)
	var editor := Editor.new()
	editor.scenario = data
	editor.edited.connect(func(): edits += 1)
	root.add_child(editor)
	await process_frame
	var hint := editor.find_child("PreviewEntryHint", true, false) as Label
	var middle := _button(editor, "選んだ場面から下見")
	_check(hint != null and hint.is_visible_in_tree() and hint.text.contains("引き継ぎません")
		and middle != null and middle.tooltip_text.contains("冒頭から下見"),
		"［選んだ場面から下見］の近くに、前の選択・戦闘の結果を引き継がないと出す")
	editor.select_node(1)
	var trial_only := editor.find_child("ScenarioConditionTrialOnly", true, false) as Label
	_check(trial_only != null and trial_only.text.contains("［条件を試す］専用"), "条件を試す欄の値は下見に渡らないと書く")
	var faction := editor._preview_faction.get_item_text(editor._preview_faction.selected)
	if _check(middle != null and _press(editor, "選んだ場面から下見") and is_instance_valid(editor._preview), "条件の場面から下見を始める"):
		var notice := editor._preview.find_child("PreviewFromMiddleNotice", true, false) as Control
		var words := _text(notice)
		_check(notice != null and notice.is_visible_in_tree() and words.contains(faction) and words.contains("「助けたか調べる」")
			and words.contains("引き継いでいません"), "途中からの下見中は、勢力・開始場面と引き継いでいないことを出す")
		_check(editor._preview.flow.current_id == "west", "前の選択がないので、説明どおり西門へ進む")
		editor._close_preview()
		await process_frame
	if _check(_press(editor, "冒頭から下見") and is_instance_valid(editor._preview), "冒頭から下見を始める"):
		_check(editor._preview.find_child("PreviewFromMiddleNotice", true, false) == null, "冒頭からの下見には途中開始の札を出さない")
		_check(_press(editor._preview, "助ける") and editor._preview.flow.current_id == "east", "冒頭から［助ける］を選ぶと東門へ進む")
		editor._close_preview()
		await process_frame
	_check(edits == 0 and data == before, "下見と案内で開始場面・勢力・作品データを変えない")
	editor.queue_free()
	await process_frame
	print("途中からの下見の案内　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _text(node: Node) -> String:
	if node == null:
		return ""
	var parts := PackedStringArray()
	for label: Label in node.find_children("*", "Label", true, false):
		parts.append(label.text)
	return "\n".join(parts)


func _button(parent: Node, label: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			return button
	return null


# ボタンの有効状態も含めて作者と同じ入口を使う。
func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false


# 失敗した確認だけを表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
