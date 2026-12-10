# 章に開始条件を記入し、本編の優先順位・出撃待ち・保存再開を確かめる。
extends "res://tests/editor_chapter_battlefield.gd"

const Chapters := preload("res://scripts/strategy/scenario_event_editor.gd")
const StoryFlow := preload("res://scripts/strategy/scenario_event.gd")
const LAMP := "return chapter_value('lamp_lit') == true"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "渡し橋の戦場を持つ作品を開く"):
		_arrange_chapters(doc.data)
		if await _author_settings(doc.data):
			var path := "user://trigger-trial-%d.json" % Time.get_ticks_usec()
			var opened := Authoring.new()
			if _check(doc.save(path) == OK and opened.open(path) == OK, "条件と優先度を保存・再読込する"):
				await _campaign(opened.data)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
	if _owns_quick_save and FileAccess.file_exists(_bridge.save_path(0)):
		DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("戦略イベントの自動開始　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _chapter(id: String, title: String, condition := "", priority := 0) -> Dictionary:
	var chapter := {"id": id, "name": title, "start": "talk", "nodes": [
		{"id": "talk", "kind": "dialogue", "speaker": "灯台守", "text": title, "next": "end"},
		{"id": "end", "kind": "end", "text": title + "を終えた。"}]}
	if not condition.is_empty(): chapter.trigger_lua = condition
	if priority != 0: chapter.trigger_priority = priority
	return chapter


func _arrange_chapters(scenario: Dictionary) -> void:
	var opening := _chapter("intro", "出撃せよ", "return true", 1000)
	opening.nodes[0].next = "sortie"
	opening.nodes.insert(1, {"id": "sortie", "kind": "battle", "base": "pass", "win": "end", "lose": "end"})
	var bell := _chapter("bell", "見張りの鐘", "return true", 25)
	bell.nodes[0].next = "light"
	bell.nodes.insert(1, {"id": "light", "kind": "lua_effect", "lua": "set_chapter_value('lamp_lit', true)", "next": "end"})
	scenario.intro_events = {"ferrymen": "intro"}
	# 低い優先度を先に置き、同点の二章だけが作品順になることを区別する。
	scenario.events = [_chapter("default_order", "出航の合図", "return true"),
			_chapter("late", "海峡に灯がともる"), opening, bell,
			_chapter("watch", "橋の巡回", "return true", 25),
			_chapter("never", "暗礁の知らせ", "return false", 999)]


func _author_settings(scenario: Dictionary) -> bool:
	var event: Dictionary = scenario.events[1]
	var editor := Chapters.new()
	editor.scenario = scenario
	root.add_child(editor)
	editor.select_event(1)
	await process_frame
	var section := editor.find_child("ScenarioEventTrigger", true, false) as FoldableContainer
	if section != null:
		section.folded = false
		await process_frame
	var code := editor.find_child("ScenarioEventTriggerLua", true, false) as CodeEdit
	var spin := editor.find_child("ScenarioEventTriggerPriority", true, false) as SpinBox
	var result := editor.find_child("ScenarioEventTriggerResult", true, false) as Label
	var ok := _check(code != null and spin != null and result != null and spin.value == 0,
			"章の設定に開始条件と既定優先度0を表示")
	if ok:
		for trial: Array in [["return false", "不成立"], ["return true", "成立"], ["return (", "エラー"]]:
			code.text = trial[0]
			code.text_changed.emit()
			var before := scenario.duplicate(true)
			var clicked := _press(editor, "開始条件を試す")
			var shown := str(result.text)
			ok = _check(clicked and str(trial[1]) in shown and (trial[0] != "return true" or "不成立" not in shown)
					and scenario == before, "試した開始条件を判定し、作品の状態を保つ　" + trial[0]) and ok
		code.text = LAMP
		code.text_changed.emit()
		spin.value = 80
		ok = _check(event.get("trigger_lua") == LAMP and event.get("trigger_priority") == 80,
				"見張りの鐘が灯をともした時だけ、巡回より先に海峡の章を始める設定を入力") and ok
		if ok: _press(editor, "開始条件を試す")
		var capture := OS.get_environment("VAHREN_TRIGGER_CAPTURE")
		if ok and not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "開始条件を入力した作者画面を保存")
	editor.queue_free()
	await process_frame
	for invalid: Variant in [-1001, 1001, 0.5, "3"]:
		var bad := event.duplicate(true)
		bad.trigger_priority = invalid
		ok = _check(not StoryFlow.validate(bad).is_empty(), "優先度の範囲か型の誤りを拒む　" + str(invalid)) and ok
	return ok


func _campaign(scenario: Dictionary) -> void:
	if not _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブ枠を使う"): return
	_owns_quick_save = true
	var game := await _start_work(scenario)
	if not _check(_at(game, "intro", "talk"), "自動の条件が成立していても明示した開始章を先に表示"): return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ"), "明示章で出撃を待つ"): return
	game._refresh()
	await _settle_dispatch()
	if not _check(not is_instance_valid(game._story_view) and game.core.story.get("waiting") == true,
			"戦略画面を再表示しても出撃待ちを自動の章で上書きしない"): return
	var battle := await _sortie(game, "mio")
	if battle == null: return
	await _finish_sortie(battle)
	game = current_scene
	await _settle_dispatch()
	if not _check(game.dialog != null and not is_instance_valid(game._story_view)
			and _press(game.dialog, "閉じる [Esc]"), "戦闘から戻ると先に戦闘結果を表示"): return
	await _settle_dispatch()
	if not _check(_at(game, "intro", "end") and _press(game._story_view, "閉じる"),
			"自動の章に移る前に、出撃を待っていた章に戦闘結果を返す"): return
	await _settle_dispatch()
	if not _check(_at(game, "bell", "talk"), "条件が偽の高優先章を除き、同点の二章は作品順で鐘から開始"): return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "自動開始した鐘の章の途中でF5保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルから保存した戦略をロード"): return
	await _settle_dispatch()
	if not _check(_at(game, "bell", "talk") and _press(game._story_view, "次へ")
			and game.core.chapter_values.get("lamp_lit") == true, "同じ章へ戻り、章のLuaで実際に灯をともす"): return
	await _settle_dispatch()
	if not _check(_at(game, "bell", "end") and _press(game._story_view, "閉じる"),
			"世界の状態が変わっても今の章の結末を読んでから進む"): return
	for id: String in ["late", "watch", "default_order"]:
		await _settle_dispatch()
		if not _check(_at(game, id, "talk") and _press(game._story_view, "次へ")
				and _at(game, id, "end") and _press(game._story_view, "閉じる"), "再判定の優先順に一度だけ表示　" + id): return
	await _settle_dispatch()
	game._refresh()
	await _settle_dispatch()
	_check(not is_instance_valid(game._story_view) and game.core.story.is_empty(),
			"明示・自動で既に開いた全章が再発火せず、偽の章も開かない")
	# 明示的な冒頭章がない作品でも、最初の自分の手番から自動開始する。
	var fresh := scenario.duplicate(true)
	fresh.erase("intro_events")
	for event: Dictionary in fresh.events:
		if event.id == "intro":
			event.erase("trigger_lua")
			event.erase("trigger_priority")
	game = await _start_work(fresh)
	_check(_at(game, "bell", "talk"), "新しいプレイでは前の開始履歴を持ち込まず、最初の手番で条件を判定")


func _start_work(scenario: Dictionary) -> Node:
	var game := await _title()
	game._workshop_scenario = scenario
	game._open_title()
	_check(_press(game.dialog, "渡し守　（", true), "タイトルで渡し守を選択")
	await _settle_dispatch()
	return game


func _at(game: Node, id: String, node: String) -> bool:
	return is_instance_valid(game._story_view) and game.core.story.get("event", "") == id \
			and game._story_view.flow.current_id == node


func _settle_dispatch() -> void:
	for i in 4:
		await process_frame
