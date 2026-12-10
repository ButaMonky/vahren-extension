extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Fight := preload("res://scripts/strategy/strategy_battle.gd")
const Save := preload("res://scripts/strategy/active_battle_save.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Map := preload("res://scripts/battle_map.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const FIELD := "maps/st_field.json"
const Sim := preload("res://scripts/battle_sim.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/bridge_repair.json")
	var core = Strategy.make_core(doc)
	core.new_game(937)
	var stage := Fight.build_stage(core, core.make_attack(["mio"], "pass"), "attack")
	var sim := _sim(stage)
	var reopened := _sim(stage)
	var after := _sim(stage)
	_check(sim.prepare_checkpoint() and reopened.prepare_checkpoint() and after.prepare_checkpoint(), "途中保存を準備する")
	sim.step()
	var before := Fight.collect(sim, stage)
	_check(not before.has("battle_signals"), "時間予約とLuaの待機だけでは合図を返さない")
	_check(reopened.restore_checkpoint(sim.capture_checkpoint()), "開始前の戦闘を開く")
	for i in 8:
		sim.step()
		reopened.step()
	var result := Fight.collect(sim, stage)
	_check(result.get("battle_signals", []) == ["橋の崩落", "援軍の到着"], "開始した合図だけを、同名は一度だけ返す")
	_check(result == Fight.collect(reopened, stage), "開始前の再開から結果が一致する")
	_check(after.restore_checkpoint(sim.capture_checkpoint()) and Fight.collect(after, stage) == result, "開始した後の再開にも合図がある")
	_check(_ending(before.get("battle_signals", [])) == "safe", "同じ勝利でも橋が無事なら通常の会話へ")
	_check(_ending(result.get("battle_signals", [])) == "ruins", "同じ勝利でも合図があれば崩落後の会話へ")
	var old_save: Dictionary = bytes_to_var(sim.capture_checkpoint().slice(0, -32))
	old_save.erase("battle_signals")
	_check(after.restore_checkpoint(_pack(old_save)) and after.battle_signals().is_empty(), "合図欄がない旧記録は空として再開できる")
	var invalid := old_save.duplicate()
	invalid.battle_signals = ["橋の崩落", "橋の崩落"]
	_check(not after.restore_checkpoint(_pack(invalid)) and after.battle_signals().is_empty(), "重複した合図の記録は適用しない")
	_check_map_switch(stage)
	await _check_author_preview()
	print("戦闘から章への合図 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _sim(stage: Dictionary, switch_map := false) -> Sim:
	var data := Loader.load_all(stage.duplicate(true))
	if switch_map:
		data.stage.events = [{"when": {"type": "time", "t": 0.2}, "do": [
			{"type": "switch_map", "map": FIELD}]}]
	var rain := [{"type": "rain", "keys": [[0, 0.6]]}]
	data.gimmicks = [
		{"name": "予約中", "start": {"t": 30}, "result_signal": "まだ先", "tracks": rain},
		{"name": "橋", "trigger": {"lua": "return battle_tick() >= 3"}, "result_signal": "橋の崩落", "tracks": rain},
		{"name": "同名", "trigger": {"lua": "return battle_tick() >= 4"}, "result_signal": "橋の崩落", "tracks": rain},
		{"name": "援軍", "trigger": {"lua": "return battle_tick() >= 5"}, "result_signal": "援軍の到着", "tracks": rain},
		{"name": "起こらない", "trigger": {"lua": "return false"}, "result_signal": "まだ待機", "tracks": rain},
	]
	var sim := Save.make_sim(data, int(stage._seed) & 0x7fffffff)
	if switch_map:
		sim.stage_events.maps = {FIELD: Map.blank_dict(48, 32)}
		sim.stage_events.gimmick_files = {FIELD: [
			{"name": "次の戦場", "start": {"t": 0.3}, "result_signal": "次の戦場", "tracks": rain},
		]}
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _check_map_switch(stage: Dictionary) -> void:
	var original := _sim(stage, true)
	var fresh := _sim(stage, true)
	_check(original.prepare_checkpoint() and fresh.prepare_checkpoint(), "地図を移る戦闘の保存を準備する")
	for i in 7:
		original.step()
	_check(original.map_switches == 1 and original.battle_signals() == ["橋の崩落", "援軍の到着"],
		"戦場を移っても前の合図が残り、新しい合図は開始前")
	_check(fresh.restore_checkpoint(original.capture_checkpoint()) and fresh.map_switches == 1
		and fresh.battle_signals() == original.battle_signals(), "地図切り替え後の再開で合図を引き継ぐ")
	for i in 10:
		original.step()
		fresh.step()
	_check(original.battle_signals() == ["橋の崩落", "援軍の到着", "次の戦場"]
		and fresh.battle_signals() == original.battle_signals(), "切り替え先の予約も同じ時刻に発動する")


func _check_author_preview() -> void:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.events = [{"id": "bridge", "name": "橋", "start": "branch", "nodes": [
		{"id": "branch", "kind": "branch", "lua": 'return battle_signal("橋、東") and battle_signal("援軍")',
			"yes": "ruins", "no": "safe"},
		{"id": "ruins", "kind": "end", "text": "渡し舟"},
		{"id": "safe", "kind": "end", "text": "橋を渡る"},
	]}]
	var editor := Editor.new()
	editor.scenario = scenario
	root.add_child(editor)
	var input := editor.find_child("ScenarioPreviewBattleSignals", true, false) as TextEdit
	var check := editor.find_child("ScenarioConditionCheck", true, false) as Button
	var result := editor.find_child("ScenarioConditionResult", true, false) as Label
	if input != null and check != null and result != null:
		check.pressed.emit()
		_check(result.text.begins_with("不成立"), "合図を指定しない章の下見は不成立")
		input.text = "橋、東\n援軍"
		check.pressed.emit()
		_check(result.text.begins_with("成立"), "改行で複数の合図を指定すると下見が成立する")
	else:
		_check(false, "章エディターに合図の下見欄を表示する")
	editor.queue_free()
	await process_frame


func _pack(state: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(state)
	bytes.append_array(Sim._checkpoint_hash(bytes))
	return bytes


func _ending(signals: Array) -> String:
	var flow := Flow.new()
	if not flow.start({"id": "bridge", "name": "橋", "start": "battle", "nodes": [
		{"id": "battle", "kind": "battle", "base": "pass", "win": "check", "lose": "safe"},
		{"id": "check", "kind": "branch", "lua": 'return battle_signal("橋の崩落") and not battle_signal("まだ先")',
			"yes": "ruins", "no": "safe"},
		{"id": "safe", "kind": "end", "text": "橋を渡って帰る"},
		{"id": "ruins", "kind": "end", "text": "渡し舟で帰る"},
	]}):
		return flow.problem
	flow.resolve_battle(true, false, false, signals)
	return String(flow.current().get("id", flow.problem))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
