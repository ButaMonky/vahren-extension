# 戦闘の制限時間と戦略・章の結果を、実際の計算と画面の入口から確かめる。
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const StoryEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Map := preload("res://scripts/battle_map.gd")

var _passed := 0
var _failed := 0


# オートロードの準備を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 既存の戦場を使い、離れた位置で時間切れを待つ。
func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	_simulation()
	_story()
	_author()
	await _scenes()
	_finish()


# 攻守と青赤の対応、同じ刻みの決着、戦闘中の保存を確かめる。
func _simulation() -> void:
	var core = _new_core()
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	var legacy := StrategyBattle.build_stage(core, attack, "attack")
	var legacy_sim := _simulate(legacy)
	_check(not legacy.has("time_limit_sec") and legacy_sim.remaining_seconds() == 300,
		"指定のない既存作品は300秒から始まる")
	core.bases["b15"]["battle_time_limit_sec"] = 1
	for side in ["attack", "defend"]:
		var stage := _quiet_stage(StrategyBattle.build_stage(core, attack, side))
		var sim := _simulate(stage)
		for tick in 29:
			sim.step()
		_check(sim.remaining_seconds() == 1 and sim.winner == -1, "最後の刻み直前まで残り1秒・進行中")
		sim.step()
		var result := StrategyBattle.collect(sim, stage)
		_check(stage.get("time_limit_sec", 0) == 1 and sim.tick == 30 and sim.winner == 2
			and result.get("timeout", false) and result.winner == "defend" and not result.get("retreat", false),
			"攻めが%sのときも時間切れは防衛勝利" % ("青" if side == "attack" else "赤"))
		var auto := StrategyBattle.run_auto(stage)
		_check(auto.get("timeout", false) and auto.winner == "defend" and auto.ticks == 30,
			"おまかせも同じ刻みの防衛勝利")
		var cutoff := _simulate(stage)
		for tick in 29:
			cutoff.step()
		for unit: int in cutoff.squad_members[cutoff.stage_squad_ids[1]]:
			_hazard(cutoff, unit)
		cutoff.step()
		var victory := StrategyBattle.collect(cutoff, stage)
		_check(cutoff.tick == 30 and cutoff.winner == stage._attack_team and victory.winner == "attack"
			and not victory.has("timeout"), "制限と同じ刻みに全滅した場合は通常決着")
	_casualties(core, attack)
	_long_auto(legacy)
	core.bases["b15"]["battle_time_limit_sec"] = 2
	_checkpoint(core, attack)


# 昇格した兵と、最後の刻みまで残った兵を戦略に戻す。
func _casualties(core, attack: Dictionary) -> void:
	var stage := _quiet_stage(StrategyBattle.build_stage(core, attack, "attack"))
	for kill_at in [20, 29]:
		var sim := _simulate(stage)
		var squad: int = sim.stage_squad_ids[0]
		var members: PackedInt32Array = sim.squad_members[squad]
		for tick in kill_at:
			sim.step()
		_hazard(sim, members[0])
		while sim.winner == -1 and sim.tick < 30:
			sim.step()
		var result := StrategyBattle.collect(sim, stage)
		var count := members.size() - 1
		_check(sim.winner == 2 and sim.alive[members[0]] == 0
			and (kill_at == 29 or sim.squad_leader[squad] != members[0])
			and result.survivors.p01 == {"leader": false, "troops": count}, "元の隊長が倒れても昇格した兵を含めて全生存兵を数える")
		var restored = _new_core()
		restored.apply_battle(attack, result)
		_check(restored.bases.b15.owner == attack.defender and restored.persons.p01.base == attack.from
			and restored.persons.p01.troops == count and restored.persons.p01.acted,
			"守備拠点を保ち、生存兵を減らさず出撃元を維持")


# 位置を指定した危険区域を次の刻みだけ使い、勝敗順を揃える。
func _hazard(sim: RefCounted, unit: int) -> void:
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[unit], "radius": 0.19,
		"dps": 100000.0, "t0": sim.tick + 1, "t1": sim.tick + 2})


# 従来のおまかせの打ち切り刻みを越える秒数を指定しても、最後まで待つ。
func _long_auto(stage: Dictionary) -> void:
	var fixture := OS.get_temp_dir().path_join("timeout-long-%d.json" % OS.get_process_id())
	var file := FileAccess.open(fixture, FileAccess.WRITE)
	file.store_string(JSON.stringify(Map.blank_dict(23, 23)))
	file.close()
	var longer := _quiet_stage(stage.duplicate(true))
	longer["map"] = fixture
	longer["time_limit_sec"] = 667
	for i in longer.squads.size():
		var squad: Dictionary = longer.squads[i]
		squad["x"] = 2 if i == 0 else 19
		squad["y"] = 2 if i == 0 else 19
		squad["troops"] = []
	var result := StrategyBattle.run_auto(longer)
	_check(result.get("timeout", false) and result.ticks == 20010, "おまかせは20,000刻みを越える指定の時間まで待つ")
	DirAccess.remove_absolute(fixture)


# 本番と同じ出撃から戦闘を保存し、再開後の残り時間と次の決着を読む。
func _checkpoint(core, attack: Dictionary) -> void:
	var stage := StrategyBattle.build_stage(core, attack, "attack")
	var sim := _simulate(stage)
	_check(sim.prepare_checkpoint(), "制限付きの出撃も戦闘途中の保存を用意できる")
	for tick in 31:
		sim.step()
	var save := {"version": 1, "id": "a".repeat(32), "attack": attack, "seed": int(stage._seed) & 0x7fffffff,
		"tick": sim.tick, "checkpoint": Marshalls.raw_to_base64(sim.capture_checkpoint())}
	var campaign = _new_core()
	campaign.from_dict(JSON.parse_string(JSON.stringify(core.to_dict())))
	var restored := ActiveBattle.restore(campaign, save)
	_check(restored.problem.is_empty() and restored.sim.tick == 31 and restored.sim.remaining_seconds() == 1,
		"戦略セーブの拠点と戦闘の刻みから1秒の残りを復元")
	if restored.problem.is_empty():
		while restored.sim.winner == -1 and restored.sim.tick < 60:
			restored.sim.step()
		_check(restored.sim.winner == 2 and restored.sim.tick == 60, "再開しても2秒の時間切れは変わらない")


# 時間切れ専用の枝、旧作品の勝敗への遷移、Luaと点検を確かめる。
func _story() -> void:
	var doc := _story_doc()
	var flow := Flow.new()
	for won in [false, true]:
		flow.start(doc)
		_check(flow.resolve_battle(won, false, true) and flow.current_id == "timeout_end",
			"攻め・守りとも専用の時間切れ先へ進める")
		var verdict := "win" if won else "lose"
		_check(Flow.evaluate_condition("return battle_timed_out() and not battle_withdrew() and battle_result() == '%s'" % verdict,
			flow.context) == true, "Luaは時間切れと通常の勝敗を別々に読める")
	doc.nodes[0]["timeout"] = "missing"
	_check(not Flow.validate(doc).is_empty(), "存在しない時間切れの行き先は点検で弾く")
	doc.nodes[0].erase("timeout")
	for won in [false, true]:
		flow.start(doc)
		flow.resolve_battle(won, false, true)
		_check(flow.current_id == ("won" if won else "lost"), "未指定は旧作品の勝敗分岐へ進む")
	flow.start(_story_doc(), {"battle_timed_out": true})
	flow.resolve_battle(false, true)
	_check(flow.current_id == "withdrew" and not flow.context.has("battle_timed_out"), "後の手動撤退で前の時間切れを解除する")
	_check("timeout_end" in Inspector._scene_links(_story_doc().nodes[0]), "プロジェクト点検も時間切れ先をたどる")


# 拠点の制限時間と台本の行き先を作者画面から設定する。
func _author() -> void:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	scenario["events"] = [_story_doc()]
	var invalid := scenario.duplicate(true)
	invalid.bases[0]["battle_time_limit_sec"] = 3601
	_check("制限時間" in Authoring.validate(invalid), "入力範囲を外れた制限時間は作品の検査で知らせる")
	var map_editor := MapEditor.new()
	map_editor.initial_data = scenario
	root.add_child(map_editor)
	map_editor.selected = "b15"
	map_editor._refresh()
	var seconds := map_editor.find_child("StrategyBattleTimeLimit", true, false) as SpinBox
	if seconds != null:
		seconds.value = 71
	_check(seconds != null and map_editor.doc.get_base("b15").get("battle_time_limit_sec") == 71,
		"拠点編集画面で制限時間を設定する")
	if seconds != null:
		seconds.value = 0
	_check(not map_editor.doc.get_base("b15").has("battle_time_limit_sec"), "0を選ぶと既定に戻る")
	map_editor.queue_free()
	var editor := StoryEditor.new()
	editor.scenario = scenario
	root.add_child(editor)
	var link := editor.find_child("BattleTimeoutLink", true, false) as OptionButton
	var destination := -1
	if link != null:
		for i in link.item_count:
			if link.get_item_text(i).ends_with("　timeout_end"):
				destination = i
		if destination >= 0:
			link.select(destination)
			link.item_selected.emit(destination)
	_check(destination >= 0 and scenario.events[0].nodes[0].get("timeout") == "timeout_end", "台本画面で時間切れの行き先を選べる")
	editor._preview_chapter(scenario.events[0], {})
	var found := false
	for button: Button in editor._preview.find_children("*", "Button", true, false):
		if button.text == "時間切れ（守り側）":
			found = true
			button.pressed.emit()
			break
	_check(found and editor._preview.flow.current_id == "timeout_end" and editor._preview.flow.context.battle == "win",
		"作者の下見でも守り側の時間切れは勝利と専用の行き先")
	editor.queue_free()


# 戦闘画面から戦略へ戻り、保存し直した戦略でも時間切れ先へ進める。
func _scenes() -> void:
	var bridge := root.get_node("Bridge")
	var core = _new_core()
	var doc := _story_doc()
	core.scenario["events"] = [doc]
	core.story = {"event": doc.id, "node": "front", "waiting": true, "base": "b15", "context": {}}
	core.bases["b15"]["battle_time_limit_sec"] = 2
	bridge.core = core
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	bridge.battle_request = {"attack": attack, "stage": _quiet_stage(StrategyBattle.build_stage(core, attack, "attack"))}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var stopped: int = battle.sim.tick
	for i in 3:
		await process_frame
	_check(battle.sim.tick == stopped and "残り 0:02" in battle.hud.text, "一時停止中の表示は進まない")
	for tick in range(stopped, 31):
		battle.sim.step()
	battle.speed_i = 2
	await process_frame
	await process_frame
	_check(battle.sim.tick == 31 and "残り 0:01" in battle.hud.text, "速度を変えてもHUDは経過刻みから計算する")
	await _capture("battle-timeout-hud.png")
	for tick in range(31, 60):
		battle.sim.step()
	await process_frame
	await process_frame
	_check(battle.end_label.visible and "守り側の勝ち" in battle.end_label.text, "戦闘画面で時間切れの引き上げを案内する")
	await _capture("battle-timeout-ended.png")
	battle._back_to_strategy()
	await scene_changed
	var game := current_scene
	game.set_process(false)
	for frame in 2:
		await process_frame
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(game.core.to_dict()))
	_check(snapshot.story.get("battle_timed_out", false) and not snapshot.story.has("battle_withdrew"),
		"戦略セーブには時間切れだけが残る")
	await _capture("battle-timeout-return.png")
	var restored = _new_core()
	restored.scenario["events"] = [doc]
	restored.from_dict(snapshot)
	bridge.core = restored
	game._after_load()
	_check(game._story_view != null and game._story_view.flow.current_id == "timeout_end"
		and not game.core.story.has("battle_timed_out"), "ロード後に時間切れ先へ進み、帰還通知を一度だけ使う")
	bridge.core = null


# 既定の戦略作品を同じ種で用意する。
func _new_core():
	var core = StrategyData.make_core()
	core.new_game(690)
	return core


# 始め方は通常の戦闘処理と同じ。
func _simulate(stage: Dictionary) -> Sim:
	return ActiveBattle.make_sim(Loader.load_all(stage), int(stage._seed) & 0x7fffffff, stage)


# 勝敗、手動撤退、時間切れを別々の結末に分けた台本。
func _story_doc() -> Dictionary:
	return {"id": "timeout_story", "start": "front", "nodes": [
		{"id": "front", "kind": "battle", "base": "b15", "win": "won", "lose": "lost", "retreat": "withdrew", "timeout": "timeout_end"},
		{"id": "won", "kind": "end", "text": "勝利"},
		{"id": "lost", "kind": "end", "text": "敗北"},
		{"id": "withdrew", "kind": "end", "text": "撤退"},
		{"id": "timeout_end", "kind": "end", "text": "時間切れ"}]}


# 出力先を指定した画面ありの試験だけ、実際に描いた画面を保存する。
func _capture(filename: String) -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty():
		return
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	_check(shot.get_size() == Vector2i(1920, 1080) and shot.save_png(args[0].path_join(filename)) == OK,
		"実画面を1920×1080で保存")


# 攻めと守りが接触する前に検査できるよう離しておく。
func _quiet_stage(stage: Dictionary) -> Dictionary:
	for i in stage.squads.size():
		var squad: Dictionary = stage.squads[i]
		squad["x"] = 7 if i == 0 else 28
		squad["y"] = 7 if i == 0 else 21
		squad["facing"] = [1, 0] if i == 0 else [-1, 0]
		squad["hold"] = true
	return stage


# 失敗した項目だけを表示する。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)


# 試験の成功・失敗を返す。
func _finish() -> void:
	print("時間切れの試験　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
