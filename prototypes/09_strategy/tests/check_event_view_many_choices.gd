extends SceneTree
# #1254：選択肢が多くても、小さな画面で全件を見て選べる。

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _doc(count: int) -> Dictionary:
	var options := []
	for i in count:
		options.append({"label": "選択肢%d" % i, "value": "v%d" % i, "next": "end_%d" % i})
	var nodes := [{"id": "ask", "kind": "choice", "text": "どうする？", "options": options}]
	for i in count:
		nodes.append({"id": "end_%d" % i, "kind": "end", "text": "結末%d" % i})
	return {"id": "many", "name": "多い", "start": "ask", "nodes": nodes}


func _run() -> void:
	var few := Player.new()
	root.add_child(few)
	few.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	few.begin(_doc(2), {})
	await process_frame
	_check(few.find_child("StoryChoiceScroll", true, false) == null, "少数の選択肢は従来どおりスクロールなし")
	few.free()

	var many := Player.new()
	root.add_child(many)
	many.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	many.begin(_doc(24), {})
	await process_frame
	await process_frame
	var scroll := many.find_child("StoryChoiceScroll", true, false) as ScrollContainer
	if _check(scroll != null, "多い選択肢は一覧をスクロールできる"):
		var rect := many._footer.get_global_rect()
		_check(rect.end.y <= many.size.y + 0.5 and rect.position.y >= 0.0, "選択の欄が画面内に収まる")
		var buttons: Array[Button] = []
		for b: Node in scroll.get_child(0).get_children():
			buttons.append(b)
		_check(buttons.size() == 24 and buttons[23].text == "選択肢23", "24件すべてのボタンがある")
		_check(scroll.get_v_scroll_bar().max_value > scroll.size.y, "一覧は縦にスクロールできる")
		buttons[23].grab_focus()
		await process_frame
		await process_frame
		_check(scroll.scroll_vertical > 0, "末尾の行へ移ると、その行が表示される")
		buttons[23].pressed.emit()
		_check(many.flow.current_id == "end_23", "末尾の選択肢を選べて、行き先も変わらない")
	many.free()
	# #1256：長い選択肢は折り返して、画面の幅に収まる。
	var long_doc := _doc(2)
	long_doc.nodes[0].options[0].label = "とても長い選択肢の文章です。".repeat(20)
	var wide := Player.new()
	root.add_child(wide)
	wide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wide.begin(long_doc, {})
	await process_frame
	await process_frame
	var long_button: Button = null
	for child: Node in wide.find_child("StoryChoiceScroll", true, false).get_child(0).get_children():
		if child is Button and child.text.begins_with("とても長い"):
			long_button = child
	if _check(long_button != null, "長い選択肢のボタンがある"):
		_check(long_button.get_global_rect().end.x <= wide.size.x + 0.5 and long_button.size.y > 36.0,
			"長い選択肢は画面の幅で折り返し、全文を読める")
	# 長文3件を並べても、帯の高さに収まる。
	wide.free()
	var triple := _doc(3)
	for i in 3:
		triple.nodes[0].options[i].label = "とても長い選択肢の文章です。".repeat(20)
	var tall := Player.new()
	root.add_child(tall)
	tall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tall.begin(triple, {})
	for i in 4:
		await process_frame
	var tall_scroll := tall.find_child("StoryChoiceScroll", true, false) as ScrollContainer
	if _check(tall_scroll != null, "長文の選択肢は一覧の窓に入る"):
		_check(tall_scroll.custom_minimum_size.y <= 3 * 40.0 + 0.5 and tall._footer.size.y <= 240.0,
			"長文3件でも帯の高さに収まる")
	tall.free()
	print("選択肢が多い場面　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _check(ok: bool, description: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
	return ok
