# 章のLuaを画面で入力し、戦略セーブを再開して通常出撃の能力補正を確認する。
extends "res://tests/editor_chapter_person_promotion.gd"

const AuthoringDocument := preload("res://scripts/strategy/scenario_authoring.gd")
const TRAINING := """set_person_battle_bonus('mio', 'hp', 15)
set_person_battle_bonus('mio', 'atk', 6)"""


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のセーブ枠で確認する"):
		var work: Dictionary = Loader.load_json(WORK).duplicate(true)
		work.name = "渡し守の鍛錬"
		work.equipment_defs = {"training_vest": {"name": "訓練着", "slot": "armor", "bonuses": {"hp": 12}, "resist": {}}}
		work.persons[0].equipment = {"armor": "training_vest"}
		work.intro_events = {"ferrymen": "training"}
		work.events = [{"id": "training", "name": "渡し守の鍛錬", "start": "train", "nodes": [
			{"id": "train", "kind": "lua_effect", "lua": "", "next": "report"},
			{"id": "report", "kind": "dialogue", "speaker": "ミオ", "text": "渡し守の訓練を終えました。", "next": "judge"},
			{"id": "judge", "kind": "branch", "lua": "return person_battle_bonus('mio','hp') == 15 and person_battle_bonus('mio','atk') == 6",
				"yes": "ready", "no": "wait"},
			{"id": "ready", "kind": "end", "text": "鍛錬の成果を峠で試そう。"},
			{"id": "wait", "kind": "end", "text": "訓練を続けよう。"}]}]
		if await _author_bonuses(work):
			var path := "user://chapter-person-battle-bonuses-%d.json" % OS.get_process_id()
			var authored := AuthoringDocument.new()
			authored.data = work
			var reopened := AuthoringDocument.new()
			var saved := authored.save(path) == OK and reopened.open(path) == OK
			if _check(saved and reopened.data.events[0].nodes[0].lua == TRAINING, "作品の再読込で章に書いた補正のLuaを保持"):
				await _play_bonuses(reopened.data)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("章の人材能力補正・作者画面と実戦 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author_bonuses(work: Dictionary) -> bool:
	var editor := Chapters.new()
	editor.scenario = work
	root.add_child(editor)
	editor.select_node(0)
	await process_frame
	var source := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	var ok := _check(source != null and source.is_visible_in_tree(), "作者画面で章の変更用Luaを開く")
	if ok:
		source.grab_focus()
		source.insert_text_at_caret(TRAINING)
		await process_frame
		ok = _check(work.events[0].nodes[0].lua == TRAINING and _press(editor, "冒頭から下見"),
			"本人への補正を書き、下見を開始")
	if ok:
		var view = editor._preview
		ok = _check(view != null and view.flow.current_id == "report", "補正の反映後に報告の会話を表示")
		if ok:
			_check(_shown(view, "能力補正の下見　ミオ・体力 → +15") and _shown(view, "能力補正の下見　ミオ・攻撃 → +6"),
				"下見に本人と二つの補正値が出る")
			if DisplayServer.get_name() != "headless":
				await process_frame
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png("user://chapter-person-battle-bonuses.png") == OK, "章の下見を撮影")
			_check(_press(view, "次へ") and view.flow.current_id == "ready", "下見は更新後の二つの補正で分岐")
	_check(not work.persons[0].has("battle_bonuses"), "下見後も作者の初期値を保持")
	editor.queue_free()
	await process_frame
	return ok


func _play_bonuses(work: Dictionary) -> void:
	var game := await _title()
	game._workshop_scenario = work
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "通常タイトルから渡し守で開始"): return
	await process_frame
	var story = game._story_view
	if not _check(story != null and story.flow.current_id == "report" and _press(story, "次へ")
			and story.flow.current_id == "ready" and _press(story, "閉じる"), "本編でも訓練の分岐を経て戦略画面へ戻る"): return
	await process_frame
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "訓練後の戦略を保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"通常タイトルから保存を再開"): return
	await process_frame
	var person: Dictionary = game.core.persons.mio
	_check(person.leader == "soldier" and person.level == 1 and person.battle_bonuses == {"hp": 15.0, "atk": 6.0},
		"兵種とレベルを保ち、本人の補正だけを再開時に引き継ぐ")
	var battle := await _sortie(game, "mio")
	if battle == null: return
	battle.set_process(false)
	var stage: Dictionary = _bridge.battle_request.stage
	var index: int = stage._owners.find("mio")
	if not _check(index >= 0 and stage.squads[index].get("leader_battle_bonuses", {}) == person.battle_bonuses,
			"再開後の通常出撃に本人の補正を引き継ぐ"): return
	var sim = battle.sim
	var squad: int = sim.stage_squad_ids[index]
	if not _check(squad >= 0 and sim.squad_members[squad].size() >= 2, "通常の戦場に本人と配下が出現"): return
	var actor: int = sim.squad_leader[squad]
	var member: int = sim.squad_members[squad][1]
	var profile: Dictionary = sim.types[sim.utype[actor]]
	var original: Dictionary = battle.data.units.soldier
	var current_hp: PackedFloat32Array = sim.native.get_hp()
	_check(is_equal_approx(current_hp[actor], float(original.hp) + 27.0)
		and is_equal_approx(float(profile.atk), float(original.atk) + 6.0)
		and is_equal_approx(current_hp[member], float(original.hp)),
		"本人の体力は訓練着込みで+27、攻撃+6、同じ兵種の配下は標準の値")
