# 勝利・敗北・撤退の行き先と、既存作品の敗北への遷移を検査する。
extends SceneTree

const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc := {
		"id": "retreat_demo", "start": "front",
		"nodes": [
			{"id": "front", "kind": "battle", "base": "fort", "win": "won", "lose": "lost", "retreat": "escape"},
			{"id": "won", "kind": "end", "text": "勝利"},
			{"id": "lost", "kind": "end", "text": "敗北"},
			{"id": "escape", "kind": "end", "text": "撤退", "next_event": "sanctuary"},
		],
	}
	_check(Flow.validate(doc).is_empty(), "撤退先のある台本が有効")
	var flow := Flow.new()
	flow.start(doc)
	_check(flow.resolve_battle(true) and flow.current_id == "won", "勝利ルート")
	flow.start(doc)
	_check(flow.resolve_battle(false) and flow.current_id == "lost", "敗北ルート")
	flow.start(doc)
	var returned: bool = flow.resolve_battle(false, true)
	_check(returned and flow.current_id == "escape", "撤退ルート")
	_check(flow.chapter_exit(doc).get("event", "") == "sanctuary", "撤退先の結末から次章へ")
	var predicate: Variant = Flow.evaluate_condition("return battle_result() == 'lose' and battle_withdrew()", flow.context)
	_check(predicate is bool and predicate,
		"既存の敗北条件を保ったままLuaで撤退を判別")
	doc.nodes[0].retreat = "missing"
	_check(not Flow.validate(doc).is_empty(), "存在しない撤退先を検出")
	doc.nodes[0].erase("retreat")
	flow.start(doc)
	returned = flow.resolve_battle(false, true)
	_check(returned and flow.current_id == "lost", "従来の台本で撤退すると敗北先")
	flow.start(doc)
	_check(flow.resolve_battle(true, true) and flow.current_id == "lost" and flow.context.battle == "lose",
		"守り側が撤退したときも下見と同じ敗北扱い")
	flow.start(doc, {"battle_withdrawn": true})
	flow.resolve_battle(false)
	predicate = Flow.evaluate_condition("return not battle_withdrew()", flow.context)
	_check(predicate is bool and predicate, "次の戦闘で撤退情報を上書き")
	await _check_author_and_battle(doc)
	print("検査：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# エディターから設定した撤退先へ、通常戦闘の退却操作で進む。
func _check_author_and_battle(doc: Dictionary) -> void:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.nodes[0].base = "workshop_city"
	doc.nodes[3].erase("next_event")
	scenario.events = [doc]
	scenario.intro_events = {"blue": doc.id}
	var editor := Editor.new()
	editor.scenario = scenario
	root.add_child(editor)
	var picker := editor.find_child("BattleRetreatLink", true, false) as OptionButton
	var exit_index := -1
	if picker != null:
		for i in picker.item_count:
			if picker.get_item_text(i).ends_with("　escape"):
				exit_index = i
	_check(exit_index >= 0, "シナリオ画面から撤退先を選べる")
	if exit_index >= 0:
		picker.select(exit_index)
		picker.item_selected.emit(exit_index)
	_check(doc.nodes[0].get("retreat") == "escape", "選んだ撤退先を台本に保存する")
	editor.queue_free()
	if exit_index < 0:
		return
	root.get_node("Bridge").core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_builtin_story(scenario)
	game._start_new("blue")
	game._story_view.battle_requested.emit("workshop_city")
	_check(game.core.story.get("base") == "workshop_city", "戦闘場面から通常出撃を待つ")
	var attack: Dictionary = game.core.make_attack(["pilot", "escort"], "workshop_city")
	if attack.has("error"):
		_check(false, "作者の指定先に出撃できる")
		return
	game._fight(attack, StrategyBattle.build_stage(game.core, attack, "attack"))
	await scene_changed
	var battle := current_scene
	battle.paused = true
	_check(battle.sim.winner == -1, "決着の前に退却する")
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	var snapshot: Dictionary = game.core.to_dict()
	_check(snapshot.story.get("battle_withdrew", false), "戦略の保存データに撤退を記録する")
	var restored = StrategyData.make_core(scenario)
	_check(restored.from_dict(snapshot.duplicate(true)).is_empty(), "戦略の保存データから撤退直後を読み直せる")
	root.get_node("Bridge").core = restored
	game._after_load()
	_check(game._story_view != null and game._story_view.flow.current_id == "escape", "帰還後に敗北とは別の撤退先へ進む")
	_check(not game.core.story.has("battle_withdrew"), "撤退の通知を一度だけ使う")
	root.get_node("Bridge").core = null


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", message)
