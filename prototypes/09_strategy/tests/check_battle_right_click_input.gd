# 戦闘画面の入力口の試験：右クリック（短い／長押しドラッグ）を実際のマウス入力として流し、
# 命令が出ること（無限再帰や落ちが起きないこと）を確かめる。実行: godot --headless --path . -s tests/check_battle_right_click_input.gd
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
	var mine: Array = []
	for s in sim.squad_n:
		if sim.squad_team[s] == main.PLAYER_TEAM and sim.squad_alive[s] == 1 and main._player_owns_squad(s):
			mine.append(s)
	_check(mine.size() >= 2, "自分の部隊が2つ以上ある")
	main.view.selected.clear()
	for s in mine.slice(0, 2):
		main.view.selected[s] = true
	_check(main._commandable_selected().size() == mine.slice(0, 2).size(), "命令できる選択部隊の一覧が返る（再帰しない）")
	var before: int = sim.order_log.size()
	var p := Vector2(400, 300)
	_right(main, true, p)
	_right(main, false, p)   # 短いクリック
	_check(sim.order_log.size() > before, "短い右クリックで移動命令が出る")
	before = sim.order_log.size()
	_right(main, true, p)
	_motion(main, p + Vector2(60, -40))
	_check(main.move_line.active, "ドラッグ中は線を描く")
	_right(main, false, p + Vector2(60, -40))
	_check(sim.order_log.size() >= before + 2, "長押しドラッグで選んだ部隊すべてに命令が出る")
	_check(not main.move_line.active, "離したら線を消す")
	print("battle_right_click_input: %d OK / %d NG" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _right(main: Node, pressed: bool, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	main._unhandled_input(e)


func _motion(main: Node, pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	main._unhandled_input(e)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
