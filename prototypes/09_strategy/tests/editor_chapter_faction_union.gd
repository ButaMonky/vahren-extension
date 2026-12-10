# 作者の下見と通常開始で同じ併合が成立し、引き継いだ人材で出撃できる。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")
const WORK := "res://data/strategy/harbor_union.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "見本の作品を開く " + doc.problem):
		await _preview(doc.data)
		await _play(doc.data)
	print("勢力併合の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _preview(doc: Dictionary) -> void:
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	if _check(editor._preview != null and editor._preview.flow.current_id == "signed",
			"作者画面で併合の場面を下見する"):
		_check(_has_text(editor._preview, "勢力併合の下見　北岬の番所 → 渡し守"), "下見に引き継ぎ先が表示される")
		editor._preview._advance()
		_check(editor._preview.flow.current_id == "ready" and doc.bases[1].owner == "coast",
			"下見の分岐に反映し、元作品の領有は維持する")
	editor.queue_free()
	await process_frame


func _play(doc: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "渡し守を選ぶ"):
		return
	var story: Node = game._story_view
	story._advance()
	story._advance()
	if not _check(story.flow.current_id == "ready" and _press(story, "閉じる"), "通常の章で併合と領有の分岐を通る"):
		return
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
	game.on_map_click(game.base_pos("tower"), MOUSE_BUTTON_LEFT)
	if not _check(core.bases.warehouse.owner == "ferrymen" and core.persons.toki.faction == "ferrymen"
			and _has_text(game.base_info, "渡し守") and _roster_shows(game.person_list, "toki", "トキ"),
			"併合した北岬の拠点欄に、存続勢力と引き継いだ隊長が表示される"):
		return
	var capture := OS.get_environment("VAHREN_UNION_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "引き継いだ拠点の画面を記録する")
	game._open_battle_dialog(core.make_attack(["toki"], "ridge_keep"), "attack", false)
	if not _check(_has_text(game.dialog, "トキ") and _press(game.dialog, "戦う（戦闘画面へ）"),
			"引き継いだ人材で通常出撃する"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	_check(battle.sim.battle_person_state("toki") == "alive", "引き継いだ隊長が戦場に出る")


func _roster_shows(list: ItemList, id: String, label: String) -> bool:
	for index in list.item_count:
		if list.get_item_metadata(index) == id and label in list.get_item_text(index):
			return true
	return false


func _press(parent: Node, text: String, prefix := false) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == text or (prefix and button.text.begins_with(text)):
			button.pressed.emit()
			return true
	return false


func _has_text(parent: Node, text: String) -> bool:
	if (parent is Label or parent is Button or parent is RichTextLabel) and text in parent.text:
		return true
	for child in parent.find_children("*", "", true, false):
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
