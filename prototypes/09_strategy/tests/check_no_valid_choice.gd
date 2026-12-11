# #1249：選べる選択肢（文字が空白だけでないもの）が1つもない場面を、作品の検査と本編の両方で扱えるか確かめる。
# 検査：0件・空白だけは誤り（場面名・IDと直し方つき）。1つでも文字のある選択肢があれば誤りにしない。
# 本編：古い作品でこの場面に来ても止まったままにせず、選んだ値を記録せずに物語を中断して地図へ戻れる。
extends SceneTree

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Loader := preload("res://scripts/data_loader.gd")
const NO_CHOICE := "選べる選択肢がありません"
var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_inspector()
	await _check_story()
	print("選べる選択肢のない場面：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# ---------- 作品の検査 ----------
func _check_inspector() -> void:
	# 1. 選択肢が0件 → 誤り。場面名・ID・直し方を示し、一覧からその場面を開ける。
	var found := _no_choice_issues(_data([]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "error", "0件の選択肢を誤りとして示す")
	if found.size() == 1:
		var message := String(found[0].message)
		_check("門の問い" in message and "ask" in message and "1つもありません" in message, "場面名・IDと原因（0件）を示す")
		_check("文字を入れる" in message and "選択肢を追加する" in message and "場面の種類を変え" in message, "直し方を案内する")
		_check(found[0].get("node") == "ask" and found[0].get("route") == "event", "その場面へ案内できる")
	# 2. 空白だけ（半角・全角・空文字の混在）→ 誤り。行ごとの既存の指摘も残す。
	var blank := _data([_option(" "), _option("　"), _option("")])
	found = _no_choice_issues(blank)
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "error" and "すべて空" in String(found[0].message),
		"空白だけの選択肢を誤りとして示す")
	var rows := Inspector.inspect(blank).filter(func(i: Dictionary) -> bool: return "行目の文字が空" in String(i.message))
	_check(rows.size() == 3, "行ごとの空の指摘はこれまでどおり出す")
	# 3. 1つ有効 → この誤りは出さない。
	_check(_no_choice_issues(_data([_option("東へ")])).is_empty(), "文字のある選択肢が1つあれば誤りにしない")
	# 4. 有効＋空白 → この誤りは出さず、空白の行だけを既存の指摘で示す。
	var mixed := _data([_option("東へ"), _option(" 　")])
	_check(_no_choice_issues(mixed).is_empty(), "有効と空白が混ざるときは誤りにしない")
	var mixed_rows := Inspector.inspect(mixed).filter(func(i: Dictionary) -> bool: return "2 行目の文字が空" in String(i.message))
	_check(mixed_rows.size() == 1, "空白の行は既存の指摘のまま")
	# 5. 前後に空白のある文字は有効（#1248 の判定を共有する）。
	_check(_no_choice_issues(_data([_option("　北　")])).is_empty(), "前後の空白だけでは無効にしない")
	# 6. 行の形が壊れている（文字の欄が数値）なら、保存形式の検査に任せてこの誤りは出さない。
	_check(_no_choice_issues(_data([{"label": 3, "value": "", "next": "done"}])).is_empty(), "壊れた行は保存形式の検査に任せる")
	# 7. 保存形式は変えない：検査しても作品の中身は書き換えない。
	var data := _data([_option(" ")])
	var before := JSON.stringify(data)
	Inspector.inspect(data)
	_check(JSON.stringify(data) == before, "検査で作品を書き換えない")


# 検査の結果から、この Issue の指摘だけを取り出す。
func _no_choice_issues(data: Dictionary) -> Array[Dictionary]:
	var picked: Array[Dictionary] = []
	for issue: Dictionary in Inspector.inspect(data):
		if NO_CHOICE in String(issue.message):
			picked.append(issue)
	return picked


func _option(label: Variant) -> Dictionary:
	return {"label": label, "value": "", "next": "done"}


# 選択肢の場面1つと結末だけを持つ、小さな作品。
func _data(options: Array) -> Dictionary:
	return {
		"factions": [{"id": "blue", "name": "青", "capital": "west"}],
		"bases": [{"id": "west", "name": "西の町", "owner": "blue"}],
		"persons": [], "intro_events": {"blue": "gate"},
		"events": [{"id": "gate", "name": "門の章", "start": "ask", "nodes": [
			{"id": "ask", "kind": "choice", "title": "門の問い", "text": "どの門へ？", "options": options},
			{"id": "done", "kind": "end", "text": "終わり"}]}],
	}


# ---------- 本編 ----------
func _check_story() -> void:
	var game: Node = await _start_game([_option(" "), _option("　")])
	var view: Control = game._story_view
	_check(is_instance_valid(view) and view.flow.current_id == "ask", "選べる選択肢がなくても場面は開く")
	var stop := view.find_child("StoryNoChoiceAbandon", true, false) as Button
	_check(stop != null and view.find_child("StoryNoChoiceReason", true, false) != null, "理由と中断の道を示す")
	_check(not view.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text.strip_edges().is_empty()),
		"空白のボタンは出さない")
	if stop != null:
		stop.pressed.emit()
		await process_frame
		_check(game._story_view == null and game.core.story.is_empty(), "［物語を中断して戦略地図へ］で地図へ戻る")
		_check(game.core.log_lines.any(func(line: Variant) -> bool: return "中断" in str(line) and "選択肢" in str(line)),
			"選択肢がないため中断したと記録に残す")
	root.get_node("Bridge").core = null
	# 対照：文字のある選択肢が1つあれば、従来どおりそれだけを選べて中断の道は出さない。
	game = await _start_game([_option("東へ"), _option(" ")])
	view = game._story_view
	_check(view.find_child("StoryNoChoiceAbandon", true, false) == null and _find_button(view, "東へ") != null,
		"有効な選択肢があれば従来どおり")
	root.get_node("Bridge").core = null


# 青勢力の導入イベントが、指定の選択肢の場面から始まる作品を開く（検査を通さない古い作品の再現）。
func _start_game(options: Array) -> Node:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.events = [{"id": "gate", "name": "門の章", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "title": "門の問い", "text": "どの門へ？", "options": options},
		{"id": "done", "kind": "end", "text": "終わり"}]}]
	scenario.intro_events = {"blue": "gate"}
	root.get_node("Bridge").core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_builtin_story(scenario)
	game._start_new("blue")
	return game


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
