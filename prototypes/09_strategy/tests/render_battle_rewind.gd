# 戦闘の巻き戻しの見た目（#1427 段階③、docs/codex/tasks/BATTLE-REWIND.md §4.4・§6 ③）を、実際の戦闘画面で確かめる。
#   main.tscn で戦略の戦闘を開き、巻き戻しの記録をつけて刻みを進め、倒れた人が出たら戻す。
#   青い膜と「◀◀ n秒もどった」が出て 0.4秒・1.2秒で消えること、入力を受け取らないこと、生き返った人と弾の表示を見る。
#   描画ありで動かすと（--headless なし）、膜の色を画面の写しで確かめ、VAHREN_REWIND_CAPTURE に PNG を保存する。
# 使い方：godot --path . --script res://tests/render_battle_rewind.gd（画面なしでも描画以外は確かめる）
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const BattleRewind := preload("res://scripts/battle_rewind.gd")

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
	var effect = main.rewind_effect
	_check(effect != null and effect.get_parent() is CanvasLayer and not effect.active(), "巻き戻しの表示が画面の層にあり、最初は出ていない")
	_check(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE and effect.veil.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and effect.label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "膜と文字はマウスの入力を受け取らない")
	# 試験のため、この戦闘に巻き戻しの記録をつける（作品では battle_rewind( を書いた技がある戦闘だけ記録する）。
	sim._rewind = BattleRewind.new()
	sim._rewind.setup({"battle_rewind": {"always_record": true}}, sim.rate())
	sim._rewind_initial = true
	var fallen := -1
	var fallen_at := -1
	var previous = sim.alive.duplicate()
	while fallen < 0 and sim.native_tick < 3000 and sim.winner == -1:
		sim.step()
		main.view.on_step()
		sim.view_events.clear()
		# 倒れたのが建物で区切りになった刻みなどは飛ばし、2秒より前の記録が残っているときだけ使う。
		if sim.native_tick >= 90 and sim._rewind.available_seconds(sim.native_tick + 1) >= 2:
			for i in sim.n:
				if previous[i] == 1 and sim.alive[i] == 0:
					fallen = i
					break
		previous = sim.alive.duplicate()
		fallen_at = sim.native_tick
	if not _check(fallen >= 0, "戦いの中で倒れた人が出る（%d 刻み）" % fallen_at):
		_finish()
		return
	var before := await _frame_color()
	_check(sim.request_rewind(2), "倒れた直後に2秒の巻き戻しを受け付ける")
	sim.step()
	main.view.on_step()
	var restored_tick: int = sim.native_tick
	main._process(0.0)
	_check(sim.view_events.is_empty() and effect.active(), "表示側が巻き戻しの知らせを読み、膜と文字を出す")
	_check(effect.label.visible and effect.label.text == "◀◀ 2秒もどった", "上部中央に「◀◀ 2秒もどった」（%s）" % effect.label.text)
	_check(effect.veil.visible and is_equal_approx(effect.veil.color.a, 0.35) and effect.veil.color.b > effect.veil.color.r,
		"画面全体に薄い青の膜（透明度 0.35）")
	_check(restored_tick < fallen_at and sim.alive[fallen] == 1, "倒れた人が生き返る（%d → %d 刻み）" % [fallen_at, restored_tick])
	var homing = main.view.find_children("*", "Node2D", true, false).filter(func(node: Node) -> bool: return node.has_method("refresh") and "positions" in node)
	var shots_match := true
	for layer in homing:
		layer.refresh()
		shots_match = shots_match and layer.positions == sim.native.get_homing_shots()
	_check(shots_match, "弾の表示は戻した時点の弾だけ（消えた弾が残らない）")
	var revived_drawn: bool = sim.alive[fallen] == 1 and sim.hp[fallen] > 0.0
	_check(revived_drawn, "生き返った人は体力があり、立った絵で描かれる対象になる")
	var during := await _frame_color()
	if DisplayServer.get_name() != "headless":
		_check(during.b - before.b > 0.05 and during.b > during.r, "画面の写しが青く寄る（前 %s → 後 %s）" % [before, during])
		var capture := OS.get_environment("VAHREN_REWIND_CAPTURE")
		if not capture.is_empty():
			_check(root.get_texture().get_image().save_png(capture) == OK, "巻き戻し直後の画面を保存する")
	effect.advance(0.41)
	_check(not effect.veil.visible and effect.label.visible, "0.4秒で膜が消え、文字は残る")
	effect.advance(0.8)
	_check(not effect.active(), "1.2秒で文字も消える")
	_finish()


# 画面の中央付近の平均の色（描画が無いときは黒）。
func _frame_color() -> Color:
	await process_frame
	if DisplayServer.get_name() == "headless":
		return Color.BLACK
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var total := Color(0, 0, 0, 0)
	var count := 0
	for y in range(400, 680, 20):
		for x in range(700, 1220, 20):
			total += image.get_pixel(x, y)
			count += 1
	return total / float(count)


func _finish() -> void:
	print("render_battle_rewind: %d OK / %d NG" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, title: String) -> bool:
	if ok:
		_passed += 1
		print("OK ", title)
	else:
		_failed += 1
		print("NG ", title)
	return ok
