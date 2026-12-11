# 戦闘画面のレベルアップ表示の試験（#1360）：計算側の知らせ level_up を main.gd が受け取り、
# 頭の上の「Lv UP」を出して、時間がたつと消すことを確かめる。実行: godot --headless --path . -s tests/check_battle_level_up_popup.gd
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var c = StrategyData.make_core()
	c.new_game(5)
	var from := "b01"
	var ids: Array = c.persons_in(from, c.bases[from]["owner"]).map(func(p): return p["id"])
	var at: Dictionary = c.make_attack(ids, "b15")
	var stage := StrategyBattle.build_stage(c, at, "attack")
	root.get_node("Bridge").battle_request = {"attack": at, "stage": stage}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var sim = main.sim
	var unit := -1
	for i in sim.n:
		if sim.alive[i] == 1 and not sim.types[sim.utype[i]]["chip"].is_empty():
			unit = i
			break
	_check(unit >= 0, "表示できるユニットがいる")
	sim.view_events.append({"type": "level_up", "id": unit, "level": 3, "can_change": true})
	main._process(0.0)
	_check(sim.view_events.is_empty(), "表示側が知らせを読んで空にする")
	var popups: Array = main.level_up_overlay.popups
	_check(popups.size() == 1 and popups[0][0] == unit and popups[0][1] == 3 and popups[0][2] == true,
		"Lv UP の表示が1つ出る（レベル・転職の印つき）")
	sim.view_events.append({"type": "level_up", "id": unit, "level": 4, "can_change": false})
	main._process(0.0)
	popups = main.level_up_overlay.popups
	_check(popups.size() == 1 and popups[0][1] == 4 and popups[0][2] == true, "同じユニットは1つにまとめ、新しいレベルにする")
	main.level_up_overlay.queue_redraw()
	await process_frame
	main.level_up_overlay._process(2.0)
	_check(main.level_up_overlay.popups.is_empty(), "時間がたつと消える")
	print("battle_level_up_popup: %d OK / %d NG" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, title: String) -> bool:
	if ok:
		_passed += 1
		print("OK ", title)
	else:
		_failed += 1
		print("NG ", title)
	return ok
