# 新しい作品を画面から作り、二つの勢力と本拠地を保存して試遊する。
extends SceneTree

const DEFAULT := "res://data/strategy/scenario.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "user://strategy-new-project-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	await _author(ProjectSettings.globalize_path(folder))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	root.get_node("Bridge").core = null
	print("新しい戦略作品と勢力　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _author(folder: String) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	var checksum := FileAccess.get_sha256(DEFAULT)
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから戦略地図を作る"):
		return
	var editor: Control = game.get_child(game.get_child_count() - 1)
	var starting_factions: int = editor.doc.data.factions.size()
	_check(starting_factions > 0, "従来のひな形を開く入口を維持")
	editor.mark_dirty()
	if not _check(_press(editor, "新規"), "新規の操作がある"):
		return
	var warning := _latest(editor, "ConfirmationDialog") as ConfirmationDialog
	if not _check(warning != null, "未保存の変更があると新規作成の前に確認する"):
		return
	warning.canceled.emit()
	await process_frame
	_check(editor.doc.data.factions.size() == starting_factions, "キャンセルで開いていた作品が残る")
	_press(editor, "新規")
	warning = _latest(editor, "ConfirmationDialog") as ConfirmationDialog
	warning.get_ok_button().pressed.emit()
	await process_frame
	if not _check(preload("res://tests/strategy_menu_test_input.gd").start_blank_world(editor), "新規の背景に白紙を選べる"):
		return
	await process_frame
	_check(editor.doc.data.bases.is_empty() and editor.doc.data.factions.is_empty()
		and editor.doc.data.persons.is_empty() and editor.doc.data.roads.is_empty(),
		"新規にはひな形の拠点・勢力・人材・道を持ち込まない")
	_press(editor, "試遊")
	_check(is_instance_valid(editor) and game._workshop_scenario.is_empty(), "拠点と勢力がない作品は試遊を始めない")
	var blank_path := folder.path_join("draft.json")
	_press(editor, "名前を付けて保存…")
	var draft_file := _latest(editor, "FileDialog") as FileDialog
	draft_file.file_selected.emit(blank_path)
	await process_frame
	_press(editor, "開く…")
	draft_file = _latest(editor, "FileDialog") as FileDialog
	draft_file.file_selected.emit(blank_path)
	await process_frame
	_check(editor.doc.data.factions.is_empty() and FileAccess.file_exists(blank_path), "空の下書きも保存して開き直せる")

	_press(editor, "イベントを作る")
	var event_editor := editor.get_child(editor.get_child_count() - 1)
	_press(event_editor, "イベントを足す")
	_pick(event_editor._new_kind, "戦闘")
	_press(event_editor, "場面を足す")
	_check(event_editor._status.text.contains("先に出撃先の拠点") and editor.doc.data.events[0].nodes.size() == 2,
		"空の作品で出撃先がなければ、必要な操作を案内して場面を増やさない")
	_press(event_editor, "地図に戻る")
	await process_frame

	if not _check(_press(editor, "勢力…"), "勢力を編集する画面がある"):
		return
	var faction_editor := _latest(editor, "AcceptDialog")
	_press(faction_editor, "勢力を足す")
	_set_text(faction_editor, "StrategyFactionName", "東の商会")
	_press(faction_editor, "勢力を足す")
	_set_text(faction_editor, "StrategyFactionName", "西の騎士団")
	_check(editor.doc.data.factions.size() == 2 and editor.doc.data.factions[0].id != editor.doc.data.factions[1].id,
		"重複しない二つの勢力を名前つきで作る")
	var east: String = editor.doc.data.factions[0].id
	var west: String = editor.doc.data.factions[1].id
	faction_editor.confirmed.emit()
	await process_frame

	_press(editor, "拠点を足す")
	editor.map_pressed("", Vector2(800, 420))
	var east_home: String = editor.selected
	_pick(editor.find_child("StrategyBaseOwner", true, false), "東の商会")
	editor.map_pressed("", Vector2(450, 420))
	var west_home: String = editor.selected
	_pick(editor.find_child("StrategyBaseOwner", true, false), "西の騎士団")
	_check(editor.doc.get_base(east_home).owner == east and editor.doc.get_base(west_home).owner == west,
		"新しい拠点の持ち主に、作った勢力を指定できる")
	_press(editor, "選ぶ・動かす")
	editor.map_pressed("", Vector2(50, 50))
	_press(editor, "道を引く")
	editor.map_pressed(east_home, Vector2(800, 420))
	editor.map_pressed(west_home, Vector2(450, 420))
	_check(editor.doc.data.roads.size() == 1, "新しい拠点どうしを道で結ぶ")

	_press(editor, "勢力…")
	faction_editor = _latest(editor, "AcceptDialog")
	var picker := faction_editor.find_child("StrategyFactionList", true, false) as ItemList
	var capital := faction_editor.find_child("StrategyFactionCapital", true, false) as OptionButton
	_pick_listed(picker, "東の商会")
	_check(capital.item_count == 2 and _pick_value(capital, east_home), "東の本拠地は東の拠点から選べる")
	_pick_listed(picker, "西の騎士団")
	_check(capital.item_count == 2 and _pick_value(capital, west_home), "西の本拠地は西の拠点から選べる")
	_press(faction_editor, "削除…")
	warning = _latest(faction_editor, "ConfirmationDialog") as ConfirmationDialog
	warning.confirmed.emit()
	await process_frame
	_check(editor.doc.data.factions.size() == 2, "拠点を持っている勢力を削除しない")
	faction_editor.confirmed.emit()
	await process_frame

	_pick(editor.find_child("StrategyBaseOwner", true, false), "東の商会")
	_check(editor.doc.data.factions[1].capital.is_empty() and editor.doc.get_base(west_home).owner == east,
		"本拠地の持ち主を変えると前の勢力の本拠地が外れる")
	_pick(editor.find_child("StrategyBaseOwner", true, false), "西の騎士団")
	_press(editor, "勢力…")
	faction_editor = _latest(editor, "AcceptDialog")
	picker = faction_editor.find_child("StrategyFactionList", true, false)
	capital = faction_editor.find_child("StrategyFactionCapital", true, false)
	_pick_listed(picker, "西の騎士団")
	_check(_pick_value(capital, west_home), "持ち主を戻して本拠地を指定し直せる")
	faction_editor.confirmed.emit()
	await process_frame

	var save_path := folder.path_join("strategy.json")
	_press(editor, "名前を付けて保存…")
	var file := _latest(editor, "FileDialog") as FileDialog
	file.file_selected.emit(save_path)
	await process_frame
	_press(editor, "開く…")
	file = _latest(editor, "FileDialog") as FileDialog
	file.file_selected.emit(save_path)
	await process_frame
	_check(editor.doc.data.factions[0].capital == east_home and editor.doc.data.factions[1].capital == west_home
		and editor.doc.get_base(east_home).owner == east and editor.doc.get_base(west_home).owner == west,
		"両勢力の本拠地と持ち主を保存し、開き直せる")
	_press(editor, "試遊")
	_check(_has_button(game.dialog, "東の商会　（", true) and _has_button(game.dialog, "西の騎士団　（", true),
		"作品を試遊するとタイトルの勢力選択に両方が並ぶ")
	var east_button := _find_button(game.dialog, "東の商会　（", true)
	if east_button != null:
		east_button.pressed.emit()
	_check(game.core != null and game.core.player_faction() == east and game.selected_base == east_home,
		"新しい勢力を選ぶと指定した本拠地を開く")
	_check(FileAccess.get_sha256(DEFAULT) == checksum, "元の見本のデータを変えない")


func _latest(parent: Node, kind: String) -> Node:
	for i in range(parent.get_child_count() - 1, -1, -1):
		var child := parent.get_child(i)
		if child.is_class(kind):
			return child
	return null


func _set_text(parent: Node, id: String, value: String) -> void:
	var field := parent.find_child(id, true, false) as LineEdit
	field.text = value
	field.text_changed.emit(value)


func _pick(button: OptionButton, value: String) -> void:
	for i in button.item_count:
		if button.get_item_text(i) == value:
			button.select(i)
			button.item_selected.emit(i)
			return


# 勢力の一覧（ItemList）から名前で選ぶ。
func _pick_listed(list: ItemList, value: String) -> void:
	for i in list.item_count:
		if list.get_item_text(i) == value:
			list.select(i)
			list.item_selected.emit(i)
			return


func _pick_value(button: OptionButton, value: String) -> bool:
	for i in button.item_count:
		if button.get_item_metadata(i) == value:
			button.select(i)
			button.item_selected.emit(i)
			return true
	return false


func _find_button(parent: Node, title: String, prefix: bool) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if not button.disabled and (button.text == title or (prefix and button.text.begins_with(title))):
			return button
	return null


func _has_button(parent: Node, title: String, prefix: bool) -> bool:
	return _find_button(parent, title, prefix) != null


func _press(parent: Node, title: String) -> bool:
	var button := _find_button(parent, title, false)
	if button == null:
		return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)
	button.pressed.emit()
	return true


func _check(ok: bool, caption: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + caption)
	return ok
