# #1270：非公開の拠点へ出撃する戦闘場面を、作品の検査と本編の両方で扱えるか確かめる。
# 検査：着いた時点で確実に非公開なら指摘し、前の場面で公開する・判断できない場合は誤って「誤り」にしない。
# 本編：出撃できないとき原因と戻り先を示し、勝敗を記録せずに戦闘場面へ戻る・物語を中断できる。
extends SceneTree

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_inspector()
	await _check_story()
	print("検査：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# ---------- 作品の検査 ----------
func _check_inspector() -> void:
	# 1. 導入イベントで、公開する処理がないまま非公開の拠点へ出撃する → 誤り（章・場面・拠点名つき）。
	var found := _hidden_issues(_data([_battle_event("intro", "hide")]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "error", "非公開の出撃先を誤りとして示す")
	if found.size() == 1:
		var message := String(found[0].message)
		_check("導入の章" in message and "出撃の場面" in message and "隠れ里" in message, "章・場面・拠点の名前を示す")
		_check(found[0].get("node") == "fight" and found[0].get("field") == "base", "出撃先の欄へ案内できる")
	# 2. 公開済みの拠点なら何も出さない（対照）。
	_check(_hidden_issues(_data([_battle_event("intro", "open")])).is_empty(), "公開済みの拠点は指摘しない")
	# 3. 前の場面の Lua変更で公開する正当な演出には出さない。
	var revealed := _battle_event("intro", "hide", 'set_base_visible("hide", true)')
	_check(_hidden_issues(_data([revealed])).is_empty(), "前の場面で公開するときは指摘しない")
	# 4. 隠す命令だけでは公開されないので、誤りのまま。
	var hidden_again := _battle_event("intro", "hide", "set_base_visible('hide', false)")
	_check(_hidden_issues(_data([hidden_again])).size() == 1, "隠す命令だけなら誤りのまま")
	# 5. 複数の道のどれかで公開されるなら出さない。
	var routes := _battle_event("intro", "hide")
	routes.start = "ask"
	routes.nodes.append({"id": "ask", "kind": "choice", "text": "どうする", "options": [
		{"value": "a", "label": "公開する", "next": "reveal"}, {"value": "b", "label": "そのまま", "next": "fight"}]})
	routes.nodes.append({"id": "reveal", "kind": "lua_effect", "lua": 'set_base_visible("hide", true)', "next": "fight"})
	_check(_hidden_issues(_data([routes])).is_empty(), "一部の道で公開するときは指摘しない")
	# 6. 戦闘の後で公開しても、着いた時点では非公開なので誤り。
	var later := _battle_event("intro", "hide")
	later.nodes[1] = {"id": "won", "kind": "lua_effect", "lua": 'set_base_visible("hide", true)', "next": "lost"}
	_check(_hidden_issues(_data([later])).size() == 1, "戦闘より後の公開では防げない")
	# 7. どの拠点を公開するか Lua から読み取れないときは「注意（要確認）」にとどめる。
	var unclear := _battle_event("intro", "hide", 'set_base_visible(choice_value(), true)')
	found = _hidden_issues(_data([unclear]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "warning" and "読み取れません" in String(found[0].message),
		"判断できない Lua は要確認として区別する")
	# 8. 攻め口のない隠し城は非公開、攻め口が決まっていれば公開済み。
	_check(_hidden_issues(_data([_battle_event("intro", "keep")])).size() == 1, "攻め口のない隠し城を指摘する")
	var data := _data([_battle_event("intro", "keep")])
	data.bases[2]["revealed_from"] = "west"
	_check(_hidden_issues(data).is_empty(), "攻め口の決まった城は指摘しない")
	# 9. 次章として入る章は、前の章で公開される可能性があれば出さない。
	var first := {"id": "first", "name": "第一章", "start": "open_gate", "nodes": [
		{"id": "open_gate", "kind": "lua_effect", "lua": "reveal_fortress('keep', 'west')\nset_base_visible(\"hide\", true)", "next": "done"},
		{"id": "done", "kind": "end", "text": "", "next_event": "second"}]}
	_check(_hidden_issues(_data([first, _battle_event("second", "hide")], "first")).is_empty(), "前の章で公開する次章は指摘しない")
	# 10. 自動で始まる別のイベントが公開しうるときも出さない（順番を静的に決められない）。
	var chained := _battle_event("second", "hide")
	var opener := {"id": "opener", "name": "開門", "start": "show", "trigger_lua": "return true", "nodes": [
		{"id": "show", "kind": "lua_effect", "lua": 'set_base_visible("hide", true)', "next": "done"},
		{"id": "done", "kind": "end", "text": ""}]}
	var lead := {"id": "lead", "name": "前章", "start": "done", "nodes": [{"id": "done", "kind": "end", "text": "", "next_event": "second"}]}
	_check(_hidden_issues(_data([lead, chained, opener], "lead")).is_empty(), "他のイベントが公開しうる次章は指摘しない")
	# 11. 作品のどこにも公開する処理がなければ、次章でも確実に非公開なので誤り。
	_check(_hidden_issues(_data([lead, _battle_event("second", "hide")], "lead")).size() == 1, "どこでも公開されない次章は指摘する")
	# 12. 導入の章は作品の初期状態から始まるので、別の章の公開には頼れず誤り。
	_check(_hidden_issues(_data([_battle_event("intro", "hide"), opener])).size() == 1, "導入の章は他の章の公開に頼らない")


# 検査の結果から、この Issue の指摘だけを取り出す。
func _hidden_issues(data: Dictionary) -> Array[Dictionary]:
	var picked: Array[Dictionary] = []
	for issue: Dictionary in Inspector.inspect(data):
		if issue.get("field") == "base" and ("公開されていない" in String(issue.message) or "初めは非公開" in String(issue.message)):
			picked.append(issue)
	return picked


# 拠点三つ（公開・章で非公開・攻め口のない隠し城）と、指定のイベントを持つ作品。
func _data(events: Array, intro := "intro") -> Dictionary:
	return {
		"factions": [{"id": "blue", "name": "青", "capital": "west"}],
		"bases": [
			{"id": "west", "name": "西の町", "owner": "blue"},
			{"id": "hide", "name": "隠れ里", "owner": "", "chapter_hidden": true},
			{"id": "keep", "name": "潮の城", "owner": "", "kind": "castle", "hidden_until_revealed": true},
			{"id": "open", "name": "開けた村", "owner": ""},
		],
		"persons": [], "events": events, "intro_events": {"blue": intro},
	}


# 出撃→勝ち・負けの結末だけのイベント。effect を渡すと、出撃の前に Lua変更を置く。
func _battle_event(id: String, base: String, effect := "") -> Dictionary:
	var event := {"id": id, "name": "導入の章" if id == "intro" else "次の章", "start": "fight", "nodes": [
		{"id": "fight", "kind": "battle", "title": "出撃の場面", "base": base, "win": "won", "lose": "lost"},
		{"id": "won", "kind": "end", "text": "勝利"},
		{"id": "lost", "kind": "end", "text": "敗北"}]}
	if not effect.is_empty():
		event.start = "prepare"
		event.nodes.append({"id": "prepare", "kind": "lua_effect", "lua": effect, "next": "fight"})
	return event


# ---------- 本編 ----------
func _check_story() -> void:
	var game: Node = await _start_game(true)
	game._story_view.battle_requested.emit("workshop_city")
	var view: Control = game._story_view
	_check(is_instance_valid(view) and view.flow.current_id == "front", "出撃できないとき同じ戦闘場面に留まる")
	_check(not game.core.story.get("waiting", false) and not game.core.story.has("battle_won"), "出撃待ち・勝敗を偽らない")
	var back := view.find_child("StoryBlockedBattleBack", true, false) as Button
	var stop := view.find_child("StoryBlockedBattleAbandon", true, false) as Button
	_check(back != null and stop != null, "戻る・中断の選択肢を出す")
	var city_name := String(game.core.bases["workshop_city"].get("name", "workshop_city"))
	_check(_footer_text(view).contains("「%s」" % city_name) and _footer_text(view).contains("公開されていない"), "非公開の拠点と原因を示す")
	_check(view.flow.problem.is_empty(), "場面の誤りにしない（閉じるだけの表示にしない）")
	if back == null or stop == null:
		return
	back.pressed.emit()
	await process_frame
	_check(_find_button(view, "戦略地図へ") != null and view.find_child("StoryBlockedBattleBack", true, false) == null,
		"［戦闘の場面に戻る］で元の戦闘場面へ戻る")
	game._story_view.battle_requested.emit("workshop_city")
	stop = view.find_child("StoryBlockedBattleAbandon", true, false) as Button
	stop.pressed.emit()
	await process_frame
	_check(game._story_view == null and game.core.story.is_empty(), "［物語を中断して戦略地図へ］で地図へ戻る")
	_check(game.core.log_lines.any(func(line: Variant) -> bool: return "中断" in str(line)), "中断したことを記録に残す")
	root.get_node("Bridge").core = null
	# 対照：公開済みなら従来どおり出撃待ちになる。
	game = await _start_game(false)
	game._story_view.battle_requested.emit("workshop_city")
	_check(game._story_view == null and game.core.story.get("waiting", false) and game.core.story.get("base") == "workshop_city",
		"公開済みなら従来どおり出撃を待つ")
	root.get_node("Bridge").core = null


# 青勢力の導入イベントが、作業場の町への出撃から始まる作品を開く。
func _start_game(hidden: bool) -> Node:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.events = [{"id": "hidden_demo", "name": "隠れた町", "start": "front", "nodes": [
		{"id": "front", "kind": "battle", "base": "workshop_city", "win": "won", "lose": "lost"},
		{"id": "won", "kind": "end", "text": "勝利"},
		{"id": "lost", "kind": "end", "text": "敗北"}]}]
	scenario.intro_events = {"blue": "hidden_demo"}
	for base: Dictionary in scenario.bases:
		if base.id == "workshop_city" and hidden:
			base["chapter_hidden"] = true
	root.get_node("Bridge").core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_builtin_story(scenario)
	game._start_new("blue")
	return game


func _footer_text(view: Control) -> String:
	var texts := []
	for label in view.find_children("*", "Label", true, false):
		texts.append((label as Label).text)
	return "\n".join(texts)


func _find_button(view: Control, title: String) -> Button:
	for button in view.find_children("*", "Button", true, false):
		if (button as Button).text == title and (button as Button).is_visible_in_tree():
			return button
	return null


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", message)
