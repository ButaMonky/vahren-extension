# 勝ち条件の占領の進みの表示（#1436 段階②、docs/codex/tasks/BATTLE-OBJECTIVES-2.md §4・§7 ②）を、実際の戦闘画面で確かめる。
#   hold・take の条件に進みを持たせ、HUD に「「本丸」占領中 n/30秒（攻め側）」が出ること、進み0の条件・0秒の take は出ないことを見る。
#   描画ありで動かすと VAHREN_OBJECTIVES_CAPTURE に画面の写しを PNG で保存する。
# 使い方：godot --path . --script res://tests/render_battle_objectives.gd
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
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
	_check(sim.objective_progress_rows().is_empty(), "条件が無い戦闘では進みの行が出ない")
	# 試験のため、地図に区域・地点を足して条件を差し込み、進みを持たせる。
	sim.map.areas["本丸"] = Rect2i(1, 1, 3, 3)
	sim.map.points["祭壇"] = Vector2(5, 5)
	sim.map.areas["橋"] = Rect2i(6, 6, 2, 2)
	sim.objectives = [
		{"kind": "hold", "area": "本丸", "seconds": 30, "winner": "attack"},
		{"kind": "take", "point": "祭壇", "seconds": 5, "range": 1, "winner": "attack"},
		{"kind": "hold", "area": "橋", "seconds": 60, "winner": "defend"},
		{"kind": "take", "point": "祭壇", "seconds": 0, "range": 1, "winner": "attack"}]
	sim._setup_objectives()
	var rate: int = sim.rate()
	sim._objective_progress[0] = 12 * rate + 7
	sim._objective_progress[1] = 3 * rate
	sim._objective_progress[3] = 1
	await process_frame
	main._update_hud()
	var text: String = main.hud.text
	_check(text.contains("「本丸」占領中 12/30秒（攻め側）"), "hold の進みが出る")
	_check(text.contains("「祭壇」確保中 3/5秒（攻め側）"), "take の進みが出る")
	_check(not text.contains("「橋」"), "進み0の条件は出ない")
	_check(text.count("確保中") == 1, "0秒の take は出ない")
	sim._objective_progress[2] = 4 * rate
	main._update_hud()
	_check(main.hud.text.contains("「橋」占領中 4/60秒（守り側）"), "守り側の条件は（守り側）と出る")
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var capture := OS.get_environment("VAHREN_OBJECTIVES_CAPTURE")
		if not capture.is_empty():
			_check(root.get_texture().get_image().save_png(capture) == OK, "画面の写しを保存する")
	print("render_battle_objectives: %d OK / %d NG" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, title: String) -> bool:
	if ok:
		_passed += 1
		print("OK ", title)
	else:
		_failed += 1
		print("NG ", title)
	return ok
