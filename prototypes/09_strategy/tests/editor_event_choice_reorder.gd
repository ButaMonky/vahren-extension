# #1168：選択肢の行（文・Lua値・行き先）を［↑］［↓］で1組のまま並べ替えられること。
# 取り消し1回で戻る／保存して開き直しても順番と分岐が同じ／端の矢印は押せない。
extends SceneTree

const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")

var ok := 0
var ng := 0


func check(cond: bool, what: String) -> void:
	if cond:
		ok += 1
	else:
		ng += 1
		print("失敗：", what)


func _initialize() -> void:
	_run.call_deferred()


func _event() -> Dictionary:
	return {"id": "gate", "name": "どの門？", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "text": "どの門？", "options": [
			{"label": "東へ", "value": "east", "next": "e"},
			{"label": "西へ", "value": "west", "next": "w"},
			{"label": "北へ", "value": "north", "next": "n"}]},
		{"id": "e", "kind": "end", "text": "東門"},
		{"id": "w", "kind": "end", "text": "西門"},
		{"id": "n", "kind": "end", "text": "北門"}]}


# 並びを「ラベル/値/行き先」の文字列にして比べる。
func _rows(ev: Dictionary) -> Array:
	return ev.nodes[0].options.map(func(o: Dictionary) -> String: return "%s/%s/%s" % [o.label, o.value, o.next])


# 選んだ番号の先の結末の文章を返す。
func _ending(ev: Dictionary, index: int) -> String:
	var flow := Flow.new()
	flow.start(ev)
	flow.choose(index)
	return String(flow.current().get("text", ""))


func _run() -> void:
	var scenario := {"format": "vahren-strategy", "version": 1, "bases": [], "roads": [], "factions": [], "persons": [], "events": [_event()]}
	var ed := EventEditor.new()
	ed.scenario = scenario
	root.add_child(ed)
	await process_frame
	ed.select_event(0)
	ed.select_node(0)
	await process_frame
	var ev: Dictionary = scenario.events[0]
	var original := _rows(ev)
	var up1: Button = ed.find_child("EventChoiceMove1", true, false).get_node("Up")
	var down3: Button = ed.find_child("EventChoiceMove3", true, false).get_node("Down")
	check(up1.disabled and down3.disabled, "先頭の↑と末尾の↓は押せない")
	check(not ed.find_child("EventChoiceMove2", true, false).get_node("Up").disabled, "真ん中の↑は押せる")

	ed.find_child("EventChoiceMove2", true, false).get_node("Up").pressed.emit()
	await process_frame
	check(_rows(ev) == ["西へ/west/w", "東へ/east/e", "北へ/north/n"], "真ん中が先頭へ、値と行き先も一緒に動く：%s" % str(_rows(ev)))
	check(_ending(ev, 0) == "西門" and _ending(ev, 1) == "東門" and _ending(ev, 2) == "北門", "下見の分岐が並びに合う")
	check(ed.find_child("EventChoiceLabel1", true, false).text == "西へ", "作者画面が並べ直される")

	# 保存して開き直す（JSON の書き出しと厳格な読み込み）
	var reloaded: Variant = JSON.parse_string(JSON.stringify(scenario))
	var again: Dictionary = reloaded.events[0]
	check(Flow.validate(again).is_empty() and _rows(again) == _rows(ev), "保存して開き直しても順番が同じ")
	check(_ending(again, 0) == "西門", "開き直した後も分岐が同じ")
	var player := Player.new()
	player.project = {}
	root.add_child(player)
	if player.begin(again, {}):
		player.set_process(false)
		var labels: Array = []
		for b: Button in player.find_children("*", "Button", true, false):
			labels.append(b.text)
		check(labels.slice(0, 3) == ["西へ", "東へ", "北へ"], "遊ぶ画面のボタン順が同じ：%s" % str(labels))
	player.queue_free()

	# 下へ動かす（先頭を1つ下へ）と、取り消し1回で直前に戻る
	ed.find_child("EventChoiceMove1", true, false).get_node("Down").pressed.emit()
	await process_frame
	check(_rows(ev) == ["東へ/east/e", "西へ/west/w", "北へ/north/n"], "↓で下へ動く")
	check(ed.find_child("EventChoiceUndo", true, false) != null, "取り消しボタンが出る")
	check(ed.undo_choice_reorder(), "取り消せる")
	check(_rows(ev) == ["西へ/west/w", "東へ/east/e", "北へ/north/n"], "取り消し1回で直前に戻る")
	check(ed.undo_choice_reorder(), "もう1回取り消せる")
	check(_rows(ev) == original, "さらに戻すと最初の並び")
	check(not ed.undo_choice_reorder(), "戻すものが無ければ何もしない")
	await process_frame
	check(ed.find_child("EventChoiceUndo", true, false) == null, "戻すものが無ければ取り消しボタンを出さない")

	await _more(ed, scenario)
	print("選択肢の並べ替え　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


func _undo_button(ed: Node) -> Node:
	return ed.find_child("EventChoiceUndo", true, false)


func _more(ed: Node, scenario: Dictionary) -> void:
	var ev: Dictionary = scenario.events[0]
	var up := func() -> void:
		ed.find_child("EventChoiceMove2", true, false).get_node("Up").pressed.emit()
	# 並べ替え→追加→取り消しボタンが消え、追加分が残る
	up.call()
	await process_frame
	check(_undo_button(ed) != null, "並べ替え後は取り消しボタンが出る")
	var before: int = ev.nodes[0].options.size()
	for b: Button in ed.find_children("*", "Button", true, false):
		if b.text == "選択肢を足す":
			b.pressed.emit()
	await process_frame
	check(ev.nodes[0].options.size() == before + 1, "選択肢が足された")
	check(_undo_button(ed) == null and not ed.undo_choice_reorder(), "追加後は取り消せない")
	check(ev.nodes[0].options.size() == before + 1, "追加分が消えない")
	# 並べ替え→削除
	up.call()
	await process_frame
	var rows_before_delete: Array = _rows(ev)
	for b: Button in ed.find_children("*", "Button", true, false):
		if b.text == "この選択肢を外す":
			b.pressed.emit()
			break
	await process_frame
	var after_delete: Array = _rows(ev)
	check(after_delete.size() == rows_before_delete.size() - 1, "選択肢が外れた")
	check(_undo_button(ed) == null and not ed.undo_choice_reorder(), "削除後は取り消せない")
	check(_rows(ev) == after_delete, "削除した選択肢が復活しない")
	# 場面A並べ替え→Bへ→Aに戻る
	up.call()
	await process_frame
	ed.select_node(1)
	await process_frame
	ed.select_node(0)
	await process_frame
	check(_undo_button(ed) == null, "場面を切り替えて戻ると取り消しボタンなし")
	# 複製した場面には取り消しボタンが出ない
	up.call()
	await process_frame
	ed.duplicate_scene()
	await process_frame
	check(_undo_button(ed) == null and not ed.undo_choice_reorder(), "複製した場面に取り消しは出ない")
	ed.select_node(0)
	await process_frame
	# 取り消し後の JSON 往復
	var start: Array = _rows(ev)
	up.call()
	await process_frame
	check(ed.undo_choice_reorder(), "取り消せる（最後の確認）")
	check(_rows(ev) == start, "取り消すと元の並び")
	var again: Dictionary = JSON.parse_string(JSON.stringify(scenario)).events[0]
	check(_rows(again) == start and Flow.validate(again).is_empty(), "取り消し後に保存しても順番が正しい")
