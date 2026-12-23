# #1610：選んだ答えの条件を作る計算。
extends SceneTree

const Condition := preload("res://scripts/strategy/cutscene_choice_condition.gd")
const Story := preload("res://scripts/strategy/scenario_event.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var values := ["north", "a\"b", "a\\b", "a\nb", "a\r\nb", "北の砦", "\\n"]
	for value: String in values:
		var source := "return " + Condition.comparison(value, value)
		check(_eval(source, {value: value}) == true, "選んだ答えで真：%s" % value.c_escape())
		check(_eval(source, {value: value + "x"}) == false, "別の答えで偽：%s" % value.c_escape())
		check(_eval(source, {}) == false, "未回答で偽：%s" % value.c_escape())
	check(Condition.comparison("route", "north") == "choice_result(\"route\") == \"north\"", "式の形")

	var edit := TextEdit.new()
	root.add_child(edit)
	await process_frame
	var code := Condition.comparison("r", "v")
	Condition.insert_into(edit, "r", "v")
	check(edit.text == "return " + code, "空の欄は return 付き：%s" % edit.text)
	edit.text = "return  and true"
	edit.set_caret_column(7)
	Condition.insert_into(edit, "r", "v")
	check(edit.text == "return " + code + " and true", "カーソル位置に式だけ：%s" % edit.text)
	edit.text = "return XXX or false"
	edit.select(0, 7, 0, 10)
	Condition.insert_into(edit, "r", "v")
	check(edit.text == "return " + code + " or false", "選択範囲を置き換える：%s" % edit.text)

	var band := {"id": "c1", "kind": "choice", "properties": {"result_name": "route", "title": "どちら？"},
		"items": [{"label": "北へ", "value": "north"}, {"label": "南へ", "value": "south"}]}
	var unnamed := {"id": "c2", "kind": "choice", "properties": {}, "items": [{"label": "はい", "value": "yes"}]}
	var event := {"id": "e", "nodes": [
		{"id": "s1", "kind": "shot", "title": "橋", "shot": {"tracks": [band,
			{"id": "child", "kind": "composition", "title": "子", "shot": {"tracks": [unnamed]}}]}},
		{"id": "s2", "kind": "shot", "title": "灯", "shot": {"tracks": [band.duplicate(true)]}},
		{"id": "end", "kind": "end", "text": ""}]}
	var rows := Condition.choices(event)
	check(rows.size() == 3, "帯を全部集める：%d" % rows.size())
	if rows.size() == 3:
		check(rows[0].result == "route" and rows[0].title == "どちら？" and rows[0].scene == "橋"
			and rows[0].items[1] == {"text": "南へ", "value": "south"}, "中身：%s" % rows[0])
		check(rows[1].result == "c2" and rows[1].scene == "橋／帯「子」", "埋め込みの子と帯のID：%s" % rows[1])
		check(rows[2].result == "route" and rows[2].scene == "灯", "同じ名前は場面名で分かれる")
	check(Condition.choices({"events": [event]}).size() == 3, "作品全体も受ける")
	print("結果：成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _eval(source: String, results: Dictionary) -> Variant:
	return Story.evaluate_condition(source, {"choice_results": results})


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)
