# 覚醒した人材の補正を、通常戦闘のF5とタイトルからの再開で確かめる。
extends "res://tests/editor_lasting_awakening.gd"

const Active := preload("res://scripts/strategy/active_battle_save.gd")
const Cutscene := preload("res://scripts/battle_cutscene.gd")


func _campaign(path: String) -> void:
	var doc: Dictionary = Loader.load_json(WORK).duplicate(true)
	doc.name = "港守の鍛錬と誓い"
	doc.id = "harbor_training_oath"
	doc.events = [{"id": "watch", "name": "渡し守の鍛錬", "start": "training", "nodes": [
		{"id": "training", "kind": "lua_effect", "lua": "set_timed_truce('coast','ferrymen',6,true)\nset_person_battle_bonus('mio','hp',20)\nset_person_battle_bonus('mio','atk',7)", "next": "ready"},
		{"id": "ready", "kind": "end", "text": "訓練を終え、港の見張り台へ。"}]}]
	doc.intro_events = {"ferrymen": "watch"}
	doc.battle_skills = {SKILL: {"name": "誓いの矢", "kind": "homing_shot", "reach": 5.0, "speed": 7.0, "distance": 7.0}}
	for base: Dictionary in doc.bases:
		if base.id == "pass":
			base.maps = {"default": path}
			base.erase("battle_gimmicks")
	var game := await _title()
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "閉じる"),
			"通常の冒頭の章で体力と攻撃を補正"): return
	var battle := await _sortie(game, "mio")
	if battle == null: return
	battle.set_process(false)
	battle.paused = false
	var sim = battle.sim
	var leader := _mio(sim)
	for frame: int in 60:
		if battle.gimmick_view.dialogue_active(): break
		battle._process(sim.dt)
	if not _check(battle.gimmick_view.dialogue_active() and sim.type_ids[sim.utype[leader]] == "soldier",
			"見張り台の会話で歩兵のミオの戦闘を一時停止"): return
	var stopped: int = sim.tick
	for frame: int in 20:
		battle._process(sim.dt)
	var advance := battle.find_child("BattleDialogueContinue", true, false) as Button
	if not _check(sim.tick == stopped and advance != null and advance.is_visible_in_tree(),
			"会話のクリック待ちになっても戦闘の刻みは止まる"): return
	_key(KEY_ENTER)
	for frame: int in 35:
		if not battle.gimmick_view.dialogue_active(): break
		battle._process(sim.dt)
	if not _check(not battle.gimmick_view.dialogue_active() and _is_boosted(battle, leader),
			"覚醒したミオは体力+20、攻撃+7のまま弓兵と誓いの矢を得る"): return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "覚醒後の進行中の戦闘をF5で保存"): return
	var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
	if not _check(saved.active_battle.get("awakening_keeps_bonuses") == true,
			"覚醒時に補正を引き継ぐ計算を戦闘中セーブに記録"): return
	_check_legacy_envelope(saved.active_battle)
	if not _check(_press(battle, "保存してタイトルへ"), "通常のボタンで戦闘を中断しタイトルへ"): return
	await scene_changed
	await process_frame
	game = current_scene
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"通常タイトルの戦闘中の枠から再開"): return
	await scene_changed
	battle = current_scene
	battle.set_process(false)
	sim = battle.sim
	leader = _mio(sim)
	if not _check(sim.tick == int(saved.active_battle.tick) and _is_boosted(battle, leader),
			"通常のロード後も同じ刻み・覚醒後の技・補正を保持"): return
	await _finish_sortie(battle)
	game = current_scene
	var person: Dictionary = game.core.persons.mio
	if not _check(person.leader == "archer" and person.battle_skill == SKILL and person.battle_bonuses == {"hp": 20.0, "atk": 7.0},
			"帰還した同じ人材に戦闘の姿と元の本人補正を保持"): return
	if not _check(_press(game.dialog, "閉じる [Esc]"), "戦果を閉じて翌月の出撃へ進む"): return
	await process_frame
	game.set_process(false)
	if not _check(_press(game, "ターン終了 [Enter]"), "通常手番を終了する"): return
	for frame: int in 100:
		if game.core.is_player_turn(): break
		game._process(1.0)
	battle = await _sortie(game, "mio")
	if battle != null:
		_check(_is_boosted(battle, _mio(battle.sim)), "翌月の通常出撃も弓兵・誓いの矢・能力補正を初めから使う")


func _mio(sim) -> int:
	var slot: int = _bridge.battle_request.stage._owners.find("mio")
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _is_boosted(battle, unit: int) -> bool:
	var baseline: Dictionary = battle.data.units.archer
	var profile: Dictionary = battle.sim.types[battle.sim.utype[unit]]
	return battle.sim.type_ids[battle.sim.utype[unit]] == "archer" and profile.has("homing_shot") \
		and absf(float(profile.atk) - float(baseline.atk) - 7.0) < 0.001 \
		and absf(battle.sim.native.get_max_hp()[unit] - float(baseline.hp) - 20.0) < 0.001


func _check_legacy_envelope(saved: Dictionary) -> void:
	var stage: Dictionary = _bridge.battle_request.stage.duplicate(true)
	stage["_legacy_awakening_without_bonuses"] = true
	var data := Loader.load_all(stage)
	var legacy := Active.make_sim(data, int(saved.seed), stage)
	if not _check(legacy.prepare_checkpoint(), "旧方式の戦闘を組み立てて保存準備"): return
	var leader := _mio(legacy)
	for program: Dictionary in data.gimmicks:
		for track: Dictionary in program.tracks:
			var form := Cutscene.awakening(track)
			if not form.is_empty():
				legacy.awaken_person(form)
	var old_save := saved.duplicate(true)
	old_save.erase("awakening_keeps_bonuses")
	old_save.tick = legacy.tick
	old_save.checkpoint = Marshalls.raw_to_base64(legacy.capture_checkpoint())
	var reopened := Active.restore(_bridge.core, old_save)
	_check(reopened.problem.is_empty() and reopened.sim.type_ids[reopened.sim.utype[leader]] == "archer"
		and reopened.sim.native.get_max_hp()[leader] == float(data.units.archer.hp),
		"旧形式の戦闘枠は保存時と同じ補正なしの覚醒結果で再開")
