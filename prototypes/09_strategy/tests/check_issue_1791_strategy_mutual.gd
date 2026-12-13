# #1791 戦略画面の戦果の窓で、相打ちを「時間切れ」と出さない試験。
#  1. 両軍を同じ刻みに全滅させると、戦略へ返す戦闘結果に mutual の印が付く（winner・timeout は今までどおり）。
#  2. 戦闘画面から戻ると、戦略画面の戦果の窓が相打ちの文言になる（攻め側・守り側の両方の立場）。
#  3. 同じ結果から印だけ外した（ふつうの時間切れと同じ）ときと、戦略の状態（拠点・人材・兵数など）が同じ。
#     違うのは記録（ログ）の1行の文言だけ。
#  4. 両軍が残ったままの本当の時間切れは、印が付かず、今までの「時間切れ」の文言のまま。
# 実行: godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_1791_strategy_mutual.gd
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const STRATEGY_SCENE := "res://scenes/strategy.tscn"

# main.gd は自動読込（Bridge など）を使うので、試験の起動後に load する（preload だと読めない）。
var MainScript: Script
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	MainScript = load("res://scripts/main.gd")
	_rule()
	var c = StrategyData.make_core()
	c.new_game(5)
	var from := "b01"
	var ids: Array = c.persons_in(from, c.bases[from]["owner"]).map(func(p): return p["id"])
	var at: Dictionary = c.make_attack(ids, "b15")
	var stage := StrategyBattle.build_stage(c, at, "attack")
	var snap: Dictionary = c.to_dict()
	_check(c.player_faction() == at.attacker, "プレイヤーの勢力が攻め側")
	var base_name := String(c.bases[at.to].name)

	# 1・2：相打ちの戦闘から、戦闘画面の「戦略へ戻る」で戻る。
	var main: Node = await _battle(at, stage)
	var sim = main.sim
	for i in sim.n:
		if sim.alive[i] == 1 and sim.team[i] < 2:
			sim.native.adjust_unit_hp(i, -1.0e9)
	var guard := 0
	while sim.winner == -1 and guard < 5:
		sim.step()
		guard += 1
	_check(sim.winner == BattleTime.TIMEOUT_WINNER and sim.alive_count(0) == 0 and sim.alive_count(1) == 0,
			"両軍が同じ刻みに全滅し、勝敗の値は今までどおり2（勝者 %d）" % sim.winner)
	var res: Dictionary = StrategyBattle.collect(sim, stage)
	_check(res.get("mutual", false) == true and res.get("timeout", false) == true and res["winner"] == "defend",
			"戦略へ返す結果に相打ちの印が付き、守り側の勝ち・timeout の印は今までどおり（%s）" % str(res.keys()))
	var bridge := root.get_node("Bridge")
	bridge.core = c
	main._back_to_strategy()
	_check(bridge.battle_result.get("mutual", false) == true and bridge.battle_result.get("timeout", false) == true,
			"戦闘画面から戦略へ渡す結果にも相打ちの印がある")
	var game: Node = await _wait_scene(STRATEGY_SCENE)
	await _close_battle(main)
	if not _check(game != null and game.dialog != null, "戦略画面に戻り、戦果の窓が開く"):
		_finish()
		return
	_check(_has_text(game.dialog, "相打ち　攻め側は拠点を取れず　%s の戦い" % base_name),
			"攻め側から見た戦果の窓の見出しが相打ち")
	_check(_has_text(game.dialog, "両軍が同時に全滅しました。守り側の勝ちとなり、攻め側は拠点を取れません。"),
			"相打ちの説明の行が出る")
	_check(not _has_text(game.dialog, "時間切れ"), "相打ちの戦果の窓に「時間切れ」と出ない")
	_check(c.log_lines.any(func(t: String) -> bool: return "相打ち" in t), "記録にも相打ちと残る")
	var mutual_state := _state(c)
	var mutual_log: Array = c.log_lines.duplicate()
	_close(game)
	await process_frame

	# 3：同じ結果から相打ちの印だけを外して（ふつうの時間切れの扱い）、状態が同じか比べる。
	var c2 = _restore(snap)
	var plain := res.duplicate(true)
	plain.erase("mutual")
	game = await _open_result(c2, at, stage, plain)
	_check(_has_text(game.dialog, "時間切れ　攻め側は引き上げ　%s の戦い" % base_name)
			and _has_text(game.dialog, "守り側が拠点を維持し、攻め側の生存兵は出撃元へ戻りました。")
			and not _has_text(game.dialog, "相打ち"), "印の無い時間切れの戦果の窓は今までの文言")
	_check(_state(c2) == mutual_state, "相打ちでも、拠点・人材・兵数などの戦略の状態はふつうの時間切れと同じ")
	var diff := _log_diff(mutual_log, c2.log_lines)
	_check(diff.size() == 2 and "相打ち" in diff[0] and "時間切れで" in diff[1],
			"違うのは記録の1行の文言だけ（%s）" % str(diff))
	_close(game)
	await process_frame

	# 2（守り側の立場）：プレイヤーを守り側にして同じ相打ちの結果を開く。
	var c3 = _restore(snap)
	for f: Dictionary in c3.factions:
		f["player"] = String(f.id) == String(at.defender)
	_check(c3.player_faction() == at.defender, "プレイヤーを守り側の勢力にした")
	game = await _open_result(c3, at, stage, res.duplicate(true))
	_check(_has_text(game.dialog, "相打ち　防衛成功　%s の戦い" % base_name) and not _has_text(game.dialog, "時間切れ"),
			"守り側から見た戦果の窓の見出しが相打ち（防衛成功）")
	_close(game)
	await process_frame

	# 4：両軍が残ったままの本当の時間切れ。
	var c4 = _restore(snap)
	main = await _battle(at, stage)
	sim = main.sim
	sim.change_deadline(-3600)
	guard = 0
	while sim.winner == -1 and guard < 5:
		sim.step()
		guard += 1
	_check(sim.winner == BattleTime.TIMEOUT_WINNER and sim.alive_count(0) > 0 and sim.alive_count(1) > 0,
			"制限時間を縮めると両軍が残ったまま時間切れ（勝者 %d）" % sim.winner)
	var timeout_res: Dictionary = StrategyBattle.collect(sim, stage)
	_check(timeout_res.get("timeout", false) == true and not timeout_res.has("mutual") and timeout_res["winner"] == "defend",
			"ふつうの時間切れでは相打ちの印を書かない")
	await _close_battle(main)
	game = await _open_result(c4, at, stage, timeout_res)
	_check(_has_text(game.dialog, "時間切れ　攻め側は引き上げ　%s の戦い" % base_name) and not _has_text(game.dialog, "相打ち"),
			"ふつうの時間切れの戦果の窓は今までの文言")
	_check(c4.log_lines.any(func(t: String) -> bool: return "は時間切れで" in t), "ふつうの時間切れの記録も今までの文言")
	_close(game)
	await process_frame
	_finish()


# 相打ちの決まりは BattleTime の1か所だけ。戦闘画面（main.gd）の関数も同じ答えを返す。
func _rule() -> void:
	var T := BattleTime.TIMEOUT_WINNER
	for args: Array in [[T, 0, 0], [T, 3, 0], [T, 0, 2], [0, 0, 0], [1, 0, 0], [-1, 0, 0]]:
		_check(MainScript.is_mutual_destruction(args[0], args[1], args[2])
				== BattleTime.is_mutual_destruction(args[0], args[1], args[2]), "戦闘画面と同じ決まり %s" % str(args))
	_check(BattleTime.is_mutual_destruction(T, 0, 0) and not BattleTime.is_mutual_destruction(T, 1, 0)
			and not BattleTime.is_mutual_destruction(0, 0, 0), "勝敗が2で両軍0体のときだけ相打ち")


func _battle(at: Dictionary, stage: Dictionary) -> Node:
	root.get_node("Bridge").battle_request = {"attack": at, "stage": stage}
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main.paused = true
	main.sim.set_auto(0, false)
	main.sim.set_auto(1, false)
	return main


func _close_battle(main: Node) -> void:
	for player: AudioStreamPlayer in main.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	main.queue_free()
	await process_frame


# 保存の形から同じ戦略の状態を作り直す。
func _restore(snap: Dictionary):
	var core = StrategyData.make_core()
	var err: String = core.from_dict(snap.duplicate(true))
	_check(err.is_empty(), "保存の形から読み直せる %s" % err)
	return core


# 戦闘から戻った直後と同じように、戦略画面を開いて戦果の窓を出す。
func _open_result(core, at: Dictionary, stage: Dictionary, res: Dictionary) -> Node:
	var bridge := root.get_node("Bridge")
	bridge.core = core
	bridge.battle_request = {"attack": at.duplicate(true), "stage": stage}
	bridge.battle_result = res
	bridge.battle_save_id = ""
	var game: Node = (load(STRATEGY_SCENE) as PackedScene).instantiate()
	root.add_child(game)
	for i in 4:
		await process_frame
	return game


func _wait_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			return null
		await process_frame
	for i in 3:
		await process_frame
	return current_scene


func _close(game: Node) -> void:
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	if game == current_scene:
		current_scene = null
	root.remove_child(game)
	game.queue_free()
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_request = {}
	bridge.battle_result = {}


# 記録（ログ）を除いた戦略の状態。
func _state(core) -> String:
	var d: Dictionary = core.to_dict()
	d.erase("log")
	return JSON.stringify(JSON.parse_string(JSON.stringify(d)), "", true)


# 2つの記録で違う行だけを [a の行, b の行, ...] で返す。
func _log_diff(a: Array, b: Array) -> Array:
	var out: Array = []
	if a.size() != b.size():
		return ["行数が違う %d / %d" % [a.size(), b.size()]]
	for i in a.size():
		if a[i] != b[i]:
			out.append(a[i])
			out.append(b[i])
	return out


func _has_text(node: Node, text: String) -> bool:
	if node == null:
		return false
	for label: Node in node.find_children("*", "Label", true, false):
		if text in (label as Label).text:
			return true
	return false


func _finish() -> void:
	print("issue_1791_strategy_mutual: %d OK / %d NG" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
