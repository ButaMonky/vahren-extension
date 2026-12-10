# 章の選択をLua欄で記録し、作者の下見と通常戦闘を経て読み直す。
extends "res://tests/editor_chapter_road_access.gd"

const WRITE_CHOICE := "set_chapter_value('bridge_route', choice_value())"


# 見本の土地と部隊をそのまま使い、選択と戦闘の結果を読む短い章にする。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "渡し橋の見本を章の編集に開く " + doc.problem):
		var scenario := doc.data.duplicate(true)
		scenario.events[0].start = "choose"
		scenario.events[0].nodes = [
			{"id": "choose", "kind": "choice", "text": "橋の先で待つ工事隊をどう迎える？", "options": [
				{"label": "柵を守る", "value": "defend", "next": "record"},
				{"label": "港で待つ", "value": "wait", "next": "record"}]},
			{"id": "record", "kind": "lua_effect", "lua": "", "next": "report"},
			{"id": "report", "kind": "dialogue", "speaker": "ミオ", "text": "どうするか記録しました。", "next": "route"},
			{"id": "route", "kind": "branch", "lua": "return chapter_value('bridge_route') == 'defend'",
				"yes": "defend", "no": "waiting"},
			{"id": "defend", "kind": "battle", "base": "pass", "win": "result", "lose": "result", "retreat": "result"},
			{"id": "result", "kind": "branch",
				"lua": "return chapter_value('bridge_route') == 'defend' and battle_timed_out()",
				"yes": "rescue", "no": "wrong"},
			{"id": "rescue", "kind": "end", "text": "時間まで柵を守り、工事隊を迎えた。"},
			{"id": "waiting", "kind": "end", "text": "港で工事隊を待った。"},
			{"id": "wrong", "kind": "end", "text": "戦いの経過が違った。"}]
		if await _author_choices(scenario):
			await _play_choices(scenario)
	print("章の記録の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 作者がLuaを入力し、待つ方の選択と記録を下見する。
func _author_choices(scenario: Dictionary) -> bool:
	var editor := Events.new()
	editor.scenario = scenario
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	var source := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	var ok := _check(source != null and source.is_visible_in_tree(), "作者画面でLua変更の入力欄を開く")
	if ok:
		source.grab_focus()
		source.insert_text_at_caret(WRITE_CHOICE)
		await process_frame
		ok = _check(scenario.events[0].nodes[1].lua == WRITE_CHOICE and _press(editor, "冒頭から下見"),
			"作者が入力したLuaを台本に反映し冒頭から下見する")
	if ok:
		var original := scenario.duplicate(true)
		var view := editor._preview
		ok = _check(view != null and _press(view, "港で待つ") and view.flow.current_id == "report",
			"作者の下見で港で待つ選択を押す")
		if ok:
			_check(_has_text(view, "章の記録の下見") and _has_text(view, "bridge_route") and _has_text(view, "wait"),
				"選んだ値を章の記録の下見で読める")
			var capture := OS.get_environment("VAHREN_CHAPTER_VALUES_CAPTURE")
			if not capture.is_empty() and DisplayServer.get_name() != "headless":
				await process_frame
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png(capture) == OK, "章の記録の下見を撮影する")
			_check(_press(view, "次へ") and view.flow.current_id == "waiting" and scenario == original,
				"下見の記録を読んで港の結末へ分岐し、元の作品は変更しない")
	editor.queue_free()
	await process_frame
	return ok


# 通常開始で別の選択を記録し、保存・再開を挟んで実際の戦闘結果を章に返す。
func _play_choices(scenario: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = scenario
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "通常のタイトルから渡し守を選ぶ"):
		return
	var story: Node = game._story_view
	if not _check(_press(story, "柵を守る") and story.flow.current_id == "report"
			and game.core.chapter_values.get("bridge_route") == "defend", "通常プレイで柵を守る選択を記録する"):
		return
	if not _check(_press(story, "次へ") and story.flow.current_id == "defend" and _press(story, "戦略地図へ"),
			"記録した値で出撃を待つ場面に進む"):
		return

	var bridge := root.get_node("Bridge")
	var slot := 4200 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var saved: bool = bridge.save_game(slot)
	var loaded: bool = saved and bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(bridge.save_path(slot))
	if not _check(loaded, "選択後の戦略を保存して開き直す"):
		return
	game._after_load()
	_check(game.core.chapter_values.get("bridge_route") == "defend", "再開後も柵を守る記録を読める")

	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	for index in game.person_list.item_count:
		if game.person_list.get_item_metadata(index) == "mio":
			game.person_list.select(index)
	game._refresh_formation_selection()
	if not _check(_press(game, "出撃") and "pass" in game._targets(), "港の部隊に柵への出撃を命じる"):
		return
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃窓から柵の戦闘へ入る"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	while battle.sim.winner == -1 and battle.sim.tick < 100:
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner == 2, "戦闘を時間切れまで進める"):
		return
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	if not _check(_press(game.dialog, "閉じる [Esc]"), "戦闘結果の窓を閉じて章に戻る"):
		return
	game.set_process(true)
	await process_frame
	await process_frame
	game.set_process(false)
	story = game._story_view
	_check(story != null and story.flow.current_id == "rescue" and _has_text(story, "工事隊を迎えた")
		and game.core.chapter_values.get("bridge_route") == "defend",
		"再開前に記録した選択と実際の戦闘結果を両方使って工事隊の結末に進む")
