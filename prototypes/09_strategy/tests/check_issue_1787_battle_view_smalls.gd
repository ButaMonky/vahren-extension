# #1787 戦闘画面の小さい残りの試験。
#  1. 左クリックの選択（1点・囲み）を実際のマウス入力として流し、拡大・スクロール中でも
#     イベントの位置どおりに選べること（右クリックと同じ _world_of を通す）。
#  2. 両軍が同じ刻みに全滅した（相打ち）とき、結果の文言が「時間切れ」ではなく相打ちと分かること。
#     勝敗（守り側の勝ち・timeout の印）は変えないこと。ふつうの時間切れの文言はそのままであること。
# 実行: godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_1787_battle_view_smalls.gd
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const BattleTime := preload("res://scripts/battle_time.gd")

# main.gd は自動読込（Bridge など）を使うので、試験の起動後に load する（preload だと読めない）。
var MainScript: Script
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	MainScript = load("res://scripts/main.gd")
	_wording_rules()
	var main: Node = await _battle()
	_click_select(main)
	_box_select_while_scrolling(main)
	_mutual_destruction(main)
	await _close(main)
	main = await _battle()
	_timeout(main)
	await _close(main)
	print("issue_1787_battle_view_smalls: %d OK / %d NG" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# 文言を決める関数だけの確認（画面なし）。
func _wording_rules() -> void:
	var T := BattleTime.TIMEOUT_WINNER
	_check(MainScript.is_mutual_destruction(T, 0, 0), "勝敗が2で両軍0体なら相打ち")
	_check(not MainScript.is_mutual_destruction(T, 3, 0) and not MainScript.is_mutual_destruction(T, 0, 2),
			"片方が残っていれば相打ちではない（ふつうの時間切れ）")
	_check(not MainScript.is_mutual_destruction(0, 0, 0) and not MainScript.is_mutual_destruction(-1, 0, 0),
			"勝敗が2以外なら相打ちとしない")
	var mutual: String = MainScript.end_result_text(T, false, true)
	_check(mutual.contains("相打ち") and not mutual.contains("時間切れ") and mutual.contains("守り側の勝ち"),
			"相打ちの決着文は相打ちと守り側の勝ちを言い、時間切れと言わない（%s）" % mutual)
	var timeout: String = MainScript.end_result_text(T, false, false)
	_check(timeout == "時間切れ　守り側の勝ち\n攻め側は出撃元へ引き上げ", "ふつうの時間切れの決着文は変わらない")
	_check(MainScript.end_result_text(0, true, false) == "勝利！" and MainScript.end_result_text(1, false, false) == "敗北……",
			"勝ち・負けの決着文は変わらない")
	_check(MainScript.hud_state_text(T, true, false) == "相打ち（守り側の勝ち）", "上の帯：相打ち")
	_check(MainScript.hud_state_text(T, false, false) == "時間切れ（守り側の勝ち）", "上の帯：時間切れは変わらない")
	_check(MainScript.hud_state_text(0, false, false) == "青の勝ち" and MainScript.hud_state_text(1, false, false) == "赤の勝ち"
			and MainScript.hud_state_text(-1, false, true) == "一時停止中" and MainScript.hud_state_text(-1, false, false) == "戦闘中",
			"上の帯：ほかの状態は変わらない")


func _battle() -> Node:
	var c = StrategyData.make_core()
	c.new_game(5)
	var from := "b01"
	var ids: Array = c.persons_in(from, c.bases[from]["owner"]).map(func(p): return p["id"])
	var at: Dictionary = c.make_attack(ids, "b15")
	var stage := StrategyBattle.build_stage(c, at, "attack")
	root.get_node("Bridge").battle_request = {"attack": at, "stage": stage}
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main.paused = true
	main.sim.set_auto(0, false)
	main.sim.set_auto(1, false)
	return main


func _close(main: Node) -> void:
	for player: AudioStreamPlayer in main.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	main.queue_free()
	await process_frame
	root.get_node("Bridge").battle_request.clear()


func _mine(main: Node) -> Array:
	var sim = main.sim
	var out: Array = []
	for s in sim.squad_n:
		if sim.squad_team[s] == main.PLAYER_TEAM and sim.squad_alive[s] == 1 and main._player_owns_squad(s):
			out.append(s)
	return out


# 拡大して、カメラを world の近くへずらす。
func _look_at(main: Node, world: Vector2, zoom_index: int, offset: Vector2) -> void:
	main.zoom_i = zoom_index
	main._apply_zoom()
	main.camera.position = world + offset
	main.camera.force_update_scroll()


func _screen_of(main: Node, world: Vector2) -> Vector2:
	return main.get_viewport().get_canvas_transform() * world


func _left(main: Node, pressed: bool, pos: Vector2, shift := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.shift_pressed = shift
	e.position = pos
	e.global_position = pos
	main._unhandled_input(e)


func _motion(main: Node, pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	main._unhandled_input(e)


func _chip_point(main: Node, squad: int) -> Vector2:
	return main.view.foot_of(main.sim.squad_leader[squad]) - Vector2(0, 4)


# 1点クリック：マウスの今の位置ではなく、イベントの位置で選ぶ。
func _click_select(main: Node) -> void:
	var mine := _mine(main)
	if not _check(mine.size() >= 2, "自分の部隊が2つ以上ある"):
		return
	var a: Vector2 = _chip_point(main, mine[0])
	var b: Vector2 = _chip_point(main, mine[1])
	_look_at(main, a, main.ZOOMS.size() - 1, Vector2(37, -21))
	_check(main.camera.zoom.x > 1.0, "拡大している（倍率 %s）" % main.camera.zoom.x)
	main.view.selected = {}
	var pa := _screen_of(main, a)
	_left(main, true, pa)
	_left(main, false, pa)
	_check(main.view.selected == {mine[0]: true}, "拡大・スクロール中の1点クリックでチップの部隊を選ぶ（選択 %s）" % str(main.view.selected))
	var pb := _screen_of(main, b)
	_left(main, true, pb, true)
	_left(main, false, pb, true)
	_check(main.view.selected == {mine[0]: true, mine[1]: true}, "Shift＋クリックで部隊を足す（選択 %s）" % str(main.view.selected))
	# 何もない所（ユニットのいない戦場の点）をクリックすると選ぶのをやめる。
	var empty := Vector2(-4000, -4000)
	_check(main._unit_at(empty, main.PLAYER_TEAM) == -1, "空き地にはユニットがいない")
	_look_at(main, empty, main.ZOOMS.size() - 1, Vector2(15, 9))
	var pe := _screen_of(main, empty)
	_left(main, true, pe)
	_left(main, false, pe)
	_check(main.view.selected.is_empty(), "何もない所のクリックで選ぶのをやめる")


# 囲み選択：押した後にカメラが動いても、押した点は押した時の戦場の位置のまま使う。
func _box_select_while_scrolling(main: Node) -> void:
	var mine := _mine(main)
	if mine.size() < 2:
		return
	var f0: Vector2 = main.view.foot_of(main.sim.squad_leader[mine[0]])
	var f1: Vector2 = main.view.foot_of(main.sim.squad_leader[mine[1]])
	var rect := Rect2(f0, Vector2.ZERO).expand(f1).grow(6)
	var expected := {}
	for s: int in mine:
		for id in main.sim.squad_members[s]:
			if main.sim.alive[id] == 1 and rect.has_point(main.view.foot_of(id)):
				expected[s] = true
				break
	_check(expected.has(mine[0]) and expected.has(mine[1]), "囲む四角に選びたい2部隊が入る")
	main.view.selected = {}
	_look_at(main, rect.get_center(), 1, Vector2(-30, 18))
	var before: Transform2D = main.get_viewport().get_canvas_transform()
	var press := _screen_of(main, rect.position)
	_left(main, true, press)
	_motion(main, press + Vector2(40, 30))
	_check(main.box.active, "ドラッグ中は四角を描く")
	# ドラッグ中にカメラが動く（WASD・中ドラッグのスクロール）。
	main.camera.position += Vector2(90, -55)
	main.camera.force_update_scroll()
	_check(main.get_viewport().get_canvas_transform() != before, "ドラッグ中にカメラが動いた")
	var release := _screen_of(main, rect.end)
	_check(release.distance_to(press) >= 6.0, "離す位置は押した位置から6px以上離れている")
	_left(main, false, release)
	_check(not main.box.active, "離したら四角を消す")
	_check(main.view.selected == expected, "スクロール中の囲み選択は押した時の戦場の点から数える（選択 %s、期待 %s）" % [
			str(main.view.selected), str(expected)])


# 相打ち：両軍を同じ刻みで倒すと、勝敗は今までどおり守り側の勝ち（値2）、文言だけ相打ちになる。
func _mutual_destruction(main: Node) -> void:
	var sim = main.sim
	for i in sim.n:
		if sim.alive[i] == 1 and sim.team[i] < 2:
			sim.native.adjust_unit_hp(i, -1.0e9)
	var guard := 0
	while sim.winner == -1 and guard < 5:
		sim.step()
		guard += 1
	_check(sim.winner == BattleTime.TIMEOUT_WINNER and sim.alive_count(0) == 0 and sim.alive_count(1) == 0,
			"両軍が同じ刻みに全滅すると勝敗の値は今までどおり2（勝者 %d、青 %d、赤 %d）" % [sim.winner, sim.alive_count(0), sim.alive_count(1)])
	var res: Dictionary = StrategyBattle.collect(sim, root.get_node("Bridge").battle_request["stage"])
	_check(res["winner"] == "defend" and res.get("timeout", false) == true, "戦略へ返す結果も今までどおり（守り側の勝ち・timeout の印）")
	main._process(0.016)
	_check(main.end_label.visible and main.end_label.text.begins_with("相打ち") and not main.end_label.text.contains("時間切れ"),
			"決着の文言が相打ちと分かる（%s）" % main.end_label.text)
	_check(main.hud.text.contains("相打ち（守り側の勝ち）") and not main.hud.text.contains("時間切れ（"), "上の帯も相打ちと出す")


# ふつうの時間切れ（両軍が残っている）は今までの文言のまま。
func _timeout(main: Node) -> void:
	var sim = main.sim
	sim.change_deadline(-3600)
	var guard := 0
	while sim.winner == -1 and guard < 5:
		sim.step()
		guard += 1
	_check(sim.winner == BattleTime.TIMEOUT_WINNER and sim.alive_count(0) > 0 and sim.alive_count(1) > 0,
			"制限時間を縮めると両軍が残ったまま時間切れになる（勝者 %d）" % sim.winner)
	main._process(0.016)
	_check(main.end_label.text.begins_with("時間切れ　守り側の勝ち") and not main.end_label.text.contains("相打ち"),
			"時間切れの決着の文言は変わらない（%s）" % main.end_label.text)
	_check(main.hud.text.contains("時間切れ（守り側の勝ち）"), "上の帯の時間切れも変わらない")


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
