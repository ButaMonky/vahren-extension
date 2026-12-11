# #1274：クリックを待たない場面（Lua条件・Lua変更）だけでできた輪を、作品の検査で示せるか確かめる。
# 確実に抜けられない輪は「誤り」（イベント名と場面のつながりつき）、条件次第の輪は「注意」にとどめる。
# 会話・選択肢・演出・戦闘をはさむ輪はクリックや結果を待つので出さない。本編の止め方は変えない。
extends SceneTree

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Loader := preload("res://scripts/data_loader.gd")
const LOOP_WORD := "クリックを待たない場面"
var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_certain_loop()
	_check_conditional_loop()
	_check_waiting_loops()
	_check_exits()
	_check_runtime()
	_check_bundled()
	print("検査：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 1. Issue の再現：会話 → 条件（常に真）→ 章の値を書く変更 → 同じ条件。偽側だけ結末。
func _check_certain_loop() -> void:
	var found := _loop_issues(_data([_loop_event("return true")]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "error", "常に真の条件の輪を誤りとして示す")
	if found.size() == 1:
		var message := String(found[0].message)
		_check("イベント「物見の章」" in message, "イベント名を示す")
		_check("「判定」（Lua条件）→「章の値」（Lua変更）→「判定」" in message, "場面のつながり（A→B→A）を示す")
		_check(found[0].get("node") == "check" and found[0].get("id") == "loop", "輪の最初の場面へ案内できる")
	# 注釈・かっこ・行末のセミコロンがあっても「常に真」と読む。
	_check(_errors(_data([_loop_event("-- いつも通す\nreturn (true);")])) == 1, "注釈つきの return true も常に真と読む")
	# 常に偽で、偽側が輪へ戻るときも確実な輪。
	var reverse := _loop_event("return false")
	reverse.nodes[1].yes = "done"
	reverse.nodes[1].no = "write"
	_check(_errors(_data([reverse])) == 1, "常に偽で輪へ戻る条件も誤り")
	# Lua変更が自分自身へ戻る輪も示す（A→A）。
	var self_loop := _loop_event("return true")
	self_loop.nodes[2].next = "write"
	found = _loop_issues(_data([self_loop]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "error"
		and "「章の値」（Lua変更）→「章の値」" in String(found[0].message), "自分自身へ戻る Lua変更を誤りとして示す")
	# 同梱の作品に再現の台本を入れると、変更の行き先を結末へ直した版と比べて輪の一件だけが増える。
	var looped := _bundled_with(_loop_event("return true"))
	var fixed_event := _loop_event("return true")
	fixed_event.nodes[2].next = "done"
	var before := Inspector.inspect(_bundled_with(fixed_event)).map(func(issue: Dictionary) -> String: return String(issue.message))
	var added := Inspector.inspect(looped).filter(func(issue: Dictionary) -> bool: return not before.has(String(issue.message)))
	_check(added.size() == 1 and LOOP_WORD in String(added[0].message), "同梱の作品でも輪の一件だけが増える（%d件）" % added.size())


# 2. 条件が Lua の値次第なら「注意」。誤りにはしない。
func _check_conditional_loop() -> void:
	var found := _loop_issues(_data([_loop_event('return chapter_value("step") == nil')]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "warning", "条件次第の輪は注意にとどめる")
	if found.size() == 1:
		_check("条件の結果によっては" in String(found[0].message) and "「判定」（Lua条件）→「章の値」（Lua変更）→「判定」" in String(found[0].message),
			"条件次第であることと場面のつながりを示す")
	_check(_errors(_data([_loop_event("return choice == 1")])) == 0, "読み取れない条件は誤りにしない")


# 3. クリックや選択、戦闘の結果を待つ場面をはさむ輪は出さない。
func _check_waiting_loops() -> void:
	var waits := {
		"会話": {"id": "wait", "kind": "dialogue", "speaker": "", "text": "もう一度", "next": "check"},
		"選択肢": {"id": "wait", "kind": "choice", "text": "どうする", "options": [
			{"value": "again", "label": "もう一度", "next": "check"}, {"value": "stop", "label": "やめる", "next": "done"}]},
		"演出": {"id": "wait", "kind": "shot", "shot": {"duration": 1.0, "tracks": []}, "next": "check"},
		"戦闘": {"id": "wait", "kind": "battle", "base": "west", "win": "check", "lose": "done"},
	}
	for kind: String in waits:
		var event := _loop_event("return true")
		event.nodes[2].next = "wait"
		event.nodes.append(waits[kind])
		var data := _data([event])
		_check(Flow.validate(event).is_empty(), "%sをはさむ台本は正しい形" % kind)
		_check(_loop_issues(data).is_empty(), "%sをはさむ意図的な輪は出さない" % kind)


# 4. 輪を抜ける道があるときの扱い。
func _check_exits() -> void:
	# 常に偽で、輪の側へ進まない（輪に入れない）なら出さない。
	_check(_loop_issues(_data([_loop_event("return false")])).is_empty(), "輪へ進まない常に偽の条件は出さない")
	# 条件の両方の行き先が輪へ戻るなら、Lua の中身に関係なく抜けられないので誤り。
	var both := _loop_event("return choice == 1")
	both.nodes[1].no = "write"
	_check(_errors(_data([both])) == 1, "両方の行き先が輪へ戻る条件は誤り")
	# 二つの道に分かれても、どちらも輪へ戻るだけなら抜けられないので誤り（一件にまとめる）。
	var split := _loop_event("return choice == 1")
	split.nodes[1].no = "other"
	split.nodes.append({"id": "other", "kind": "lua_effect", "title": "別の値", "lua": "", "next": "check"})
	var found := _loop_issues(_data([split]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "error", "どの道も輪へ戻るなら誤りを一件だけ示す")
	# 輪の途中の別の条件で結末へ抜けられるなら、条件次第として注意。
	var escape := _loop_event("return true")
	escape.nodes[2].next = "gate"
	escape.nodes.append({"id": "gate", "kind": "branch", "title": "門", "lua": "return choice == 1", "yes": "check", "no": "done"})
	found = _loop_issues(_data([escape]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "warning", "途中で抜けられる輪は注意にとどめる")
	# 開始から入れない輪は、遊ぶ人が通らないので出さない。
	var unused := _loop_event("return true")
	unused.nodes[0].next = "done"
	_check(_loop_issues(_data([unused])).is_empty(), "開始から入れない輪は出さない")


# 5. 本編の自動進行と同じ場面の種類を見ていることを、実際の再生で確かめる（本編の止め方は従来どおり）。
func _check_runtime() -> void:
	var flow := Flow.new()
	_check(flow.start(_loop_event("return true")) and flow.current_id == "talk", "会話で止まる")
	_check(not flow.next() and "輪になっています" in flow.problem, "会話の後で本編が輪を止める")
	var event := _loop_event("return true")
	event.nodes[2].next = "wait"
	event.nodes.append({"id": "wait", "kind": "dialogue", "speaker": "", "text": "もう一度", "next": "check"})
	flow = Flow.new()
	flow.apply_world_changes = _accept_changes
	flow.start(event)
	_check(flow.next() and flow.current_id == "wait" and flow.problem.is_empty(), "会話をはさむ輪は本編でも止めない")
	_check(flow.next() and flow.current_id == "wait", "会話をはさむ輪は何度でも回れる")


# 6. 同梱の戦略作品には新しい指摘を出さない。
func _check_bundled() -> void:
	var dir := DirAccess.open("res://data/strategy")
	var names := Array(dir.get_files()).filter(func(file: String) -> bool: return file.get_extension() == "json")
	names.sort()
	var count := 0
	for file: String in names:
		var data: Variant = Loader.load_json("res://data/strategy/" + file)
		if not data is Dictionary or not data.has("events"):
			continue
		count += 1
		var found := _loop_issues(data)
		_check(found.is_empty(), "同梱の %s に輪の指摘を出さない%s" % [file, "" if found.is_empty() else "：" + String(found[0].message)])
	_check(count > 0, "同梱の作品を調べた（%d本）" % count)


# 検査の結果から、この Issue の指摘だけを取り出す。
func _loop_issues(data: Dictionary) -> Array[Dictionary]:
	var picked: Array[Dictionary] = []
	for issue: Dictionary in Inspector.inspect(data):
		if LOOP_WORD in String(issue.message):
			picked.append(issue)
	return picked


func _errors(data: Dictionary) -> int:
	return _loop_issues(data).filter(func(issue: Dictionary) -> bool: return Inspector.severity_of(issue) == "error").size()


# 会話 → 条件 →（真）章の値を書く変更 → 同じ条件、（偽）結末。
func _loop_event(condition: String) -> Dictionary:
	return {"id": "loop", "name": "物見の章", "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "title": "会話", "speaker": "", "text": "様子を見よう", "next": "check"},
		{"id": "check", "kind": "branch", "title": "判定", "lua": condition, "yes": "write", "no": "done"},
		{"id": "write", "kind": "lua_effect", "title": "章の値", "lua": 'set_chapter_value("step", 1)', "next": "check"},
		{"id": "done", "kind": "end", "title": "結末", "text": "終わり"}]}


# 本編の代わりに、まとめて届いた変更をそのまま受け取る（反映の失敗にしない）。
func _accept_changes(_changes: Dictionary) -> String:
	return ""


# 同梱の作品（作業場の町）のイベントを、指定の台本だけに差し替える。
func _bundled_with(event: Dictionary) -> Dictionary:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.events = [event]
	scenario.intro_events = {"blue": event.id}
	return scenario


func _data(events: Array) -> Dictionary:
	return {
		"factions": [{"id": "blue", "name": "青", "capital": "west"}],
		"bases": [{"id": "west", "name": "西の町", "owner": "blue"}],
		"persons": [], "events": events, "intro_events": {"blue": events[0].id},
	}


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
		print("OK ", message)
	else:
		_failed += 1
		print("NG ", message)
