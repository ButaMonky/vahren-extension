# 章の拠点表示を作者の下見と戦略マップ・戦闘の入口で確認する。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Events := preload("res://scripts/strategy/scenario_event_editor.gd")
const WORK := "res://data/strategy/bridge_repair.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 元の章と戦場を使い、道路工事の代わりに灯台が隠れて再び見える章にする。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var doc := Authoring.new()
	if _check(doc.open(WORK) == OK, "渡し橋の見本を開く " + doc.problem):
		var scenario := doc.data.duplicate(true)
		var reserve: Dictionary = scenario.persons[0].duplicate(true)
		reserve.id = "reserve"
		reserve.name = "マキ"
		scenario.persons.append(reserve)
		var nodes: Array = scenario.events[0].nodes
		nodes[1].lua = 'set_base_visible("tower", false)'
		nodes[2].text = "灯台が姿を消した。迂回路の柵へ向かおう。"
		nodes[3].lua = 'return base_is_visible("tower") == false and base_is_visible("pass")'
		nodes[5].lua = 'set_base_visible("tower", true)'
		nodes[6].text = "灯台が再び見える。"
		nodes[7].lua = 'return base_is_visible("tower")'
		await _preview(scenario)
		await _play(scenario)
	print("章の拠点表示の作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 作者の下見の変更を分岐から読めることと、作品への非永続性を確かめる。
func _preview(scenario: Dictionary) -> void:
	var original := scenario.duplicate(true)
	var editor := Events.new()
	editor.scenario = scenario
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	editor._play(true)
	var preview := editor._preview
	if _check(preview != null and preview.flow.current_id == "detour", "作者画面で灯台を隠す場面を下見する"):
		_check(_has_text(preview, "拠点の下見") and _has_text(preview, "北岬の灯台 → 非公開"),
			"下見に灯台が非公開になったことが表示される")
		preview._advance()
		_check(preview.flow.current_id == "defend" and scenario == original,
			"章の分岐では灯台が非公開、元の作品データには変更なし")
	editor.queue_free()
	await process_frame


# 通常開始・保存復帰・章からの再公開・復帰した灯台への出撃を通す。
func _play(scenario: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = scenario
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "通常のタイトルから渡し守を選ぶ"):
		return
	var story: Node = game._story_view
	story._advance()
	story._advance()
	if not _check(story.flow.current_id == "defend" and _press(story, "戦略地図へ"),
			"非公開を条件に迂回路の戦闘へ進む"):
		return

	var bridge := root.get_node("Bridge")
	var slot := 4100 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var saved: bool = bridge.save_game(slot)
	var loaded: bool = saved and bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(bridge.save_path(slot))
	if not _check(loaded, "灯台を隠した状態で戦略を保存し開き直す"):
		return
	game._after_load()
	var tower: Vector2 = game.base_pos("tower")
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	game.on_map_click(tower, MOUSE_BUTTON_LEFT)
	_check(game.selected_base == "port" and not _has_text(game.base_title, "北岬の灯台")
		and not game.core.is_base_visible("tower") and game.core.persons.toki.base == "tower",
		"非公開の灯台は地図で選べず、拠点欄にも出ない。トキは現地に残る")
	var capture := OS.get_environment("VAHREN_BASE_VISIBILITY_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "灯台が非公開の戦略画面を記録する")
	if not _check(_select_and_order(game, "mio") and "tower" not in game._targets() and "pass" in game._targets(),
			"非公開の灯台は出撃先に現れず、迂回路の柵へは出撃できる"):
		return
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃窓から迂回路の戦闘へ入る"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	while battle.sim.winner == -1 and battle.sim.tick < 100:
		battle._process(battle.sim.dt)
	if not _check(battle.sim.winner == 2, "戦闘が時間切れになり章へ結果を返せる"):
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
	if not _check(story != null and story.flow.current_id == "ready", "戦闘結果から灯台を再公開する場面へ戻る"):
		return
	story._advance()
	if not _check(story.flow.current_id == "end" and _press(story, "閉じる"), "再公開を条件に章を終える"):
		return
	game.on_map_click(game.base_pos("tower"), MOUSE_BUTTON_LEFT)
	_check(game.selected_base == "tower" and _has_text(game.base_title, "北岬の灯台")
		and game.core.bases.tower.owner == "coast" and game.core.persons.toki.base == "tower",
		"地図に灯台が戻り、同じ勢力と部隊が残る")
	game.on_map_click(game.base_pos("port"), MOUSE_BUTTON_LEFT)
	if not _check(_select_and_order(game, "reserve") and "tower" in game._targets(),
			"再公開した灯台は元の道から出撃できる"):
		return
	game.on_map_click(game.base_pos("tower"), MOUSE_BUTTON_LEFT)
	if _check(_press(game.dialog, "戦う（戦闘画面へ）"), "再公開した灯台への出撃を確定する"):
		await scene_changed
		battle = current_scene
		battle.set_process(false)
		_check(battle.scene_file_path.ends_with("/main.tscn") and battle.sim != null,
			"再公開した灯台との通常戦闘へ入れる")


# 港にいる部隊を戦略画面の一覧から選び、出撃開始のボタンを押す。
func _select_and_order(game: Node, person_id: String) -> bool:
	for index in game.person_list.item_count:
		if game.person_list.get_item_metadata(index) == person_id:
			game.person_list.select(index)
			game._refresh_formation_selection()
			return _press(game, "出撃")
	return false


# 表示中で押せるボタンの信号を、指定の表示文字で発火する。
func _press(parent: Node, label: String, prefix := false) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and (button.text == label or (prefix and button.text.begins_with(label))):
			button.pressed.emit()
			return true
	return false


# 拠点欄や章の下見に出た表示文字を探す。
func _has_text(parent: Node, label: String) -> bool:
	if (parent is Label or parent is Button or parent is RichTextLabel) and label in parent.text:
		return true
	for child: Node in parent.find_children("*", "", true, false):
		if (child is Label or child is Button or child is RichTextLabel) and label in child.text:
			return true
	return false


# 検査結果を集計して操作の名前を出す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
