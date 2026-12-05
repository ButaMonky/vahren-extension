# 制作画面の初期レベル・章の訓練・通常出撃まで確認する。
extends "res://tests/editor_chapter_person_battle_bonuses.gd"

const PersonDialog := preload("res://scripts/strategy/scenario_person_editor.gd")
const CHANGE_LEVEL := "set_person_level('mio', person_level('mio') + 3)"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブ枠を使用"):
		var doc := AuthoringDocument.new()
		if _check(doc.open(WORK) == OK, "既存の作品を人材編集に開く") and await _edit_initial_level(doc):
			doc.data.name = "渡し守の指揮訓練"
			doc.data.intro_events = {"ferrymen": "training"}
			doc.data.events = [{"id": "training", "name": "部隊の訓練", "start": "initial", "nodes": [
				{"id": "initial", "kind": "branch", "lua": "return person_level('mio') == 3", "yes": "train", "no": "waiting"},
				{"id": "train", "kind": "lua_effect", "lua": "", "next": "report"},
				{"id": "report", "kind": "dialogue", "speaker": "ミオ", "text": "指揮の訓練を終えました。", "next": "judge"},
				{"id": "judge", "kind": "branch", "lua": "return person_level('mio') == 6", "yes": "ready", "no": "waiting"},
				{"id": "ready", "kind": "end", "text": "訓練の成果を峠で試す。"},
				{"id": "waiting", "kind": "end", "text": "先に訓練を続ける。"}]}]
			if await _edit_chapter_level(doc.data):
				var path := "user://chapter-person-level-%d.json" % OS.get_process_id()
				var reopened := AuthoringDocument.new()
				if _check(doc.save(path) == OK and reopened.open(path) == OK and reopened.data.persons[0].level == 3
						and reopened.data.events[0].nodes[1].lua == CHANGE_LEVEL, "初期レベルと章のLuaを作品の保存再開で確認"):
					await _play_level(reopened.data)
				if FileAccess.file_exists(path):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("人材レベルの制作画面と出撃 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _edit_initial_level(doc: AuthoringDocument) -> bool:
	var dialog := PersonDialog.new()
	dialog.document = doc
	root.add_child(dialog)
	dialog.popup_centered()
	await process_frame
	var level := dialog.find_child("StrategyPersonLevel", true, false) as SpinBox
	var troops := dialog.find_child("StrategyPersonTroops", true, false) as SpinBox
	var ok := _check(level != null and troops != null and level.is_visible_in_tree() and level.value == 1,
		"人材編集で既存の初期レベル1を表示")
	if ok:
		var before := troops.max_value
		level.get_line_edit().grab_focus()
		level.get_line_edit().text = "3"
		level.apply()  # 数値欄で Enter を押した・欄から離れたのと同じ
		ok = _check(doc.data.persons[0].level == 3 and troops.max_value == before + 2,
			"数値欄に打つとその場で初期レベルが入り、配下の入力上限も更新")
		if DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(dialog.get_texture().get_image().save_png("user://chapter-person-level.png") == OK, "初期レベルの人材画面を撮影")
	dialog.queue_free()
	await process_frame
	return ok


func _edit_chapter_level(work: Dictionary) -> bool:
	var editor := Chapters.new()
	editor.scenario = work
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	var source := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	var ok := _check(source != null, "レベルを変える章のLua欄を開く")
	if ok:
		source.grab_focus()
		source.insert_text_at_caret(CHANGE_LEVEL)
		await process_frame
		ok = _check(_press(editor, "冒頭から下見") and editor._preview != null
			and editor._preview.flow.current_id == "report", "作品の初期レベル3から訓練の下見を進める")
	if ok:
		var view = editor._preview
		_check(_shown(view, "レベルの下見　ミオ → Lv6（配下の定員 13人）"), "下見に訓練後のレベルと配下の定員を表示")
		_check(_press(view, "次へ") and view.flow.current_id == "ready" and work.persons[0].level == 3,
			"レベル6で分岐し、下見後も作品は初期レベル3")
	editor.queue_free()
	await process_frame
	return ok


func _play_level(work: Dictionary) -> void:
	var game := await _title()
	game._workshop_scenario = work
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "通常タイトルで作品を始める"): return
	await process_frame
	var story = game._story_view
	if not _check(story != null and story.flow.current_id == "report" and _press(story, "次へ")
			and story.flow.current_id == "ready" and _press(story, "閉じる"), "通常プレイで訓練して戦略画面へ進む"): return
	await process_frame
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "訓練の結果を戦略セーブに書き出す"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"通常タイトルから戦略を再開"): return
	await process_frame
	var person: Dictionary = game.core.persons.mio
	_check(person.level == 6 and person.exp == 0 and person.troops == int(work.persons[0].troops)
		and game.core.max_troops(person) == 13, "再開後もレベル・経験値・兵数・定員を確認")
	var battle := await _sortie(game, "mio")
	if battle == null: return
	battle.set_process(false)
	var stage: Dictionary = _bridge.battle_request.stage
	var index: int = stage._owners.find("mio")
	_check(index >= 0 and stage.squads[index].leader_level == 6, "再開後の通常戦闘の編成にレベル6の本人が入る")
