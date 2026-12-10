# #854：イベントに足した場面が、選んでいる場面の次に差し込まれて流れにつながること。
# どこからも来ない場面には一覧で印が付くこと。
extends SceneTree

const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")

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


func _node(ev: Dictionary, id: String) -> Dictionary:
	for n: Dictionary in ev.nodes:
		if n.id == id:
			return n
	return {}


func _run() -> void:
	var scenario := {"format": "vahren-strategy", "version": 1, "bases": [], "roads": [], "factions": [], "persons": [], "events": []}
	var ed := EventEditor.new()
	ed.scenario = scenario
	root.add_child(ed)
	await process_frame
	ed.add_event()
	var ev: Dictionary = scenario.events[0]
	check(ev.start == "opening" and _node(ev, "opening").next == "ending", "新しいイベントは opening → ending")

	# opening を選んで会話を足す → opening → 新しい会話 → ending
	ed.select_node(0)
	ed.add_node("dialogue")
	var added: Dictionary = ev.nodes[ed.node_index]
	check(ed.node_index == 1, "選んでいる場面のすぐ下に入る（%d）" % ed.node_index)
	check(_node(ev, "opening").next == added.id, "前の場面の次が新しい場面になる")
	check(added.next == "ending", "新しい場面の次は元の次（ending）")
	check(Flow.validate(ev).is_empty(), "イベントとして正しい")
	check(EventEditor.reachable_ids(ev).has(added.id), "新しい場面に最初からたどれる")

	# さらに演出を足す → opening → 会話 → 演出 → ending
	ed.add_node("shot")
	var shot: Dictionary = ev.nodes[ed.node_index]
	check(added.next == shot.id and shot.next == "ending", "続けて足すと順につながる")
	var order: Array = ev.nodes.map(func(n): return n.kind)
	check(order == ["dialogue", "dialogue", "shot", "end"], "一覧の並びが流れの順（%s）" % str(order))

	# 選択肢は「次」が1つではないので、末尾に足す（つなぎ先は作者が選ぶ）
	ed.add_node("choice")
	var choice: Dictionary = ev.nodes[ed.node_index]
	check(ed.node_index == 3, "選択肢は演出の次に差し込む（%d）" % ed.node_index)
	check(shot.next == choice.id, "演出の次が選択肢になる")
	check(choice.options[0].next == "ending", "選択肢の行き先は元の次")
	ed.select_node(ev.nodes.find(choice))
	ed.add_node("dialogue")
	var orphan: Dictionary = ev.nodes[ed.node_index]
	check(ed.node_index == ev.nodes.size() - 1, "選択肢を選んで足すと末尾に入る")
	check(not EventEditor.reachable_ids(ev).has(orphan.id), "どこからも来ない場面はたどれない")

	# 一覧の印
	var list := ed._nodes
	var marked := false
	var clean := true
	for i in list.item_count:
		var text := list.get_item_text(i)
		if ev.nodes[i].id == orphan.id:
			marked = text.begins_with("⚠") and not list.get_item_tooltip(i).is_empty()
		elif text.begins_with("⚠"):
			clean = false
	check(marked, "どこからも来ない場面に ⚠ と説明が付く")
	check(clean, "つながっている場面には印が付かない")

	# つなぐと印が消える
	choice.options[0].next = orphan.id
	ed._fill_node_list()
	check(not list.get_item_text(ev.nodes.find(orphan)).begins_with("⚠"), "行き先にすると印が消える")

	# 結末を選んで足したときは末尾（今まで通り）
	ed.select_node(ev.nodes.find(_node(ev, "ending")))
	var before: int = ev.nodes.size()
	ed.add_node("dialogue")
	check(ed.node_index == before, "結末を選んで足すと末尾に入る")
	ed.queue_free()
	await process_frame
	print("場面の差し込みの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
