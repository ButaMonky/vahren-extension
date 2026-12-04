# 進めない結末の検査と、実際の編集画面でつなぎ直す手順を確かめる。
extends SceneTree

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 勝ちは結末へ、負けだけ閉じた会話へ進む作品を用意する。
func _draft() -> Dictionary:
	var data: Dictionary = Loader.load_json(WORKSHOP)
	data.intro_events = {"blue": "route_demo", "red": "route_demo"}
	data.events = [{"id":"route_demo", "name":"峠の見張り", "start":"battle", "nodes":[
		{"id":"battle", "kind":"battle", "title":"峠の戦い", "base":"workshop_city", "win":"finish", "lose":"loop"},
		{"id":"loop", "kind":"dialogue", "title":"消えない霧", "text":"道が見つからない。", "next":"loop"},
		{"id":"finish", "kind":"end", "title":"峠を越えた", "text":"道が開いた。"},
		{"id":"draft", "kind":"dialogue", "title":"未使用の下書き", "text":"調整中。", "next":"draft"},
	]}]
	return data


func _run() -> void:
	_check(_warnings(Loader.load_json(WORKSHOP)).is_empty(), "通常のシナリオは結末まで進める")
	var data := _draft()
	var warnings := _warnings(data)
	_check(warnings.size() == 1 and warnings[0].node == "loop", "負けた先の閉じた流れだけ案内し、未使用の下書きは除く")
	var branch: Dictionary = data.events[0].nodes[1]
	branch.merge({"kind":"branch", "lua":"return false", "yes":"loop", "no":"finish"}, true)
	_check(_warnings(data).is_empty(), "Lua条件に結末へ出る接続があれば、条件式を走らせずに検査を終える")

	data = _draft()
	data.intro_events = {"blue":"a"}
	data.events = [
		{"id":"a", "name":"峠の章", "start":"out", "nodes":[{"id":"out", "kind":"end", "next_event":"b"}]},
		{"id":"b", "name":"港の章", "start":"out", "next_event":"a", "nodes":[{"id":"out", "kind":"end"}]},
	]
	warnings = _warnings(data)
	_check(warnings.size() == 1 and warnings[0].id == "a" and warnings[0].node == "out",
		"場面ごとの次章と章共通の次章をたどり、章をまたぐ循環を案内する")
	data.events[1].nodes[0].next_event = ""
	_check(_warnings(data).is_empty(), "結末の明示的な「次章なし」を章共通の設定より優先する")

	await _walk_ui()
	print("結末までの経路の検査　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 実際の検査窓の行から対象を選び、同じ作品のリンクを直す。
func _walk_ui() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = _draft()
	root.add_child(editor)
	await process_frame
	var original := JSON.stringify(editor.doc.data)
	_press(editor, "作品の検査…")
	var issues := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var row := _loop_row(issues)
	if _check(row >= 0 and JSON.stringify(editor.doc.data) == original, "検査で作品を変えず、問題の場面を案内する"):
		var path := OS.get_environment("VAHREN_STORY_ROUTE_CAPTURE")
		if not path.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var window := issues.get_window()
			_check(window.get_texture().get_image().save_png(path) == OK, "問題の一覧を画面で確認")
		issues.select(row)
		_press(issues.get_window(), "問題の場所へ")
		await process_frame
		await process_frame
		var events := editor.get_child(editor.get_child_count() - 1)
		if _check(events.has_method("_node") and events._node().get("id") == "loop", "選んだ行から問題の会話を開く"):
			var fields: Array[Node] = events._fields.get_children()
			var changed := false
			for index in range(fields.size() - 1):
				var caption := fields[index] as Label
				if caption == null or caption.text != "クリック後":
					continue
				var options := fields[index + 1] as OptionButton
				for i in options.item_count:
					if options.get_item_text(i) == "結末　峠を越えた":
						options.select(i)
						options.item_selected.emit(i)
						changed = true
						break
				break
			_check(changed and events._node().next == "finish" and events._event().start == "battle",
				"会話の接続欄だけを直し、負けた後の結末へつなぐ")
			_press(events, "地図に戻る")
			await process_frame
			_press(editor, "作品の検査…")
			issues = editor.find_child("StrategyProjectIssues", true, false) as ItemList
			_check(issues != null and _loop_row(issues) < 0, "同じ作品を検査し直すと問題が消える")
	editor.free()


func _warnings(data: Dictionary) -> Array[Dictionary]:
	return Inspector.inspect(data).filter(func(issue: Dictionary) -> bool: return _blocked_path(issue))


func _blocked_path(issue: Dictionary) -> bool:
	return "結末へ進む道" in String(issue.get("message", ""))


func _loop_row(list: ItemList) -> int:
	if list != null:
		for i in list.item_count:
			if _blocked_path(list.get_item_metadata(i)):
				return i
	return -1


func _press(node: Node, label: String) -> bool:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(node, label)


func _check(ok: bool, text: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", text)
	return ok
