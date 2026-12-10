# 片方向の停戦を作者が下見し、戦略画面で出撃と期限を確かめる。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")
const WORK := "res://data/strategy/north_cape_truce.json"
var passed := 0
var failed := 0


# オートロードの準備後に始める。
func _initialize() -> void:
	_run.call_deferred()


# 下見、戦略、逆方向からの戦闘を通す。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "見本の作品を開く " + doc.problem):
		await _preview(doc.data)
		await _play(doc.data)
	print("期限つき停戦の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 作者が地図を変えずに、期限と方向を次の条件で読める。
func _preview(doc: Dictionary) -> void:
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	if _check(editor._preview != null and editor._preview.flow.current_id == "signed",
			"作者のLua変更の下見を開始"):
		_check(_has_text(editor._preview, "渡し守 → 北岬の番所（1か月）"), "下見に出撃を止める方向と期間が出る")
		editor._preview._advance()
		_check(editor._preview.flow.current_id == "leave", "下見の次の場面も停戦の向きを条件で判定")
	editor.queue_free()
	await process_frame


# 実画面で停戦を成立させ、保存・逆方向の出撃・翌月を通す。
func _play(doc: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "渡し守を選んで通常の章を開く"):
		return
	var story: Node = game._story_view
	story._advance()
	story._advance()
	if not _check(story.flow.current_id == "leave" and _press(story, "閉じる"), "章を通して戦略地図へ戻る"):
		return
	game.on_map_click(game.base_pos("tower"), MOUSE_BUTTON_LEFT)
	_check("こちらの出撃不可（残り1か月）" in game.base_info.text and "相手の出撃不可" not in game.base_info.text,
		"拠点欄にプレイヤー側だけの出撃制限が表示される")
	var capture := OS.get_environment("VAHREN_TRUCE_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "拠点の情報欄を記録する")
	var bridge := root.get_node("Bridge")
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var saved: bool = bridge.save_game(slot)
	var reloaded: bool = saved and bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(bridge.save_path(slot))
	if not _check(reloaded, "通常の保存枠から戦略を再開"):
		return
	game._after_load()
	var core = game.core
	var initial_round: int = core.round_no
	_check(not core.can_attack(["mio"], "tower").is_empty() and core.can_attack(["toki"], "port").is_empty(),
		"保存後も同じ方向だけが止まっている")
	core.end_faction_turn()
	var attacking := false
	for i in 8:
		var action: Dictionary = core.cpu_next("coast")
		if action.type == "end":
			break
		game._cpu_step()
		if action.type == "attack":
			attacking = true
			break
	if not _check(attacking and _has_text(game.dialog, "攻め：北岬の番所")
			and _press(game.dialog, "戦う（戦闘画面へ）"), "逆方向のCPU出撃を通常の編成画面から開始"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	while battle.sim.tick < 90 and battle.sim.winner == -1:
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner >= 0 and battle.end_label.visible, "片方向の停戦下でも逆方向の戦闘が決着"):
		return
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await scene_changed
	game = current_scene
	game.set_process(false)
	while game.core.round_no == initial_round:
		game.core.end_faction_turn()
	game.on_map_click(game.base_pos("tower"), MOUSE_BUTTON_LEFT)
	_check(game.core.can_attack(["mio"], "tower").is_empty() and "こちらの出撃不可" not in game.base_info.text,
		"翌月は港からの出撃を再開でき、拠点欄に期限が残らない")


# 表示されたボタンの信号で製品の操作を実行する。
func _press(parent: Node, text: String, prefix := false) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == text or (prefix and button.text.begins_with(text)):
			button.pressed.emit()
			return true
	return false


# ラベルや選択肢から指定された表示を探す。
func _has_text(parent: Node, text: String) -> bool:
	for child in parent.find_children("*", "", true, false):
		if child is Label or child is Button:
			if text in child.text:
				return true
	return false


# 結果を集計する。
func _check(ok: bool, line: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + line)
	return ok
