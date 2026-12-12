# 本物の戦闘画面（main.tscn）で、合図の Lua の battle_event("名前") が戦闘を止める（#1603 段階 H4、BATTLE-HOOKS.md §4・§9 H4-4）。
#   要求が出ると刻みが止まり、HUD に「イベント：真の姿」。待っている間に Space を本物のキー入力で押しても進まない。
#   外の受け手（battle_event_handler）が終えるまで止まったまま／差し込まなければ仮の受け手が1フレーム後に終え、警告は名前ごとに1回。
#   待っている間に F5 の入力が通り、途中保存に要求が入る。保存を読み込んだ戦闘でも受け手へ同じ要求が渡る。
# 使い方：godot --path . --script res://tests/editor_battle_event_pause.gd（描画あり。xvfb-run 可）
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const RECORD := "exp_earned_by(0, \"H|\" .. hook_on() .. \"|\" .. hook_unit() .. \"|\" .. tostring(hook_detail()))\n"

var results := {}
var passed := 0
var failed := 0
var received: Array = []        # 受け手が受け取った要求


# 戦闘側が記録として拾う合図の Lua の文字（exp_earned_by）を残す差し替え。
class RecordingSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and String(extra).begins_with("H|"):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)


func _initialize() -> void:
	results = Loader.load_all()
	await _battle()
	print("戦闘のイベントの停止（画面）：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	print(("PASS " if ok else "NG ") + label)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


# 弓（青）が的（赤）を撃つ戦場。的は攻撃を受けると times 回 battle_event("真の姿") を要求し、終わったら記録する。
func _fixture(times: int) -> RecordingSim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), results.terrains, results.rules, results.objects)
	var units: Dictionary = results.units.duplicate(true)
	units["ev_dummy"] = results.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["ev_archer"] = results.units.archer.merged({"name": "弓", "hp": 1000, "speed": 0.0, "atk": 30,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	var skill := {"name": "真の姿の合図", "kind": "passive", "hooks": [
		{"on": "攻撃を受けた", "times": times, "lua": "battle_event(\"真の姿\")\n"},
		{"on": "イベントが終わった", "lua": RECORD}]}
	var squads: Array = [
		{"team": 0, "leader": "ev_archer", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "ev_dummy", "x": 8.5, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": [], "leader_skill": skill},
		{"team": 0, "leader": "ev_dummy", "x": 2.5, "y": 20.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "ev_dummy", "x": 24.5, "y": 20.5, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": ["ev_0", "ev_1", "ev_2", "ev_3"], "_attack_team": 0, "squads": squads, "_growth_on": true,
		"_growth_rules": Growth.rules_with(NO_LEVEL), "time_limit_sec": 300}
	var rules: Dictionary = results.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := RecordingSim.new()
	sim.setup(map, stage, units, rules, 43, [], EffectData.effects_v2(results.effects), results.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.prepare_checkpoint()   # 途中保存（F5）の準備は戦闘の始めに1回
	return sim


func _new_game(sim: Sim) -> Node:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	for i in 3:
		await process_frame
	game.sim = sim
	game._setup_battle_view()
	game.camera.position = game.view.map_center()
	game.paused = false
	return game


# 受け手：要求を記録するだけで終えない（外のイベント側が終えるまで止まる想定）。
func _handler(request: Dictionary) -> void:
	received.append(request)


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.physical_keycode = code
	press.pressed = true
	root.push_input(press)
	var release := InputEventKey.new()
	release.keycode = code
	release.physical_keycode = code
	release.pressed = false
	root.push_input(release)


# 要求が出るまで画面の1コマ（_process）を回す。
func _frames_until_waiting(game: Node, sim: Sim, limit := 600) -> bool:
	var guard := 0
	while sim.battle_event_waiting().is_empty() and guard < limit:
		game._process(sim.dt)
		guard += 1
	return not sim.battle_event_waiting().is_empty()


func _battle() -> void:
	root.size = Vector2i(1920, 1080)
	await _with_handler()
	await _provisional()
	await _dialogue_first()


# 差し込んだ受け手が終えるまで止まったままで、Space・F5 の本物の入力が通る。保存を読み込んでも同じ要求が渡る。
func _with_handler() -> void:
	var sim := _fixture(1)
	var game: Node = await _new_game(sim)
	game.battle_event_handler = _handler
	_check(not sim.auto_finish_battle_events and sim.battle_event_requested.is_connected(game._on_battle_event_requested),
		"画面の戦闘は自動で終えず、要求の知らせをつないでいる")
	if not _check(_frames_until_waiting(game, sim), "攻撃を受けると要求が出て画面の刻みが止まる"):
		return
	game._process(sim.dt)
	_check(received.size() == 1 and received[0].name == "真の姿" and received[0].seq == 0, "受け手に要求が1回渡る（%s）" % [received])
	var held: int = sim.tick
	for i in 10:
		game._process(0.1)
	_check(sim.tick == held and not sim.battle_event_waiting().is_empty(), "待っている間は何コマ回しても戦闘の時間が進まない")
	_check(game.hud.text.contains("イベント：真の姿"), "HUD に「イベント：真の姿」が出る")
	# 本物のキー入力（Space）は一時停止を切り替えるだけで、戦闘は進まない。
	_key(KEY_SPACE)
	await process_frame
	var toggled: bool = game.paused
	game._process(0.5)
	_key(KEY_SPACE)
	await process_frame
	game._process(0.5)
	_check(toggled and not game.paused and sim.tick == held and received.size() == 1,
		"待っている間に Space を押しても進まない（一時停止の入れ替えだけ）。受け手へ二重に渡さない")
	# F5：待っている間も保存の入力が通り、途中保存に要求が入る。
	game._build_battle_save_bar()
	_key(KEY_F5)
	await process_frame
	var status: Label = game._save_status
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32)) if bytes.size() > 32 else {}
	_check(not status.text.is_empty() and state.get("version") == 9 and state.get("battle_events", []).size() == 1
		and state.battle_events[0].name == "真の姿", "待っている間に F5 の入力が通り、途中保存に要求が入る（%s）" % status.text)
	# 保存を読み込んだ別の戦闘に画面をつなぎ直すと、受け手へ同じ要求がもう一度渡る。
	var next := _fixture(1)
	next.auto_finish_battle_events = false
	if _check(not bytes.is_empty() and next.restore_checkpoint(bytes), "待っている間の保存を別の戦闘に読み込む"):
		game.sim = next
		game._setup_battle_view()
		received.clear()
		game._process(next.dt)
		_check(received.size() == 1 and received[0].name == "真の姿" and next.tick == held and game.hud.text.contains("イベント：真の姿"),
			"読み込んだ戦闘でも受け手に同じ要求が渡り、止まったまま")
		sim = next
	# 受け手が終えると進む。同じ要求を二度は渡さない。
	sim.finish_battle_event(int(received[0].seq))
	game._process(sim.dt)
	game._process(sim.dt)
	_check(sim.tick > held and received.size() == 1 and not game.hud.text.contains("イベント：真の姿"),
		"受け手が終えると戦闘が進み、HUD の表示が消える")
	var done := sim.notes.filter(func(row: Array) -> bool: return String(row[1]).begins_with("H|event_done|"))
	_check(done.size() == 1, "終わった次の刻みに「イベントが終わった」の合図が1回（%d 回）" % done.size())
	game.queue_free()
	await process_frame


# 受け手が無いとき：仮の受け手が1フレーム後に終える。警告は名前ごとに1回。
func _provisional() -> void:
	var sim := _fixture(2)
	var game: Node = await _new_game(sim)
	_check(not game.battle_event_handler.is_valid(), "受け手を差し込んでいない")
	if not _check(_frames_until_waiting(game, sim), "要求が出る"):
		return
	game._process(sim.dt)
	var held: int = sim.tick
	_check(not sim.battle_event_waiting().is_empty(), "仮の受け手が終えるのは1フレーム後")
	await process_frame
	_check(sim.battle_event_waiting().is_empty() and sim.tick == held, "1フレーム後に仮の受け手が終える")
	game._process(sim.dt)
	_check(sim.tick > held, "終えた後は戦闘が進む")
	var requests := 1
	var guard := 0
	while requests < 2 and guard < 600:
		game._process(sim.dt)
		if not sim.battle_event_waiting().is_empty():
			requests += 1
			await process_frame
		guard += 1
	_check(requests == 2 and sim._battle_event_seq == 2, "2回目の要求も出る")
	await process_frame
	_check(game._battle_event_warn_log == ["真の姿"], "警告は名前ごとに1回だけ（%s）" % [game._battle_event_warn_log])
	game.queue_free()
	await process_frame


# ギミックの会話と同時に要求が出たら、会話が先（会話の間は受け手へ渡さず、戦闘も止めたまま。終わってから渡す）。
#   会話そのものの再生は check_battle_dialogue_pause が確かめるので、ここは「会話中」の状態を直接立てて受け渡しの順だけを見る。
func _dialogue_first() -> void:
	var sim := _fixture(1)
	var game: Node = await _new_game(sim)
	received.clear()
	game.battle_event_handler = _handler
	if not _check(_frames_until_waiting(game, sim), "（会話が先）要求が出る"):
		return
	game._battle_event_dispatched = -1
	var view = game.gimmick_view
	view._dialogue = {"id": "ev_test"}
	_check(view.dialogue_active() and game._battle_event_pump() and received.is_empty() and game._battle_event_dispatched == -1,
		"（会話が先）会話の間は戦闘を止めたまま、受け手へ渡さない")
	view._dialogue = {}
	_check(game._battle_event_pump() and received.size() == 1 and received[0].name == "真の姿",
		"（会話が先）会話が終わると受け手へ渡す")
	game._battle_event_pump()
	_check(received.size() == 1, "（会話が先）二重には渡さない")
	game.queue_free()
	await process_frame
