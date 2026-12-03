# 戦略イベントの条件を選んで作る部品（#534）。保存は今までどおり Lua で、実際の評価でも動く。
extends SceneTree

const Builder := preload("res://scripts/strategy/event_condition_builder.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(Builder.parse("return faction_id() == 'blue'") == {"subject": "faction_id", "operator": "==", "value": "blue"},
		"決まった形の Lua を選んだ形に読み戻す")
	_check(Builder.parse("return faction_id() == 'blue' and true").is_empty(), "自由に書いた Lua は読み戻さない")
	var tricky := {"subject": "choice_value", "operator": "~=", "value": "it's"}
	_check(Builder.parse(Builder.compose(tricky)) == tricky, "引用符を含む値も壊さずに往復する")

	var scenario := {"factions": [{"id": "blue", "name": "渡し場の評議会"}, {"id": "red", "name": "街道の守備隊"}]}
	var event := {"nodes": [{"id": "ask", "kind": "choice", "text": "どうする",
		"options": [{"label": "東へ", "value": "east"}, {"label": "西へ", "value": "west"}]}]}
	var builder := Builder.new()
	builder.scenario = scenario
	builder.event = event
	builder.lua = "return true"
	var saved := [""]
	builder.changed.connect(func(text: String): saved[0] = text)
	root.add_child(builder)
	await process_frame
	var mode := builder.find_child("EventConditionMode", true, false) as OptionButton
	var subject := builder.find_child("EventConditionSubject", true, false) as OptionButton
	var value := builder.find_child("EventConditionValue", true, false) as OptionButton
	var operator := builder.find_child("EventConditionOperator", true, false) as OptionButton
	var code := builder.find_child("EventConditionCode", true, false) as TextEdit
	_check(mode.selected == 1 and code.visible, "読み戻せない Lua（return true）は Lua の欄で開く")
	mode.select(0)
	mode.item_selected.emit(0)
	_check(not code.visible and saved[0] == "return faction_id() == 'blue'", "「選んで作る」にすると、勢力の条件を作る")
	value.select(1)
	value.item_selected.emit(1)
	operator.select(1)
	operator.item_selected.emit(1)
	_check(saved[0] == "return faction_id() ~= 'red'", "勢力と「ではない」を選ぶと Lua が変わる")
	subject.select(1)
	subject.item_selected.emit(1)
	_check(value.item_count == 2 and value.get_item_text(0).contains("東へ") and saved[0] == "return choice_value() ~= 'east'",
		"選択肢の値は、このイベントの選択肢から選べる")
	subject.select(2)
	subject.item_selected.emit(2)
	operator.select(0)
	operator.item_selected.emit(0)
	value.select(1)
	value.item_selected.emit(1)
	_check(saved[0] == "return battle_result() == 'lose'", "戦闘の結果は勝ち・負けから選べる")
	var preview := builder.find_child("EventConditionPreview", true, false) as Label
	_check(preview.text.ends_with(saved[0]), "保存される Lua を下に小さく見せる")
	mode.select(1)
	mode.item_selected.emit(1)
	code.text = "return faction_id() == 'blue' or choice_value() == 'east'"
	code.text_changed.emit()
	_check(saved[0] == code.text, "Lua で書けば自由な条件も保存できる")
	builder.queue_free()

	var reopened := Builder.new()
	reopened.scenario = scenario
	reopened.event = event
	reopened.lua = "return choice_value() == 'west'"
	root.add_child(reopened)
	await process_frame
	var reopened_mode := reopened.find_child("EventConditionMode", true, false) as OptionButton
	var reopened_value := reopened.find_child("EventConditionValue", true, false) as OptionButton
	_check(reopened_mode.selected == 0 and reopened_value.get_selected_metadata() == "west", "選んで作った条件は、開き直すと選んだ形で出る")
	reopened.queue_free()

	# 実際のイベントの評価で、作った Lua が動く。
	var document := {"start": "gate", "nodes": [
		{"id": "gate", "kind": "branch", "lua": Builder.compose({"subject": "faction_id", "operator": "==", "value": "blue"}),
			"yes": "east", "no": "west"},
		{"id": "east", "kind": "end", "text": "東"}, {"id": "west", "kind": "end", "text": "西"}]}
	_check(Flow.validate(document).is_empty(), "作った条件でイベントの検査が通る")
	var reached := {}
	for side in ["blue", "red"]:
		var flow := Flow.new()
		if flow.has_method("start"):
			flow.start(document, {"faction": side})
		reached[side] = flow.current_id
	_check(reached.get("blue") == "east" and reached.get("red") == "west", "作った条件で、勢力ごとに行き先が分かれる")
	await process_frame
	print("イベントの条件を選んで作る　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
