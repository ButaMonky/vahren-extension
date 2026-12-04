# 入力したLuaを保存し、下見と実際の分岐を照合する。
extends SceneTree

const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const SOURCE := "local text = [[a\\nb]]\nreturn faction_id() == 'blue' and choice_value() == '' and battle_result() == '' and text == [[a\\nb]]"
var passed := 0
var failed := 0
var edits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "gate", "name": "峠の検問", "start": "branch", "nodes": [
		{"id": "branch", "title": "通行先を決める", "kind": "branch", "lua": SOURCE, "yes": "east", "no": "west"},
		{"id": "east", "title": "東の門", "kind": "end", "text": "東の門"},
		{"id": "west", "title": "西の門", "kind": "end", "text": "西の門"}]}]
	data.intro_events = {"blue": "gate", "red": "gate"}
	var editor := Editor.new()
	editor.scenario = data
	editor.edited.connect(func(): edits += 1)
	root.add_child(editor)
	var lua := editor.find_child("ScenarioConditionLua", true, false) as CodeEdit
	var choice := editor.find_child("ScenarioConditionChoice", true, false) as LineEdit
	var battle := editor.find_child("ScenarioConditionBattle", true, false) as OptionButton
	var check := editor.find_child("ScenarioConditionCheck", true, false) as Button
	var result := editor.find_child("ScenarioConditionResult", true, false) as Label
	var examples := editor.find_child("ScenarioConditionExamples", true, false) as MenuButton
	var faction := editor.find_child("PreviewFaction", true, false) as OptionButton
	if not _check(lua != null and choice != null and battle != null and check != null and result != null and examples != null,
			"Luaの入力欄と評価用の入力・用例を開く"):
		_finish(editor)
		return
	_check(lua.text == SOURCE and edits == 0, "既存の空文字とエスケープを開くだけでは書き換えない")
	var before := data.duplicate(true)
	check.pressed.emit()
	_check(result.text.contains("成立") and result.text.contains("東の門"), "選択値なしのLuaが成立し、行き先が見える")
	faction.select(1)
	faction.item_selected.emit(1)
	_check(result.text.is_empty(), "試す勢力を変えると古い結果が消える")
	check.pressed.emit()
	_check(result.text.contains("不成立") and result.text.contains("西の門"), "下見の勢力で異なる行き先が見える")
	faction.select(0)
	faction.item_selected.emit(0)
	choice.text = "進む"
	choice.text_changed.emit(choice.text)
	check.pressed.emit()
	_check(result.text.contains("不成立"), "日本語を含む選択の値も評価に渡せる")
	choice.text = ""
	choice.text_changed.emit(choice.text)
	battle.select(1)
	battle.item_selected.emit(1)
	check.pressed.emit()
	_check(result.text.contains("不成立"), "設定した勝敗も評価に渡せる")
	_check(data == before and edits == 0 and editor._preview == null, "試すだけでは作品や再生状態を変えない")
	var path := "user://lua-condition-%d.json" % Time.get_ticks_usec()
	var document := Document.new()
	document.begin_trial_edit(data, {})
	var reopened := Document.new()
	var saved := document.save(path) == OK and reopened.open(path) == OK
	_check(saved and reopened.data.events[0].nodes[0].lua == SOURCE, "Lua文字列が保存と再読込を経ても一致する")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var runtime := Flow.new()
	_check(saved and runtime.start(reopened.data.events[0], {"faction": "blue"})
		and runtime.current_id == "east" and runtime.start(reopened.data.events[0], {"faction": "red"})
		and runtime.current_id == "west", "再読込した作品を本番の分岐で再生する")
	lua.text = "-- 表示する行\nreturn )"
	lua.text_changed.emit()
	check.pressed.emit()
	_check(result.text.contains("Lua") and result.text.contains(":2:"), "構文エラーにLuaの2行目が出る")
	lua.text = "return 2"
	lua.text_changed.emit()
	check.pressed.emit()
	_check(result.text.contains("true") and result.text.contains("false"), "真偽値を返さないLuaの理由が出る")
	lua.text = ""
	lua.text_changed.emit()
	examples.get_popup().id_pressed.emit(0)
	_check(lua.text.contains("faction_id()"), "用例を必要なときにLua欄へ挿入できる")
	lua.text = SOURCE
	lua.text_changed.emit()
	battle.select(0)
	battle.item_selected.emit(0)
	var capture := OS.get_environment("VAHREN_LUA_CONDITION_CAPTURE")
	if not capture.is_empty():
		await process_frame
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			event.position = check.get_global_rect().get_center()
			event.global_position = event.position
			root.push_input(event, true)
		_check(result.text.contains("成立") and result.text.contains("東の門"), "実画面で押して成立の行き先を表示")
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080のイベント編集画面を撮影")
	_finish(editor)


func _finish(editor: Control) -> void:
	editor.queue_free()
	await process_frame
	print("戦略イベントのLua条件　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
