# 戦闘のキー操作（Q/E で部隊を順に選ぶ、[ ] で速さを上下する）の確認。
extends SceneTree

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	var mine: Array = []
	for s in game.sim.squad_n:
		if game.sim.squad_alive[s] == 1 and game.sim.squad_team[s] == game.PLAYER_TEAM and game._player_owns_squad(s):
			mine.append(s)
	_check(mine.size() >= 2, "操作できる部隊が2つ以上ある（%d）" % mine.size())
	game.view.selected = {}
	_key(game, KEY_E)
	_check(game.view.selected.keys() == [mine[0]], "Eで最初の部隊を選ぶ")
	_key(game, KEY_E)
	_check(game.view.selected.keys() == [mine[1]], "もう一度Eで次の部隊")
	_key(game, KEY_Q)
	_check(game.view.selected.keys() == [mine[0]], "Qで前の部隊")
	_key(game, KEY_Q)
	_check(game.view.selected.keys() == [mine[mine.size() - 1]], "先頭からQで最後の部隊へ回る")
	game.speed_i = 0
	_key(game, KEY_BRACKETRIGHT)
	_check(game.speed_i == 1, "]で速さを上げる")
	for i in game.SPEEDS.size() + 2:
		_key(game, KEY_BRACKETRIGHT)
	_check(game.speed_i == game.SPEEDS.size() - 1, "]は上限で止まる")
	_check(game.SPEEDS == [1, 2, 4, 8, 16], "速さは ×1・×2・×4・×8・×16（前の3段の番号は変えない）")
	var keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
	for i in keys.size():
		_key(game, keys[i])
		_check(game.speed_i == i, "数字キー %d で ×%d" % [i + 1, game.SPEEDS[i]])
	# ×16 で1秒分の時間を 60 コマに分けて渡すと、約16秒分の刻みが進む（遅れを捨てない）
	game.paused = false
	game.speed_i = 4
	var t0: int = game.sim.tick
	for i in 60:
		game._process(1.0 / 60.0)
	var advanced: float = float(game.sim.tick - t0) * game.sim.dt
	_check(advanced > 15.0 and advanced < 17.0 or game.sim.winner != -1, "×16 で1秒に約16秒進む（%.2f 秒）" % advanced)
	game.paused = true
	for i in game.SPEEDS.size() + 2:
		_key(game, KEY_BRACKETLEFT)
	_check(game.speed_i == 0, "[は下限で止まる")
	game.view.selected = {mine[0]: true}
	var ctrl_e := InputEventKey.new()
	ctrl_e.keycode = KEY_E
	ctrl_e.ctrl_pressed = true
	ctrl_e.pressed = true
	game._unhandled_input(ctrl_e)
	_check(game.view.selected.keys() == [mine[0]], "Ctrl+Eでは部隊の選択を変えない")
	print("キー操作の試験：成功 %d / 失敗 %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _key(game: Node, code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	game._unhandled_input(e)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: ", label)
	return ok
