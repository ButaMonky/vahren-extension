# #1223：プレイヤーに見せる文字が空の選択肢を、作者画面・作品の検査・下見で行番号つきで示し、遊ぶ画面では空白のボタンを出さない。
extends "res://tests/check_battle_cutscene.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")


func _event() -> Dictionary:
	return {"id": "gate", "name": "どの門？", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "text": "どの門？", "options": [
			{"label": "東", "value": "", "next": "done"},
			{"label": "北", "value": "north", "next": "done"},
			{"label": "  ", "value": "", "next": "ask"}]},
		{"id": "done", "kind": "end", "text": "終わり"}]}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var event := _event()
	_check(Flow.validate(event).is_empty(), "空の選択肢があっても下書きとして読み書きできる（validate は止めない）")
	_check(Flow.empty_choice_rows(event) == [["ask", 3]], "空白だけの3行目を見つける")
	# #1248：全角の空白だけ、半角との混在も空として扱う。前後に空白があっても文字があれば有効。
	for blank: String in ["\u3000", " \u3000 ", "\t\u3000\n", "\u00a0", ""]:
		_check(Flow.is_blank_label(blank), "空白だけの文字は空：%s" % blank.c_escape())
	for filled: String in ["\u3000東\u3000", " 北 ", "a"]:
		_check(not Flow.is_blank_label(filled), "文字がある選択肢は空でない：%s" % filled.c_escape())
	var wide_event := _event()
	wide_event.nodes[0].options[2].label = " \u3000"
	_check(Flow.empty_choice_rows(wide_event) == [["ask", 3]], "全角と半角を混ぜた空白だけの行も見つける")
	_check(String(wide_event.nodes[0].options[2].label) == " \u3000", "元の文字列は書き換えない")
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [event]
	data.intro_events = {}
	var issues: Array[Dictionary] = Inspector.inspect(data)
	_check(issues.any(func(i: Dictionary) -> bool: return i.get("node") == "ask" and String(i.message).contains("3 行目")),
		"作品の検査に場面と行番号を出す")
	var clean := _event()
	clean.nodes[0].options[2].label = "西"
	data.events = [clean]
	_check(not Inspector.inspect(data).any(func(i: Dictionary) -> bool: return String(i.message).contains("文字が空")),
		"Lua値が空でも文字があれば注意しない")
	data.events = [event]
	var map := Editor.new()
	map.initial_data = data
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	events.select_event(0)
	events.select_node(1)
	await process_frame
	events._play()
	await process_frame
	_check(events._node().id == "ask" and events._status.text.contains("3 行目") and not is_instance_valid(events._preview),
		"下見は始めず、空の行のある場面に戻して知らせる")
	_check(events.find_child("EventChoiceEmpty3", true, false) != null and events.find_child("EventChoiceEmpty1", true, false) == null,
		"作者画面の空の行にだけ注意を出す")
	map.queue_free()
	await process_frame
	var player := Player.new()
	player.project = data
	root.add_child(player)
	if _check(player.begin(event, {}), "古い作品でも遊ぶ画面で始められる"):
		player.set_process(false)
		var labels: Array = []
		for b: Button in player.find_children("*", "Button", true, false):
			labels.append(b.text)
		_check("東" in labels and "北" in labels and not labels.any(func(t: String) -> bool: return t.strip_edges().is_empty()),
			"遊ぶ画面に空白のボタンを出さない")
	player.queue_free()
	await process_frame
	print("空の選択肢の扱い　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))
