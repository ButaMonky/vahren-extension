# 兵種と配属の絞り込みで、編集中のIDや保存データが入れ替わらないことを確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var person: Dictionary = scenario.persons[0]
	var base: Dictionary = Loader.load_json("res://data/units.json").soldier
	scenario.unit_defs = {}
	for i in 40:
		var unit := base.duplicate(true)
		unit.name = "並び %02d" % (39 - i)
		scenario.unit_defs["search_%02d" % i] = unit
		var copy := person.duplicate(true)
		copy.id = "roster_%02d" % i
		copy.name = "渡し場 %02d" % (39 - i)
		scenario.persons.append(copy)
	scenario.unit_defs.search_01.name = "同じ名"
	scenario.unit_defs.search_28.name = "同じ名"
	var editor := Editor.new()
	editor.initial_data = scenario
	root.add_child(editor)
	current_scene = editor
	editor._open_unit_roster("roster_08")
	var window := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	scenario = editor.doc.data
	await process_frame

	var unit_search := window.find_child("UnitRosterSearch", true, false) as LineEdit
	var person_search := window.find_child("RosterPersonSearch", true, false) as LineEdit
	var scope := window.find_child("UnitRosterScope", true, false) as OptionButton
	var sort := window.find_child("RosterSortNames", true, false) as CheckButton
	if not _check(unit_search != null and person_search != null and scope != null and sort != null, "二つの検索欄と絞り込み、並べ替えがある"):
		await _finish(window)
		return
	var kinds: ItemList = window.find_child("UnitRosterKind", true, false)
	var people: OptionButton = window.find_child("RosterPerson", true, false)
	var duplicate: Button = window.find_child("UnitRosterDuplicate", true, false)
	var remove: Button = window.find_child("UnitRosterDelete", true, false)
	var leader: OptionButton = window.find_child("RosterLeader", true, false)
	var before := scenario.duplicate(true)
	_check(_selected(people) == "roster_08", "人材を指定した入口から同じ人材を開く")
	_search(person_search, "該当しない人材")
	_search(person_search, "")
	_check(_selected(people) == "roster_08", "指定して開いた人材も検索解除で戻る")
	_pick(people, String(scenario.persons[0].id))
	_search(unit_search, "同じ名")
	_check(_ids(kinds) == ["search_01", "search_28"] and kinds.get_item_text(0).contains("search_01")
		and kinds.get_item_text(1).contains("search_28"), "同名2件をIDで見分ける")
	_check(kinds.get_selected_items().is_empty() and duplicate.disabled and remove.disabled, "隠れた兵種を別の兵種に切り替えない")
	_pick(kinds, "search_28")
	_search(unit_search, "なし_000")
	_check(kinds.item_count == 0 and kinds.get_selected_items().is_empty() and duplicate.disabled, "該当0件は操作を止める")
	_search(unit_search, "SEARCH_28")
	_check(_selected(kinds) == "search_28", "大文字のID検索で元の選択に戻る")
	_search(unit_search, "")
	_select(scope, 1)
	_check(kinds.item_count == 40 and _selected(kinds) == "search_28" and not "soldier" in _ids(kinds), "作品の兵種だけに絞る")
	_select(scope, 2)
	_check("soldier" in _ids(kinds) and not "search_28" in _ids(kinds), "内蔵の兵種だけに絞る")
	var registration := _ids(people)
	_search(person_search, "渡し場")
	_check(people.item_count == 40 and people.selected < 0 and leader.disabled, "選んでいた人材が隠れたら配属を止める")
	_pick(people, "roster_08")
	sort.button_pressed = true
	_check(_ids(people)[0] == "roster_39" and _selected(people) == "roster_08", "名前順で並べても人材IDを保つ")
	sort.button_pressed = false
	_search(person_search, "")
	_check(_ids(people) == registration and _selected(people) == "roster_08", "登録順に戻しても人材IDを保つ")
	_check(scenario == before, "検索と並べ替えは作品や配属を変えない")

	_search(unit_search, "soldier")
	_pick(kinds, "soldier")
	duplicate.pressed.emit()
	var created := _selected(kinds)
	_check(created == "custom_1" and scenario.unit_defs.has(created), "絞り込み中の複製がすぐに編集できる")
	var field := window.find_child("UnitName", true, false) as LineEdit
	_search(field, "新しい渡し守")
	_check(_selected(kinds) == created, "複製後に改名しても同じ兵種を編集できる")
	_pick(leader, created)
	_check(scenario.persons[before.persons.size() - 40 + 8].leader == created
		and scenario.persons[0].leader == before.persons[0].leader, "選んだ人材だけに複製を配属できる")
	var path := "user://roster-search-%d.json" % Time.get_ticks_usec()
	var source := Document.new()
	source.data = scenario
	var reread := Document.new()
	var saved := source.save(path) == OK and reread.open(path) == OK
	_check(saved and reread.data.unit_defs[created].name == "新しい渡し守"
		and reread.data.persons[before.persons.size() - 40 + 8].leader == created, "検索画面を使って作った兵種と配属を再読込できる")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	var capture := OS.get_environment("VAHREN_ROSTER_SEARCH_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		_search(person_search, "渡し場")
		await RenderingServer.frame_post_draw
		var button_bottom := window.get_ok_button().get_global_rect().end.y
		_check(button_bottom <= window.size.y and window.position.y + button_bottom <= root.size.y,
			"1920×1080で閉じるボタンまで収まる")
		_check(root.get_texture().get_image().save_png(capture) == OK, "確認した画面を記録する")
	await _finish(window)


func _search(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func _ids(picker: Control) -> Array:
	var ids := []
	for i in picker.item_count:
		ids.append(picker.get_item_metadata(i))
	return ids


func _selected(picker: Control) -> String:
	var selected: int = picker.get_selected_items()[0] if picker is ItemList and not picker.get_selected_items().is_empty() \
		else picker.selected if picker is OptionButton else -1
	return String(picker.get_item_metadata(selected)) if selected >= 0 else ""


func _select(picker: Control, index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)


func _pick(picker: Control, id: String) -> void:
	var index := _ids(picker).find(id)
	if index >= 0:
		_select(picker, index)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG " + label)
	return ok


func _finish(window: Window) -> void:
	window.queue_free()
	await process_frame
	print("兵種と配属の検索　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
