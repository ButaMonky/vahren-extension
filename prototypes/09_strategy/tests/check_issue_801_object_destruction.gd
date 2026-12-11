# 作者画面から物の破壊条件を設定し、耐久物と景観の戦闘状態および保存再開を確認する。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")
const MAP_EDITOR := preload("res://scenes/editor.tscn")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Save := preload("res://scripts/strategy/active_battle_save.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Transitions := preload("res://scripts/object_transitions.gd")
const CONDITION := "return object_destroyed()"
const EVENT_ID := "object_event"
const TARGET := "入口の雪だるま"
const OTHER := "奥の雪だるま"
const SEED := 12345

var run_id := "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var game_path := "user://object-condition-%s.json" % run_id
var save_path := "user://object-condition-%s.work.json" % run_id
var recent_path := "user://object-condition-recent-%s.json" % run_id
var passed := 0
var failed := 0


# アプリの初期化が済んだ後、試験を開始する。
func _initialize() -> void:
	_run.call_deferred()


# 作者画面と戦闘計算の両側を確認し、一時ファイルを片付ける。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	if await _author_condition():
		_check_authored_battle()
	_check_replacement()
	for path: String in [save_path, game_path, recent_path]:
		if FileAccess.file_exists(path):
			_check(DirAccess.remove_absolute(path) == OK, "試験ファイルを片付ける " + path.get_file())
	print("物の破壊条件 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 開始条件と合図を作者画面で設定し、作業地図を開き直して書き出す。
func _author_condition() -> bool:
	var map := MapModel.blank_dict(24, 18)
	map.objects = [
		{"id": "snowman_sample", "x": 16, "y": 11, "team": 1, "event_name": TARGET},
		{"id": "snowman_sample", "x": 7, "y": 5, "team": 1, "event_name": OTHER},
	]
	map.deploy = [
		{"name":"西の出撃","role":"attack","dir":"west","rect":[[1,3],[3,5]]},
		{"name":"東の守備","role":"defend","rect":[[19,13],[21,15]]},
	]
	map.gimmicks = [EVENT_ID]
	map.gimmick_scripts = {EVENT_ID: {"name": "約束の雨", "start": {"type": "time", "t": 0.2},
		"tracks": [{"type": "rain", "keys": [[0.0, 0.8], [5.0, 0.8]]}]}}
	var editor := MAP_EDITOR.instantiate()
	editor.files.recent_path = recent_path
	root.add_child(editor)
	await process_frame
	editor._open_dict(map)
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(0)
	await process_frame
	var signal_field := editor.find_child("GimmickResultSignal", true, false) as LineEdit
	if signal_field != null:
		signal_field.text = "OBJECT_SIGNAL"
		signal_field.text_submitted.emit(signal_field.text)
	_check(tool.doc().get("result_signal") == "OBJECT_SIGNAL", "作者画面から戦果への合図を設定する")
	var source := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
	var ok := _check(source != null, "ギミックの発生条件にLua欄がある")
	if ok:
		var fold := source.get_parent().get_parent() as FoldableContainer
		fold.folded = false
		var target := editor.find_child("GimmickTriggerObject", true, false) as OptionButton
		for i in target.item_count:
			if target.get_item_metadata(i) == TARGET:
				target.select(i)
				break
		_check(target.get_selected_metadata() == TARGET, "壊れたら反応する物を一覧から選ぶ")
		await process_frame
		ok = await _insert_reference(source)
	if ok:
		_check(source.text == CONDITION and not tool.doc().has("trigger"), "物の破壊条件の例がそのまま入り、適用前は台本を変更しない")
		var apply_button := editor.find_child("GimmickTriggerApply", true, false) as Button
		apply_button.pressed.emit()
		ok = _check(tool.doc().get("trigger", {}).get("lua") == CONDITION and tool.doc().trigger.object == TARGET, "物の破壊を読む条件を作者画面で適用する")
	if ok:
		ok = _check(editor._save(save_path) and editor._read_tab(save_path, false) >= 0,
			"作業地図を保存して開き直す")
	if ok:
		tool.select_event(0)
		await process_frame
		_check(preload("res://scripts/map_check.gd").run(editor.map).is_empty(), "地図検査の注意はゼロ")
		ok = _check(editor._export_map(game_path) and FileAccess.file_exists(game_path), "ゲーム用の地図を書き出す") and ok
		var reopened := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
		ok = _check(reopened != null and reopened.text == CONDITION and tool.doc().trigger.lua == CONDITION and tool.doc().trigger.object == TARGET and is_equal_approx(tool.doc().start.t, 0.2) and tool.doc().result_signal == "OBJECT_SIGNAL",
			"開き直した地図のLua欄と台本に条件が残る")
	editor.queue_free()
	await process_frame
	return ok


# Lua欄から開いたギミック用の一覧で、物の破壊を読む例を挿入する。
func _insert_reference(source: CodeEdit) -> bool:
	var help := source.get_parent().find_child("LuaSourceReference", true, false) as Button
	if not _check(help != null and help.is_visible_in_tree(), "展開したLua欄の関数一覧を開ける"):
		return false
	help.pressed.emit()
	await process_frame
	var reference := source.get_node_or_null("LuaAuthorReference")
	if not _check(reference != null, "Lua欄から関数一覧を開く"):
		return false
	var context := reference.find_child("LuaReferenceContext", true, false) as OptionButton
	var rows := reference.find_child("LuaReferenceEntries", true, false) as ItemList
	var example := reference.find_child("LuaReferenceExample", true, false) as TextEdit
	var insert := reference.find_child("LuaReferenceInsert", true, false) as Button
	if not _check(context.get_selected_metadata() == "gimmick", "ギミックの開始条件に使う関数を表示する"):
		return false
	for i in rows.item_count:
		if rows.get_item_text(i).begins_with("object_destroyed()"):
			rows.select(i)
			rows.item_selected.emit(i)
			var snippet := example.text
			if not _check(snippet == CONDITION and not insert.disabled, "物の破壊を読む条件と挿入ボタンがある"):
				return false
			insert.pressed.emit()
			await process_frame
			return _check(source.text == snippet, "例をLua欄に挿入する")
	return _check(false, "ギミックの関数一覧から object_destroyed() を選べる")


# 作者が書き出した地図を読み、弓兵の攻撃だけで同種の二つを順番に壊す。
func _check_authored_battle() -> void:
	var stage := {"map": game_path, "weather": "clear", "_owners": ["archer", "guard"], "_attack_team": 0,
		"squads": [
			{"team": 0, "leader": "archer", "x": 4, "y": 5, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 23, "y": 16, "facing": [-1, 0], "troops": [], "hold": true},
		]}
	var data := Data.load_all(stage)
	var sim := Save.make_sim(Data.load_all(stage.duplicate(true)), SEED)
	if not _check(sim.structures.list.size() == 2 and sim.prepare_checkpoint(), "名前の異なる同種の耐久物を二つ配置"):
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var target: Dictionary = sim.structures.list[0]
	var other: Dictionary = sim.structures.list[1]
	sim.order_attack(0, other.squad)
	var other_broke := _advance_until_broken(sim, other)
	if not _check(other_broke and target.state != "broken"
			and sim.battle_signals().is_empty(), "別の物を破壊しても選択した物の条件は不成立"):
		return
	sim.order_attack(0, target.squad)
	if not _check(_advance_until_broken(sim, target) and sim.battle_signals().is_empty(),
			"選んだ物が実際に壊れた刻みでまだ合図は出ない"):
		return
	var broken_at: int = sim.tick
	var restored := Save.make_sim(data, SEED)
	if not _check(restored.prepare_checkpoint() and restored.restore_checkpoint(sim.capture_checkpoint()),
			"条件判定前に保存し、別の戦闘に破壊と条件を復元"):
		return
	_check(Battle.collect(sim, stage).get("battle_signals", []).is_empty(), "発生前の戦果に合図がない")
	for i in 6:
		sim.step()
		restored.step()
	_check(sim.battle_signals().is_empty() and restored.battle_signals().is_empty(), "待ち時間中は双方で合図が出ない")
	sim.step()
	restored.step()
	var returned := Battle.collect(restored, stage)
	_check(sim.tick == broken_at + 7 and sim.battle_signals() == ["OBJECT_SIGNAL"]
		and returned == Battle.collect(sim, stage) and returned.get("battle_signals") == ["OBJECT_SIGNAL"],
		"6刻み待ったあと、再開前後で同じ合図が戦果に届く")
	for i in 12:
		restored.step()
	_check(restored.gimmicks.gimmicks.size() == 1 and restored.battle_signals() == ["OBJECT_SIGNAL"],
		"破壊された状態が続いても台本を再発動しない")
	_check(_ending([]) == "normal" and _ending(returned.get("battle_signals", [])) == "broken",
		"同じ戦果の勝敗でも破壊の合図によって章の結末が変わる")
	restored.switch_map(data.map, [{"name": "切替先", "result_signal": "WRONG_MAP",
		"trigger": {"object": TARGET, "lua": CONDITION}, "tracks": []}], "keep")
	restored.step()
	_check(restored.map_switches == 1 and not restored.map.object_by_event_name(TARGET).is_empty()
		and restored.battle_signals() == ["OBJECT_SIGNAL"] and restored.gimmicks.gimmicks.is_empty(),
		"旧地図の破壊を切替先の同名の物に引き継がない")


# 景観物が別の絵へ入れ替わっても破壊を認識する。装飾物と未指定の対照も置く。
func _check_replacement() -> void:
	var data := Data.load_all()
	var raw := MapModel.blank_dict(16, 12)
	raw.objects = [
		{"id": "test_wood", "x": 7, "y": 5, "event_name": "樹木"},
		{"id": "test_stump", "x": 10, "y": 5, "event_name": "装飾"},
		{"id": "test_wood", "x": 12, "y": 7, "event_name": "差し替えだけ"},
	]
	var defs: Dictionary = data.objects.duplicate()
	defs.test_wood = {"hp": 12, "passable": true, "scenery": true,
		"transitions": {"broken": "test_stump"}}
	defs.test_stump = {"passable": true}
	var map := MapModel.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 1, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var programs := [
		{"tracks": [{"type": "hazard", "dps": 120.0, "shape": "circle",
			"center": [7.5, 5.5], "radius": 0.2, "t0": 0.2, "t1": 1.0}]},
	]
	for name: String in ["樹木", "装飾", "差し替えだけ", ""]:
		programs.append({"name": "判定 " + name, "result_signal": "合図 " + name, "start": {"t": 0.2},
			"trigger": {"object": name, "lua": CONDITION}, "tracks": []})
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, SEED, programs, data.effects, data.move_types)
	var fresh_map := MapModel.new()
	fresh_map.setup(raw, data.terrains, data.rules, defs)
	var restored := Sim.new()
	restored.setup(fresh_map, stage, data.units, data.rules, SEED, programs, data.effects, data.move_types)
	if not _check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "景観も途中保存の対象にする"):
		return
	Transitions.replace(map, map.object_by_event_name("差し替えだけ"), "test_stump")
	var tree: Dictionary = map.object_by_event_name("樹木")
	while tree.id != "test_stump" and sim.tick < 30:
		sim.step()
	if not _check(tree.id == "test_stump" and sim.battle_signals().is_empty(),
		"範囲の被害で景観物が切り株に変わった刻みでは未発動"):
		return
	if not _check(restored.restore_checkpoint(sim.capture_checkpoint()), "姿が変わった景観を保存から復元する"):
		return
	for i in 15:
		sim.step()
		restored.step()
	_check(sim.battle_signals() == ["合図 樹木"] and restored.battle_signals() == sim.battle_signals(),
		"景観の破壊だけを検出し、見た目だけを差し替えた同じ姿の物では発動しない")


# 対象が破壊されるか、試験の上限に達するまで戦闘を進める。
func _advance_until_broken(sim: Sim, item: Dictionary) -> bool:
	var limit: int = sim.tick + 1200
	while item.state != "broken" and sim.tick < limit and sim.winner == -1:
		sim.step()
	return item.state == "broken"


# 実戦から取得した合図を章の分岐で読む。
func _ending(signals: Array) -> String:
	var flow := Flow.new()
	flow.start({"id": "object", "name": "物の破壊", "start": "battle", "nodes": [
		{"id": "battle", "kind": "battle", "base": "field", "win": "check", "lose": "check"},
		{"id": "check", "kind": "branch", "lua": 'return battle_signal("OBJECT_SIGNAL")',
			"yes": "broken", "no": "normal"},
		{"id": "broken", "kind": "end", "text": "破壊された"},
		{"id": "normal", "kind": "end", "text": "残った"},
	]})
	flow.resolve_battle(true, false, false, signals)
	return flow.current_id


# 各項目を集計し、失敗した理由を残す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
