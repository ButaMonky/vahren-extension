# 人材一覧の複合条件、並べ替え、部隊を選ぶ往復を通常の戦略画面で確認する。
extends SceneTree

const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const PERSON := "p01"
const RIVAL := "p_roster_east"
const SAME_NAME := "渡しの案内役"
var _passed := 0
var _failed := 0
var _size := Vector2i(1920, 1080)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "1366x768":
		_size = Vector2i(1366, 768)
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = _size
	var bridge := root.get_node("Bridge")
	bridge.settings["auto_battle_default"] = false
	var core = Strategy.make_core()
	core.new_game(644)
	core.turn_index = core.turn_order.find(core.player_faction())
	_setup_people(core)
	bridge.core = core
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	await _exercise(game)
	bridge.core = null
	print("戦略の人材検索　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 同名の二人と多数の人材を用意し、大きな一覧から既存の出撃経路に入る。
func _setup_people(core) -> void:
	var original: Dictionary = core.persons[PERSON]
	original.merge({"name": SAME_NAME, "level": 2, "troops": 7, "acted": false}, true)
	var rival := original.duplicate(true)
	rival.merge({"id": RIVAL, "faction": "red", "base": "b04", "leader": "archer",
		"troop": "archer", "level": 7, "acted": true}, true)
	core.persons[RIVAL] = rival
	core.person_order.append(RIVAL)
	for index in 205:
		var copy := rival.duplicate(true)
		copy.id = "roster_extra_%03d" % index
		copy.name = "控えの人材 %03d" % index
		core.persons[copy.id] = copy
		core.person_order.append(copy.id)


func _exercise(game: Control) -> void:
	game.buttons.roster.pressed.emit()
	await process_frame
	await process_frame
	var modal: Control = game.dialog
	var search := modal.find_child("RosterSearch", true, false) as LineEdit
	var faction := modal.find_child("RosterFaction", true, false) as OptionButton
	var unit := modal.find_child("RosterUnit", true, false) as OptionButton
	var level := modal.find_child("RosterMinLevel", true, false) as SpinBox
	var status := modal.find_child("RosterStatus", true, false) as OptionButton
	var tree := modal.find_child("RosterTable", true, false) as Tree
	if not _check(search != null and faction != null and unit != null and level != null and status != null,
			"通常の人材一覧に検索と四つの条件がある"):
		return
	_pick(faction, "all")
	_check(_ids(tree).size() > 205, "多数の人材を含む全体一覧を開く")
	_query(search, SAME_NAME)
	_check(_ids(tree).size() == 2 and _item(tree, PERSON).get_text(8) == PERSON
		and _item(tree, RIVAL).get_text(8) == RIVAL
		and _item(tree, PERSON).get_icon(0) != _item(tree, RIVAL).get_icon(0), "同名の二人をIDとチップで見分ける")
	_item(tree, PERSON).select(0)
	tree.item_selected.emit()
	tree.column_title_clicked.emit(3, MOUSE_BUTTON_LEFT)
	tree.column_title_clicked.emit(3, MOUSE_BUTTON_LEFT)
	_check(game.dialog == modal and _ids(tree) == [RIVAL, PERSON]
		and tree.get_selected().get_metadata(0) == PERSON, "レベル降順と選択中の人材IDを保つ")
	await process_frame
	var filters := modal.find_child("RosterFilters", true, false) as Control
	_check(filters.size.y <= 50.0, "絞り込み欄とそのラベルは一行に収まる")
	await _capture("roster")
	_pick(status, "acted")
	_check(_ids(tree) == [RIVAL] and tree.get_selected() == null, "行動済みで絞り、見えない人材を誤選択しない")
	_pick(status, "all")
	_check(tree.get_selected() != null and tree.get_selected().get_metadata(0) == PERSON, "条件を戻すと元のIDを再選択する")
	_pick(unit, "archer")
	level.value = 5
	_check(_ids(tree) == [RIVAL], "兵種と最低レベルと名前の条件を併用する")
	_pick(faction, "faction:blue")
	_check(_ids(tree).is_empty(), "別の勢力も同時に指定すると一致しない行を除く")
	_pick(unit, "soldier")
	level.value = 2
	_pick(status, "ready")
	_query(search, PERSON)
	_check(_ids(tree) == [PERSON] and tree.get_selected().get_metadata(0) == PERSON
		and tree.get_column_title(3).contains("▼"), "ID検索と条件を変えても並べ替えと選択を保持する")
	var close := _button(modal, "閉じる [Esc]")
	_check(close != null and root.get_visible_rect().encloses(modal.get_global_rect())
		and root.get_visible_rect().encloses(close.get_global_rect()), "画面内で一覧を閉じられる")
	tree.item_activated.emit()
	if not _check(game.dialog == null and game._selected_ids() == [PERSON] and not game.buttons.attack.disabled,
			"一覧の人材を選んで通常の出撃へ進む"):
		return
	game.buttons.attack.pressed.emit()
	game.on_map_click(game.base_pos("b15"), MOUSE_BUTTON_LEFT)
	await process_frame
	await process_frame
	var abort := _button(game.dialog, "やめる")
	if not _check(abort != null and root.get_visible_rect().encloses(game.dialog.get_global_rect()),
			"通常の出撃確認が画面内に収まる"):
		return
	await _capture("sortie")
	abort.pressed.emit()
	game.buttons.roster.pressed.emit()
	await process_frame
	var returned := game.dialog.find_child("RosterTable", true, false) as Tree
	var returned_search := game.dialog.find_child("RosterSearch", true, false) as LineEdit
	_check(returned_search.text == PERSON and _ids(returned) == [PERSON]
		and returned.get_selected().get_metadata(0) == PERSON and returned.get_column_title(3).contains("▼"),
		"出撃確認から戻っても検索・絞り込み・並べ替え・選択を復元する")
	await _return_from_battle(game, returned)


# 戦闘画面を一度開き、実際の撤退と人材の行動済みの更新を通す。
func _return_from_battle(game: Control, tree: Tree) -> void:
	tree.item_activated.emit()
	game.buttons.attack.pressed.emit()
	game.on_map_click(game.base_pos("b15"), MOUSE_BUTTON_LEFT)
	var fight := _button(game.dialog, "戦う（戦闘画面へ）")
	if not _check(fight != null, "一覧で選んだ人材が通常の戦闘画面に進める"):
		return
	fight.pressed.emit()
	await scene_changed
	var battle := current_scene
	battle.paused = true
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		root.push_input(key, true)
	await scene_changed
	game = current_scene
	game.set_process(false)
	var close := _button(game.dialog, "閉じる [Esc]")
	if not _check(close != null and game.core.persons[PERSON].acted, "通常の撤退で人材が行動済みになる"):
		return
	close.pressed.emit()
	game.buttons.roster.pressed.emit()
	await process_frame
	var roster: Control = game.dialog
	var returned := roster.find_child("RosterTable", true, false) as Tree
	var search := roster.find_child("RosterSearch", true, false) as LineEdit
	_check(search.text == PERSON and _ids(returned).is_empty() and returned.get_column_title(3).contains("▼"),
		"戦闘から戻ると条件を保ち、行動済みの人材を行動前の一覧から外す")
	var status := roster.find_child("RosterStatus", true, false) as OptionButton
	_pick(status, "acted")
	_check(_ids(returned) == [PERSON] and returned.get_selected() != null and returned.get_selected().get_metadata(0) == PERSON,
		"行動済みを選ぶと、更新された人材を同じIDで再選択する")


func _item(tree: Tree, id: String) -> TreeItem:
	for child: TreeItem in tree.get_root().get_children():
		if child.get_metadata(0) == id:
			return child
	return null


func _ids(tree: Tree) -> Array:
	return tree.get_root().get_children().map(func(item: TreeItem): return item.get_metadata(0))


func _pick(picker: OptionButton, id: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			picker.item_selected.emit(index)
			return


func _query(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func _button(parent: Node, caption: String) -> Button:
	if parent != null:
		for candidate: Button in parent.find_children("*", "Button", true, false):
			if candidate.text == caption:
				return candidate
	return null


func _capture(scene: String) -> void:
	var dir := OS.get_environment("VAHREN_ROSTER_FILTER_CAPTURE")
	if dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var name := "roster-filter-%s-%dx%d.png" % [scene, _size.x, _size.y]
	_check(image.get_size() == _size and image.save_png(dir.path_join(name)) == OK, "実際の画面を指定した大きさで記録する")


func _check(ok: bool, detail: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", detail)
	return ok
