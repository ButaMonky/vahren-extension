# 二つの通常出撃の結果を独立した章の開始条件と章内の分岐から読む。
extends "res://tests/editor_strategy_event_trigger.gd"

const SIGNAL_NAME := "見張り舟の帰還"
const FIRST := """battle_result() == 'win' and battle_signal('見張り舟の帰還')
	and battle_person_state('mio') == 'withdrawn' and battle_person_state('suzu') == 'defeated'
	and battle_person_state('wing') == 'alive' and battle_person_state('ren') == 'absent'"""
const SECOND := """battle_result() == 'lose' and battle_timed_out() and not battle_signal('見張り舟の帰還')
	and battle_person_state('ren') == 'alive' and battle_person_state('toki') == 'alive'
	and battle_person_state('suzu') == 'absent' and battle_person_state('mio') == 'absent'
	and battle_person_state('wing') == 'absent'"""


func _run() -> void:
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	var doc := Authoring.new()
	var map_path := ProjectSettings.globalize_path("user://battle-facts-%d.json" % Time.get_ticks_usec())
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "未使用の保存枠から始める"):
		_owns_quick_save = true
		if _check(doc.open(WORK) == OK and _make_battlefield(map_path), "勝敗と人材の撤退を指定した戦場を用意"):
			_prepare(doc.data, map_path)
			await _play_battle_reports(doc.data)
	if FileAccess.file_exists(map_path): DirAccess.remove_absolute(map_path)
	if _owns_quick_save and FileAccess.file_exists(_bridge.save_path(0)):
		DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("戦略イベントに持ち帰った実戦の記録　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _make_battlefield(path: String) -> bool:
	var field := Map.blank_dict(44, 28)
	field.deploy = [
		{"name": "岸", "role": "attack", "dir": "any", "rect": [[5, 8], [10, 16]]},
		{"name": "砦", "role": "defend", "dir": "any", "rect": [[34, 8], [39, 16]]}]
	field.gimmicks = ["boat", "finish"]
	field.gimmick_scripts = {
		"boat": {"name": "見張り舟", "start": {"type": "time", "t": 0.2}, "result_signal": SIGNAL_NAME,
			"tracks": [{"type": "person_withdraw", "at": 0, "person": "mio"}]},
		"finish": {"name": "砦の降伏", "start": {"type": "time", "t": 1.0},
			"tracks": [{"type": "battle_finish", "at": 0, "side": "attack"}]}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(field))
	file.close()
	return true


func _prepare(doc: Dictionary, map_path: String) -> void:
	doc.intro_events = {}
	var wing: Dictionary
	for person: Dictionary in doc.persons:
		if person.id == "mio":
			wing = person.duplicate(true)
	wing.id = "wing"
	wing.name = "セリ"
	doc.persons.append(wing)
	for base: Dictionary in doc.bases:
		if base.id == "pass":
			base.maps = {"default": map_path}
			base.erase("battle_gimmicks")
		elif base.id == "tower":
			base.battle_time_limit_sec = 1
	var first := _chapter("report", "帰った舟の知らせ", "return " + FIRST, 2)
	first.nodes[0].text = "見張り舟から合図が届いた。ミオは撤退し、セリは無事。砦のスズは倒れた。"
	first.nodes[0].next = "compare"
	first.nodes.insert(1, {"id": "compare", "kind": "branch", "lua": "return " + FIRST, "yes": "end", "no": "wrong"})
	first.nodes.append({"id": "wrong", "kind": "end", "text": "戦場の知らせが異なる"})
	doc.events = [first, _chapter("remembered", "次の手紙にも同じ帰還者を書く", "return " + FIRST, 1),
			_chapter("replaced", "灯台から新しい戦況が届く", "return " + SECOND)]


func _fight(game: Node, people: Array, destination: String) -> Node:
	var attack: Dictionary = game.core.make_attack(people, destination)
	game._open_battle_dialog(attack, "attack", false)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "戦略で部隊を編成して通常戦闘へ　" + destination):
		return null
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	return battle


func _return_from(battle: Node) -> Node:
	if not _check(battle.end_label.visible, "戦闘画面の決着を確認"): return null
	_key(KEY_ENTER)
	await scene_changed
	await _settle_dispatch()
	var game := current_scene
	if not _check(game.dialog != null and not is_instance_valid(game._story_view)
			and _press(game.dialog, "閉じる [Esc]"), "戦果を読んで閉じるまでは自動章を表示しない"): return null
	await _settle_dispatch()
	return game


func _play_battle_reports(scenario: Dictionary) -> void:
	var game := await _start_work(scenario)
	if not _check(game.core.story.is_empty() and not is_instance_valid(game._story_view), "戦闘前には戦果を要する章は始まらない"): return
	var battle := await _fight(game, ["mio", "wing"], "pass")
	if battle == null: return
	var sim = battle.sim
	var captain: int = sim._person_unit("suzu")
	if not _check(captain >= 0 and sim.battle_person_state("suzu") == "alive", "砦のスズ本人は開戦時に生存"): return
	# 戦場で狭いダメージ区域を元の隊長に当てる。結果と帰還データは製品が作る。
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[captain], "radius": 0.1,
			"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 100000})
	while sim.winner == -1 and sim.tick < 100:
		battle._process(sim.dt)
	if not _check(sim.winner == int(_bridge.battle_request.stage._attack_team) and SIGNAL_NAME in sim.battle_signals()
			and sim.battle_person_state("suzu") == "defeated" and sim.battle_person_state("mio") == "withdrawn"
			and sim.battle_person_state("wing") == "alive" and sim.battle_person_state("ren") == "absent",
			"一戦目は攻撃側勝利。船の合図とともに戦闘不能・撤退・生存・未参加が実際に生じる"): return
	game = await _return_from(battle)
	if game == null: return
	if not _check(_at(game, "report", "talk"), "待機中の章がなくても実戦の全条件に合った独立章を始める"): return
	var capture := OS.get_environment("VAHREN_BATTLE_FACTS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "戦場の知らせで始まった章の画面を記録")
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "一戦目の戦況を語る途中にF5保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true), "タイトルから再開"): return
	await _settle_dispatch()
	if not _check(_at(game, "report", "talk") and _press(game._story_view, "次へ")
			and _at(game, "report", "end") and _press(game._story_view, "閉じる"), "再開した章内のLua分岐でも元の勝敗・合図・人材状態を読む"): return
	await _settle_dispatch()
	if not _check(_at(game, "remembered", "talk") and _press(game._story_view, "次へ") and _press(game._story_view, "閉じる"),
			"保存後の別の自動章も同じ直近の戦果を読む"): return
	await _settle_dispatch()
	battle = await _fight(game, ["ren"], "tower")
	if battle == null: return
	sim = battle.sim
	while sim.winner == -1 and sim.tick < 100:
		battle._process(sim.dt)
	if not _check(sim.winner == 2 and sim.battle_signals().is_empty() and sim.battle_person_state("ren") == "alive"
			and sim.battle_person_state("toki") == "alive" and sim.battle_person_state("suzu") == "absent",
			"二戦目は時間切れの防衛勝利。合図はなく、前戦と異なる人材が参加"): return
	game = await _return_from(battle)
	if game == null: return
	_check(_at(game, "replaced", "talk"), "二戦目の自動章では前戦の合図・人材状態が残らず、新しい敗戦を読む")
