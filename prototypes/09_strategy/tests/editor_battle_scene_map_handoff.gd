# 章の戦闘場面から出撃先の戦場を設定し、同じ場面へ戻る。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const FIRST_BASE := "workshop_west"
const TARGET_BASE := "workshop_east"
const BATTLE_MAP := "res://data/maps/st_castle.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var map := MapEditor.new()
	map.initial_data = _sample()
	root.add_child(map)
	await process_frame
	await _navigate(map)
	map.queue_free()
	await process_frame
	print("戦闘場面と戦場設定　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 表示名が同じ拠点を二つ用意し、別の章と場面からも見分けられるようにする。
func _sample() -> Dictionary:
	var sample: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	for base: Dictionary in sample.bases:
		if base.id in [FIRST_BASE, TARGET_BASE]:
			base.name = "渡し場"
	sample["events"] = [
		{"id": "first_chapter", "name": "前の章", "start": "field", "nodes": [
			{"id": "field", "title": "野戦", "kind": "battle", "base": FIRST_BASE, "win": "ending", "lose": "ending"},
			{"id": "ending", "kind": "end", "text": "前の章の結末"},
		]},
		{"id": "second_chapter", "name": "次の章", "start": "arrival", "nodes": [
			{"id": "arrival", "kind": "dialogue", "text": "渡し場へ向かう。", "next": "battle"},
			{"id": "battle", "title": "渡し場の戦い", "kind": "battle", "base": "missing", "win": "ending", "lose": "ending"},
			{"id": "ending", "kind": "end", "text": "次の章の結末"},
		]},
	]
	sample["intro_events"] = {"blue": "first_chapter"}
	return sample


# 制作メニューから章を開き、実際のファイル選択と戻る操作を行う。
func _navigate(map: Control) -> void:
	_menu(map, "StrategyEventMenu", "イベントを作る")
	await process_frame
	var events := map.get_child(-1) as EventEditor
	_check(events != null, "イベントの制作メニューから開く")
	events._events.select(1)
	events._events.item_selected.emit(1)
	events._nodes.select(1)
	events._nodes.item_selected.emit(1)
	var jump := events.find_child("BattleMapSettings", true, false) as Button
	if not _check(jump != null and jump.disabled, "出撃先が見つからない間は戦場設定へ移れない"):
		return
	var target := events.find_child("BattleBase", true, false) as OptionButton
	for index in target.item_count:
		if TARGET_BASE in target.get_item_text(index):
			target.select(index)
			target.item_selected.emit(index)
			break
	if not _check(not jump.disabled and events._node().base == TARGET_BASE,
			"同名の拠点をIDで見分け、東の渡し場へ移れる"):
		return
	var objective := events.find_child("BattleObjective", true, false) as LineEdit
	objective.text = "渡し場の守備隊を破る"
	objective.text_changed.emit(objective.text)
	await _capture("battle-map-scene.png")
	var saved_scene := JSON.stringify(events._node())
	var old_base: Dictionary = map.doc.get_base(FIRST_BASE).duplicate(true)
	jump.pressed.emit()
	await process_frame
	await process_frame
	var picker := map.find_child("StrategyBaseMapPicker", true, false) as Button
	var back := map.find_child("StrategyReturnToBattleScene", true, false) as Button
	if not _check(not events.visible and map.selected == TARGET_BASE and picker != null and picker.has_focus()
			and back != null and back.is_visible_in_tree(), "選んだ拠点の戦場の設定欄に移り、戻る操作を出す"):
		return
	await _capture("battle-map-settings.png")
	picker.pressed.emit()
	await process_frame
	var chooser: FileDialog
	for dialog: FileDialog in map.find_children("*", "FileDialog", true, false):
		if dialog.visible:
			chooser = dialog
	if not _check(chooser != null, "既存のゲーム用地図のファイル選択を開く"):
		return
	chooser.file_selected.emit(ProjectSettings.globalize_path(BATTLE_MAP))
	await process_frame
	_check(map.doc.get_base(TARGET_BASE).maps.default == BATTLE_MAP and map.doc.get_base(FIRST_BASE) == old_base,
		"東の渡し場の既定戦場だけを変更する")
	for line: LineEdit in map._inspector.find_children("*", "LineEdit", true, false):
		if line.text == "渡し場":
			line.text = "東の渡し場"
			line.text_changed.emit(line.text)
			break
	map.map_pressed(FIRST_BASE, Vector2.ZERO)
	_check(back.is_visible_in_tree(), "地図側で別の拠点を見ても戻る操作を保つ")
	back.pressed.emit()
	await process_frame
	await process_frame
	target = events.find_child("BattleBase", true, false) as OptionButton
	jump = events.find_child("BattleMapSettings", true, false) as Button
	_check(events.visible and events._event().id == "second_chapter" and events._node().id == "battle"
		and JSON.stringify(events._node()) == saved_scene and target.has_focus() and not back.visible,
		"編集中の目標を保ち、同じ章・場面・出撃先の欄へ戻る")
	_check(target.get_item_text(target.selected) == "東の渡し場", "地図で拠点名を変えても同じIDに戻り、新しい表示名を読む")
	jump.pressed.emit()
	await process_frame
	_menu(map, "StrategyEventMenu", "イベントを作る")
	await process_frame
	_check(events.visible and map.get_child(-1) == events and events._node().id == "battle",
		"地図のイベントメニューを開き直しても同じ場面に戻る")
	jump = events.find_child("BattleMapSettings", true, false) as Button
	jump.pressed.emit()
	await process_frame
	map._begin_new()
	await process_frame
	_check(not is_instance_valid(events) and not back.visible and map.doc.data.events.is_empty(),
		"新しい作品に切り替えた後は前の作品の戦闘場面に戻らない")


func _menu(map: Node, name: String, label: String) -> void:
	var button := map.find_child(name, true, false) as MenuButton
	var popup := button.get_popup()
	for index in popup.item_count:
		if popup.get_item_text(index) == label:
			popup.id_pressed.emit(popup.get_item_id(index))
			return


func _capture(name: String) -> void:
	var dir := OS.get_environment("VAHREN_BATTLE_MAP_HANDOFF_CAPTURE")
	if dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(dir.path_join(name)) == OK, "1920×1080の画面を保存")


func _check(ok: bool, detail: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", detail)
	return ok
