extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const PERSON := "p01"
const ZONE := "north_gate"
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var native = ClassDB.instantiate("BattleNative")
	if not _check(native.has_method("deploy_reserve"), "戦闘中の部隊追加を組み込んだ拡張を使う"):
		_finish()
		return
	var map := Map.blank_dict(42, 31)
	map.areas = {ZONE: [[15, 13], [17, 15]]}
	var track := Schema.make("person_arrival", 0.2, Map.new())
	track.merge({"person": PERSON, "area": ZONE}, true)
	if DisplayServer.get_name() != "headless":
		var authored := await _author(map)
		if not authored.is_empty():
			map = authored
	else:
		map.gimmicks = ["reserve"]
		map.gimmick_scripts = {"reserve": {"name": "北門の予備隊", "tracks": [track, track.duplicate()]}}
	var path := OS.get_temp_dir().path_join("vahren-reserves-%d.json" % OS.get_process_id())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(map))
	file.close()
	await _battle(path)
	DirAccess.remove_absolute(path)
	_finish()


func _battle(path: String) -> void:
	var core = StrategyData.make_core()
	core.new_game(690)
	var attack: Dictionary = core.make_attack([PERSON], "b15")
	# 前衛は時間切れまで陣営を維持する。本人は同じ攻め側の予約枠に回る。
	var stage := StrategyBattle.build_stage(core, attack, "attack")
	stage.map = path
	stage.time_limit_sec = 1
	stage.squads[0].merge({"x": 6.0, "y": 6.0, "facing": [1, 0], "hold": true}, true)
	for i in range(1, stage.squads.size()):
		stage.squads[i].merge({"x": 38.0, "y": 27.0, "facing": [-1, 0], "hold": true}, true)
	stage.squads.append({"team": 0, "leader": "soldier", "troops": [], "x": 4.0, "y": 4.0, "facing": [1, 0], "hold": true})
	stage._owners.append("")
	var sim := _sim(stage)
	var restored := _sim(stage)
	_check(sim.battle_person_state(PERSON) == "absent" and sim.stage_squad_ids[0] == -1
		and sim.alive_count(0) == 1, "待機中は出撃しておらず味方の人数にも含まれない")
	_advance(sim, 5)
	var before := sim.capture_checkpoint()
	_check(not before.is_empty() and restored.restore_checkpoint(before), "登場前に保存して開き直す")
	sim.step()
	restored.step()
	var squad := sim.stage_squad_ids[0]
	if not _check(squad >= 0 and sim.battle_person_state(PERSON) == "alive", "指定時刻に本人の部隊が一度だけ登場"):
		return
	_check(sim.squad_members[squad].size() == 1 + int(core.persons[PERSON].troops)
		and sim.pos[sim.squad_members[squad][0]].distance_to(Vector2(16.5, 14.5)) < 1.0,
		"兵を伴い区域に登場")
	_check(restored.stage_squad_ids[0] == squad and sim.checksum() == restored.checksum(),
		"登場前から再開して同じ出現と計算を再現する")
	var after := sim.capture_checkpoint()
	var later := _sim(stage)
	_check(not after.is_empty() and later.restore_checkpoint(after) and later.stage_squad_ids[0] == squad,
		"登場後の保存に人材と部隊の対応が残る")
	var unit_count := sim.n
	later.order_move(squad, Vector2(25.5, 12.5))
	later.step()
	_check(later.squad_goal[squad].is_equal_approx(Vector2(25.5, 12.5)) and later.n == unit_count,
		"再開後も本人を操作でき、二重に出現しない")
	_advance(sim, 30)
	var outcome := StrategyBattle.collect(sim, stage)
	var auto := StrategyBattle.run_auto(stage)
	_check(outcome.get("timeout", false) and outcome.survivors.has(PERSON)
		and auto == outcome, "時間切れは防衛勝利で、おまかせも同じ帰還結果")
	core.apply_battle(attack, outcome)
	_check(core.persons[PERSON].base == attack.from and core.persons[PERSON].acted
		and core.persons[PERSON].troops == outcome.survivors[PERSON].troops, "本人と生存兵が出撃元に帰る")
	var early := _sim(stage)
	for unit: int in early.squad_members[early.stage_squad_ids[1]]:
		early.native.add_hazard({"shape": "circle", "center": early.pos[unit], "radius": 0.1,
			"t0": 1, "t1": 2, "dps": 300000.0})
	_advance(early, 4)
	var untouched := StrategyBattle.collect(early, stage)
	_check(not untouched.survivors.has(PERSON) and untouched.get("undeployed_reserves", []).has(PERSON),
		"早期決着で予備隊に架空の被害や出現を足さない")
	var home = StrategyData.make_core()
	home.new_game(690)
	home.apply_battle(attack, untouched)
	_check(home.persons[PERSON].base == attack.from and not home.persons[PERSON].acted,
		"未到着の攻め手は出撃元に留まり行動済みにならない")
	if DisplayServer.get_name() != "headless":
		await _battle_view(stage)


func _battle_view(stage: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.paused = false
	game._select_all()
	_check(game.view.selected.size() == 1, "戦闘画面では出現前の部隊を選べない")
	for i in 6:
		game._process(game.sim.dt)
	await process_frame
	await RenderingServer.frame_post_draw
	var squad: int = game.sim.stage_squad_ids[0]
	game._select_all()
	_check(squad >= 0 and game.view.selected.has(squad), "戦闘画面の選択に到着部隊が加わる")
	game.queue_free()
	bridge.battle_request.clear()
	await process_frame


func _sim(stage: Dictionary) -> Sim:
	var sim := Active.make_sim(Loader.load_all(stage), int(stage._seed) & 0x7fffffff, stage)
	_check(sim.prepare_checkpoint(), "保存の準備: " + sim.checkpoint_problem)
	return sim


func _advance(sim, until: int) -> void:
	while sim.tick < until and sim.winner == -1:
		sim.step()


func _author(map: Dictionary) -> Dictionary:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(map)
	editor.set_mode("gimmick")
	var create := editor.find_child("GimmickEventNew", true, false) as Button
	create.pressed.emit()
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.seek(0.2)
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "person_arrival":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var person := editor.find_child("GimmickTrack_person", true, false) as LineEdit
	var area := editor.find_child("GimmickTrack_area", true, false) as OptionButton
	if not _check(person != null and area != null, "作者画面から予備隊のトラックを作成"):
		editor.queue_free()
		return {}
	person.text = PERSON
	person.text_submitted.emit(PERSON)
	for i in area.item_count:
		if area.get_item_text(i) == ZONE:
			area.select(i)
			area.item_selected.emit(i)
			break
	var raw: Dictionary = tool.tracks()[0]
	_check(raw.area == ZONE and raw.person == PERSON and is_equal_approx(raw.at, 0.2),
		"人材ID・区域・時刻を作者画面から設定")
	tool.tracks().append(raw.duplicate())
	await process_frame
	await RenderingServer.frame_post_draw
	var capture := OS.get_environment("VAHREN_RESERVE_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	var authored: Dictionary = editor.map_for_save()
	editor.queue_free()
	await process_frame
	return authored


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("FAIL ", label)
	return ok


func _finish() -> void:
	print("戦闘の増援　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
