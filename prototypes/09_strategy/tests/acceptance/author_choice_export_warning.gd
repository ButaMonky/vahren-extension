# Private acceptance leaf for the current official author flow; no physical/pixel claim.
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const CITY := "res://data/strategy/city_workshop.json"
const VIEW := "res://scripts/strategy/scenario_event_editor.gd"
const MENU := "res://tests/strategy_menu_test_input.gd"
const CITY_SHA := "836e6284b716a3e6cfe645e11a737136eb713a65bfcf8835581d7b3d9a3612b5"
const MENU_SHA := "5e1e16b31694fde4e9068d8eef4a496b73bceda911742ba4d3a323a30118c28e"
const OLD_SHA := "ebbb887202c84d72349298a9a54456b5ed00ae1b725a6d23e8bf2ccd99cba29a"
const NEW_SHA := "6b0a1c459bc95f5eae66b5798bfaf49fd703ba86325f511a6daf5f0f169d0cff"
const OLD_COPY := "⚠ この選択肢の文字が空です。空のままでは下見・書き出しができません。"
const NEW_COPY := "⚠ 空欄は本編に出ません。下見は空欄、配布は全行が空欄だと止まります。"
const INTENT := "MIXED_WARNING_COPY"
const TOTAL := 30
var _passed := 0
var _intents: Array[String] = []
var _holds: Array[String] = []
var _completed: Array[String] = []
var _arm := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var profile := OS.get_environment("DOT5_CHOICE_GUIDANCE_PROFILE")
	var user_data := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	if not _check(DisplayServer.get_name().to_lower() == "headless" and AudioServer.get_driver_name() == "Dummy"
			and OS.get_cmdline_user_args().is_empty() and profile.is_absolute_path()
			and profile.simplify_path().trim_suffix("/") == user_data, "RUNTIME_ADMISSION"):
		_finish()
		return
	var sha := FileAccess.get_sha256(VIEW)
	_arm = "old" if sha == OLD_SHA else ("candidate" if sha == NEW_SHA else "")
	if not _check(not _arm.is_empty() and FileAccess.get_sha256(CITY) == CITY_SHA
			and FileAccess.get_sha256(MENU) == MENU_SHA, "SOURCE_PINS"):
		_finish()
		return
	await _case(false)
	if _holds.is_empty():
		await _case(true)
	_finish()

func _case(all_blank: bool) -> void:
	var tag := "all-blank" if all_blank else "mixed"
	var loaded: Variant = Loader.load_json(CITY)
	if not _check(loaded is Dictionary, "STOCK_CITY_PARSE:" + tag):
		return
	var city: Dictionary = loaded
	city.events = [{"id": "gate", "name": "門の章", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "title": "門の問い", "text": "どの門へ？", "options": [
			{"label": " " if all_blank else "東へ", "value": "east", "next": "done"},
			{"label": "　", "value": "other", "next": "done"}]},
		{"id": "done", "kind": "end", "text": "終わり"}]}]
	city.intro_events = {"blue": "gate"}
	var map := Editor.new()
	map.initial_data = city
	root.add_child(map)
	await process_frame
	var snapshot := JSON.stringify(map.doc.data)
	var session: Dictionary = map.work_session().duplicate(true)
	var export_error := Inspector.export_problem(map.doc.data, map.doc._portable_root)
	_check(("選べる選択肢がありません" in export_error) if all_blank else export_error.is_empty(),
		"実配布ゲートの契約 all=" + str(all_blank))
	if not _check(Menu.press_item(map, "作品の検査…"), "通常メニューから検査 all=" + str(all_blank)):
		map.queue_free()
		await process_frame
		return
	var list := map.find_child("StrategyProjectIssues", true, false) as ItemList
	var filter := map.find_child("StrategyProjectFilter", true, false) as OptionButton
	if not _check(list != null and filter != null and list.is_visible_in_tree() and filter.is_visible_in_tree(), "通常の検査一覧"):
		map.queue_free()
		await process_frame
		return
	var filter_index := 1 if all_blank else 2
	filter.select(filter_index)
	filter.item_selected.emit(filter_index)
	var index := -1
	for j in list.item_count:
		var row: Dictionary = list.get_item_metadata(j)
		if row.get("route") == "event" and row.get("id") == "gate" and row.get("node") == "ask" \
				and Inspector.severity_of(row) == ("error" if all_blank else "warning"):
			var msg := String(row.get("message", ""))
			var matches := ("選べる選択肢がありません" in msg) if all_blank else ("2 行目の文字が空" in msg)
			if matches:
				index = j
				break
	if not _check(index >= 0, "誤り/注意の正しい候補 all=" + str(all_blank)):
		map.queue_free()
		await process_frame
		return
	list.select(index)
	list.item_selected.emit(index)
	if not _check(_press(map, "問題の場所へ"), "正規の問題の場所へ all=" + str(all_blank)):
		map.queue_free()
		await process_frame
		return
	await process_frame
	var workspace: Control
	for child: Node in map.get_children():
		var chapter := child.find_child("EventChoiceLabel2", true, false) as LineEdit
		if chapter != null and chapter.is_visible_in_tree():
			workspace = child as Control
			break
	if not _check(workspace != null and workspace._event().get("id", "") == "gate" and workspace._node().get("id", "") == "ask",
			"章と場面の正しい入力欄が開く"):
		map.queue_free()
		await process_frame
		return
	var warning := workspace.find_child("EventChoiceEmpty2", true, false) as Label
	_check(warning != null and warning.is_visible_in_tree(), "空欄だけの注意ラベルを表示")
	if warning == null or not _copy(warning.text, all_blank):
		map.queue_free()
		await process_frame
		return
	_check(_press(workspace, "冒頭から下見"), "通常の下見入口 all=" + str(all_blank))
	await process_frame
	var refused_row := "1 行目の文字が空" if all_blank else "2 行目の文字が空"
	_check(not is_instance_valid(workspace._preview) and refused_row in String(workspace._status.text),
		"下見は既存の空行検査で止まる")
	_check(JSON.stringify(map.doc.data) == snapshot and map.work_session() == session
			and FileAccess.get_sha256(CITY) == CITY_SHA, "NO_SAVE_OR_PROJECT_CHANGE:" + tag)
	var event_id := workspace.get_instance_id()
	var pressed := _press(workspace, "地図に戻る")
	await process_frame
	await process_frame
	_check(pressed and not is_instance_id_valid(event_id) and map.is_visible_in_tree(), "NORMAL_CLOSE:" + tag)
	var map_id := map.get_instance_id()
	map.queue_free()
	await process_frame
	await process_frame
	_check(not is_instance_id_valid(map_id), "OWNED_MAP_RETIRED:" + tag)
	if _holds.is_empty():
		_completed.append(tag)

func _copy(value: String, all_blank: bool) -> bool:
	if all_blank:
		return _check(value == (OLD_COPY if _arm == "old" else NEW_COPY), "ALL_BLANK_WARNING_COPY")
	if _arm == "old" and value == OLD_COPY and _intents.is_empty():
		_intents.append(INTENT)
		print("FIXED5_CHOICE_INTENT " + INTENT)
		return true
	return _check(_arm == "candidate" and value == NEW_COPY, INTENT)

func _press(context: Node, caption: String) -> bool:
	var matches: Array[Button] = []
	for b: Button in context.find_children("*", "Button", true, false):
		if b.text == caption and b.is_visible_in_tree() and not b.disabled:
			matches.append(b)
	if matches.size() != 1:
		return false
	matches[0].pressed.emit()
	return true

func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_holds.append(label)
		print("FIXED5_CHOICE_HOLD " + label)
	return ok

func _finish() -> void:
	var legacy := _arm == "old" and _intents == [INTENT]
	var current := _arm == "candidate" and _intents.is_empty()
	var intact := _completed == ["mixed", "all-blank"] and _passed + _intents.size() == TOTAL
	if _holds.is_empty() and (not intact or not (legacy or current)):
		_holds.append("RECEIPT_SHAPE")
	var exit_code := 2 if not _holds.is_empty() else (1 if legacy else 0)
	print("FIXED5_CHOICE_DONE " + JSON.stringify({"arm": _arm, "ok": _passed, "intent": _intents,
		"hold": _holds, "completed": _completed, "os": exit_code, "input": "stock control signals",
		"saved": false, "exported": false, "physical": false, "pixels": false}))
	quit(exit_code)
