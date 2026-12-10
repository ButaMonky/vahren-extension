# 作者の下見と、通常出撃を経る道路の修復を確認する。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")
const WORK := "res://data/strategy/bridge_repair.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "渡し橋の見本を開く " + doc.problem):
		await _preview(doc.data)
		await _play(doc.data)
	print("章の道路開閉の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _preview(doc: Dictionary) -> void:
	var original := doc.duplicate(true)
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	var preview := editor._preview
	if _check(preview != null and preview.flow.current_id == "detour", "作者画面で封鎖を下見する"):
		_check(_has_text(preview, "道路の下見") and _has_text(preview, "封鎖"), "下見に封鎖の説明が出る")
		preview._advance()
		_check(preview.flow.current_id == "defend" and doc == original, "道の状態が分岐に反映され、作品は変わらない")
	editor.queue_free()
	await process_frame


func _play(doc: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "通常のタイトルから渡し守を選ぶ"):
		return
	var story: Node = game._story_view
	story._advance()
	story._advance()
	if not _check(story.flow.current_id == "defend" and _press(story, "戦略地図へ"), "封鎖を条件に迂回の戦闘へ進む"):
		return
	var bridge := root.get_node("Bridge")
	var slot := 3000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var saved: bool = bridge.save_game(slot)
	var loaded: bool = saved and bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(bridge.save_path(slot))
	if not _check(loaded, "封鎖中の戦略を保存して開き直す"):
		return
	game._after_load()
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	_check(_has_text(game, "封鎖中の道　北岬の灯台"), "戦略地図の拠点欄に封鎖先が出る")
	var capture := OS.get_environment("VAHREN_ROAD_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "封鎖中の戦略地図を記録する")
	for index in game.person_list.item_count:
		if game.person_list.get_item_metadata(index) == "mio":
			game.person_list.select(index)
	game._refresh_formation_selection()
	if not _check(_press(game, "出撃") and "tower" not in game._targets() and "pass" in game._targets(),
			"封鎖中の灯台は出撃先から外れ、迂回先は選べる"):
		return
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "迂回先へ通常出撃する"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	while battle.sim.winner == -1 and battle.sim.tick < 100:
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner == 2, "戦闘が時間切れで終了する"):
		return
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	if not _check(_press(game.dialog, "閉じる [Esc]"), "戦闘結果の窓を閉じる"):
		return
	game.set_process(true)
	await process_frame
	await process_frame
	game.set_process(false)
	story = game._story_view
	if _check(story != null and story.flow.current_id == "ready", "戦闘結果から章に戻り修復の台詞が出る"):
		story._advance()
		_check(story.flow.current_id == "end", "通れることを分岐から確認して章を終える")
		_press(story, "閉じる")
	_check(game.core.is_road_active("port", "tower") and game.core.is_road_active("tower", "port")
		and game.core.blocked_road_pairs().is_empty(), "修復した橋を両方向から使える")


func _press(parent: Node, text: String, prefix := false) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and (button.text == text or (prefix and button.text.begins_with(text))):
			button.pressed.emit()
			return true
	return false


func _has_text(parent: Node, text: String) -> bool:
	for child: Node in parent.find_children("*", "", true, false):
		if (child is Label or child is Button or child is RichTextLabel) and text in child.text:
			return true
	return false


func _check(ok: bool, line: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + line)
	return ok
