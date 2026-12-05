# マップの台本を選び、別々に編集・保存・再読込できることを確かめる。
extends SceneTree

var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
	print("OK " if condition else "NG ", label)


func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 4:
		await process_frame
	ed._open_dict(ed.BattleMap.blank_dict(32, 24))
	ed.map.areas["木橋"] = Rect2i(4, 7, 5, 2)
	ed.set_mode("gimmick")
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	var list := ed.find_child("GimmickEventList", true, false) as ItemList
	check("イベント一覧が表示される", list != null)
	if list == null:
		await finish(ed)
		return
	press(ed, "GimmickEventNew")
	set_name(ed, "雨")
	tool.tracks().append({"type": "tint", "keys": [[0, 1.0]]})
	var rain: String = ed.gimmick_docs[0].path
	press(ed, "GimmickEventNew")
	set_name(ed, "橋の崩落")
	var collapse: String = ed.gimmick_docs[1].path
	set_name(ed, "雨")
	check("重複した名前を付けない", tool.doc().name == "橋の崩落")
	check("新しいイベントはトラックを共有しない", tool.tracks().is_empty() and ed.map.gimmicks == [rain, collapse])
	var target := ed.find_child("GimmickTriggerArea", true, false) as OptionButton
	target.select(1)
	var source := ed.find_child("GimmickTriggerLua", true, false) as CodeEdit
	press(ed, "LuaSourceReference")
	await process_frame
	var reference := source.get_node("LuaAuthorReference")
	var context := reference.find_child("LuaReferenceContext", true, false) as OptionButton
	var rows := reference.find_child("LuaReferenceEntries", true, false) as ItemList
	var count_example := -1
	for index in rows.item_count:
		if rows.get_item_text(index).begins_with("unit_count("):
			count_example = index
			break
	check("ギミックの入力欄から開始条件の例を開く", context.get_selected_metadata() == "gimmick" and count_example >= 0)
	if count_example >= 0:
		rows.select(count_example)
		rows.item_selected.emit(count_example)
	press(reference, "LuaReferenceInsert")
	await process_frame
	check("用例を挿入しても適用まではイベントの条件を変えない",
		source.text == "return unit_count() >= 20" and not tool.doc().has("trigger"))
	source.text = "return ("
	press(ed, "GimmickTriggerApply")
	check("文法に問題のある条件を保存しない", not tool.doc().has("trigger"))
	source.text = "return unit_count() >= 20\n"
	press(ed, "GimmickTriggerApply")
	check("区域と Lua 条件をイベントに付ける", tool.doc().trigger.area == "木橋" and tool.doc().trigger.lua == source.text)
	check("戦闘開始時刻の設定を保つ", tool.doc().start == {"type": "time", "t": 0})
	tool.seek(0.5)
	check("個別の下見は発生条件を通さずに動く", tool._preview and tool._ptick == 15)
	list.item_selected.emit(0)
	check("別のイベントを選ぶと下見を止めて台本を切り替える", not tool._preview and tool.tracks().size() == 1 and tool.time == 0.0)
	press(ed, "GimmickEventDuplicate")
	check("イベントを複製すると別の台本を作る", ed.gimmick_docs.size() == 3 and tool.doc().name == "雨の写し")
	tool.tracks()[0].keys[0][1] = 2.0
	check("複製の変更が元に伝わらない", ed.gimmick_docs[0].data.tracks[0].keys[0][1] == 1.0)
	press(ed, "GimmickEventRemove")
	check("削除は一覧と地図の両方に反映", ed.gimmick_docs.size() == 2 and ed.map.gimmicks.size() == 2)
	ed.undo()
	check("削除を元に戻せる", ed.gimmick_docs.size() == 3 and ed.map.gimmicks.size() == 3)
	var snapshot: Dictionary = ed.map_for_save()
	ed._open_dict(snapshot)
	check("開き直すと別々のイベントと条件を維持", ed.gimmick_docs.size() == 3
		and ed.gimmick_docs[0].data.name == "雨"
		and ed.gimmick_docs[1].data.trigger.lua == "return unit_count() >= 20\n"
		and ed.gimmick_docs[2].data.tracks[0].keys[0][1] == 2.0)
	check("台本だけを書き出しても条件を維持", JSON.parse_string(ed.gimmick_to_text(ed.gimmick_docs[1].data)).trigger.area == "木橋")
	await finish(ed)


func press(ed, name: String) -> void:
	(ed.find_child(name, true, false) as Button).pressed.emit()


func set_name(ed, label: String) -> void:
	var field := ed.find_child("GimmickEventName", true, false) as LineEdit
	field.text = label
	field.text_submitted.emit(label)


func finish(ed) -> void:
	ed.queue_free()
	for i in 4:
		await process_frame
	print("地図のイベント一覧：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
