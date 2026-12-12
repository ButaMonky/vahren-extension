# 分岐図と作品検査が同じ章・場面の接続を使うことを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const ROUTES_SCRIPT := "res://scripts/strategy/scenario_routes.gd"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var base_id: String = data.bases[0].id
	var events := _chapters(base_id)
	data.events = events.values()
	data.intro_events = {"blue": "north"}
	var findings := Inspector.inspect(data)
	var trapped := findings.filter(func(issue: Dictionary) -> bool: return "結末へ進む道がありません" in issue.message)
	_check(trapped.size() == 1 and trapped[0].id == "north" and trapped[0].node == "trap",
		"既存の作品検査から、行き止まりの入口だけを案内する")
	if _check(ResourceLoader.exists(ROUTES_SCRIPT), "図と検査が参照できる経路のデータを持つ"):
		var routes = load(ROUTES_SCRIPT)
		var graph: Dictionary = routes.analyze(events, data.intro_events)
		_check(graph.nodes.has(["north", "gate"]) and graph.nodes.has(["middle", "gate"])
			and graph.nodes.has(["south", "gate"]), "同じ場面IDを章ごとに区別する")
		_check(graph.roots == [["north", "ask"]] and graph.blocked_entries == [["north", "trap"]],
			"開始場面と結末へ進めない入口を返す")
		var choices: Array = graph.edges[["north", "ask"]]
		_check(choices.size() == 2 and choices[0].field == "choice" and choices[0].choice_index == 0
			and choices[0].label == "出撃する" and choices[0].target == ["north", "battle"]
			and choices[1].choice_index == 2 and choices[1].label == "見回りに戻る",
			"空欄を除き、残った選択肢の文言と元の行番号を保つ")
		var fight: Array = graph.edges[["north", "battle"]]
		_check(fight.size() == 3 and fight[0].field == "win" and fight[0].target == ["north", "gate"]
			and fight[1].field == "lose" and fight[2].field == "retreat",
			"設定した勝敗と撤退の接続を区別し、未指定の時間切れを独立した接続にしない")
		_check(graph.edges[["north", "gate"]][0].field == "next_event"
			and graph.edges[["north", "gate"]][0].target == ["middle", "gate"]
			and graph.edges[["middle", "gate"]][0].field == "chapter_next_event"
			and graph.edges[["middle", "gate"]][0].target == ["south", "gate"],
			"結末の個別指定と章共通の継承を区別する")
		_check(graph.edges[["south", "gate"]].is_empty() and graph.nodes[["south", "gate"]].exit == "explicit_end",
			"明示終了で章共通の行き先を使わない")
		_check(graph.nodes[["north", "rest"]].exit == "end" and graph.nodes[["south", "gate"]].exit == "explicit_end",
			"次章を指定しない終了と明示終了を区別する")
		_check(graph.can_finish.has(["north", "ask"]) and not graph.can_finish.has(["north", "trap"]),
			"終了までの道がある場面と輪を区別する")
		for chapter_id: String in ["north", "middle", "south"]:
			var chapter: Dictionary = events[chapter_id]
			var flow := Flow.new()
			var links: Array = graph.edges[[chapter_id, "gate"]]
			var target := "" if links.is_empty() else String(links[0].target[0])
			_check(flow.resume(chapter, {"node": "gate"}) and flow.chapter_exit(chapter).event == target,
				"実行時と同じ次章を返す " + chapter_id)
		var broken: Dictionary = events.duplicate(true)
		broken.middle.next_event = "lost"
		var invalid: Dictionary = routes.analyze(broken, data.intro_events)
		_check(invalid.edges[["middle", "gate"]][0].target == ["lost", ""]
			and not invalid.edges[["middle", "gate"]][0].resolved
			and invalid.nodes[["middle", "gate"]].exit == "unresolved"
			and not invalid.can_finish.has(["middle", "gate"])
			and invalid.blocked_entries == [["north", "trap"]],
			"欠落した次章は終了可能とせず、行き止まりの重複指摘も避ける")
		var broken_doc := data.duplicate(true)
		broken_doc.events = broken.values()
		var broken_findings := Inspector.inspect(broken_doc)
		_check(broken_findings.any(func(issue: Dictionary) -> bool:
			return issue.id == "middle" and "次章が見つかりません" in issue.message)
			and broken_findings.filter(func(issue: Dictionary) -> bool: return "結末へ進む道がありません" in issue.message).size() == 1,
			"作品検査では次章の参照切れと実際の行き止まりだけを案内する")
		broken.middle.next_event = "south"
		broken.south.start = "missing"
		var absent: Dictionary = routes.analyze(broken, data.intro_events)
		_check(absent.edges[["middle", "gate"]][0].target == ["south", "missing"]
			and not absent.edges[["middle", "gate"]][0].resolved
			and absent.nodes[["middle", "gate"]].exit == "unresolved"
			and absent.blocked_entries == [["north", "trap"]],
			"下書きでは章があっても欠けた開始場面を未解決の接続として扱う")
	print("分岐の接続データ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _chapters(base: String) -> Dictionary:
	return {
		"north": {"id": "north", "name": "北の章", "start": "ask", "nodes": [
			{"id": "ask", "kind": "choice", "text": "出撃しますか？", "options": [
				{"label": "出撃する", "value": "go", "next": "battle"},
				{"label": "　", "value": "hidden", "next": "gate"},
				{"label": "見回りに戻る", "value": "stay", "next": "rest"},
			]},
			{"id": "battle", "kind": "battle", "base": base, "win": "gate", "lose": "trap", "retreat": "rest"},
			{"id": "gate", "kind": "end", "title": "門", "next_event": "middle"},
			{"id": "rest", "kind": "end", "title": "見回り"},
			{"id": "trap", "kind": "dialogue", "title": "行き止まり", "text": "道を探す", "next": "trap"},
		]},
		"middle": {"id": "middle", "name": "中の章", "start": "gate", "next_event": "south",
			"nodes": [{"id": "gate", "kind": "end", "title": "門"}]},
		"south": {"id": "south", "name": "南の章", "start": "gate", "next_event": "north",
			"nodes": [{"id": "gate", "kind": "end", "title": "門", "next_event": ""}]},
	}


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok