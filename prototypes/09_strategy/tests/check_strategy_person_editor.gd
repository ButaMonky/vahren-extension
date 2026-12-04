# 空の作品から人材を作り、保存後の初期配置・登用・戦闘への引き継ぎを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const PROJECT := "res://data/strategy/city_workshop.json"
const FIXTURE_ID := "mist_guide"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	_check(_press(editor, "新規") and editor.doc.data.persons.is_empty(), "新規の作品から始める")
	if not _check(_press(editor, "人材…"), "戦略地図から人材を作る画面へ入る"):
		_finish()
		return
	var dialog := _latest(editor) as AcceptDialog
	var add := _find(dialog, "StrategyPersonAdd") as Button
	_check(add.disabled and editor.doc.data.persons.is_empty(), "配置拠点がない間は人材を追加できない")
	dialog.confirmed.emit()
	await process_frame

	var east: Dictionary = editor.doc.data.factions[editor.doc.add_faction()]
	east.name = "東の旅団"
	var west: Dictionary = editor.doc.data.factions[editor.doc.add_faction()]
	west.name = "西の旅団"
	var east_home: String = editor.doc.add_base("東の村", Vector2(720, 400), "town", east.id)
	var west_home: String = editor.doc.add_base("西の村", Vector2(490, 400), "town", west.id)
	east.capital = east_home
	west.capital = west_home
	editor.doc.set_road(east_home, west_home, true)
	_press(editor, "人材…")
	dialog = _latest(editor) as AcceptDialog
	add = _find(dialog, "StrategyPersonAdd") as Button
	var apply_button := _find(dialog, "StrategyPersonApply") as Button
	add.pressed.emit()
	var id := _find(dialog, "StrategyPersonId") as LineEdit
	var name_field := _find(dialog, "StrategyPersonName") as LineEdit
	var faction_picker := _find(dialog, "StrategyPersonFaction") as OptionButton
	var base_picker := _find(dialog, "StrategyPersonBase") as OptionButton
	var troops := _find(dialog, "StrategyPersonTroops") as SpinBox
	var cost := _find(dialog, "StrategyPersonCost") as SpinBox
	_check(id.editable and not id.text.is_empty() and id.text.begins_with("person_")
		and id.text != FIXTURE_ID and apply_button.disabled and editor.doc.data.persons.is_empty(),
		"重ならないIDから下書きを始め、配置が決まるまでは追加しない")
	_text(id, FIXTURE_ID)
	_text(name_field, "霧の案内人")
	var owned := _pick(faction_picker, east.id)
	_check(owned and not _contains(base_picker, west_home) and not cost.is_visible_in_tree(),
		"所属勢力の拠点だけ候補に出し、登用費は在野でだけ出す")
	_pick(base_picker, east_home)
	_pick(faction_picker, west.id)
	_check(_selected(base_picker).is_empty() and apply_button.disabled and not _contains(base_picker, east_home),
		"所属を変えて拠点が合わないときは選び直す")
	_pick(faction_picker, east.id)
	_pick(base_picker, east_home)
	_text(name_field, "  ")
	_check(apply_button.disabled, "空の名前は受け付けない")
	_text(name_field, "霧の案内人")
	troops.value = 4
	_check(not apply_button.disabled, "名前・所属・配置を決めると追加できる")
	apply_button.pressed.emit()
	var mine: Dictionary = editor.doc.data.persons[0]
	_check(mine.id == FIXTURE_ID and mine.name == "霧の案内人" and mine.faction == east.id
		and mine.base == east_home and mine.troops == 4 and mine.leader == "soldier" and mine.troop == "soldier"
		and not id.editable, "IDを固定し、指定した拠点・初期兵数と既定の兵種を保存する")
	mine.skills = ["command"]
	var people := _find(dialog, "StrategyPersonList") as ItemList
	people.item_selected.emit(0)
	_text(name_field, "霧の案内役")
	apply_button.pressed.emit()
	_check(mine.name == "霧の案内役" and mine.id == FIXTURE_ID and mine.skills == ["command"],
		"既存の人材の表示名を変えても、参照用のIDと既存の技能を保つ")

	add.pressed.emit()
	_text(id, FIXTURE_ID)
	_text(name_field, "旅の修理工")
	_pick(faction_picker, "")
	_pick(base_picker, east_home)
	cost.value = 75
	_check(cost.is_visible_in_tree() and _contains(base_picker, west_home) and apply_button.disabled,
		"在野は全拠点に配置できるが、重複IDのままでは追加できない")
	_text(id, "river_crafter")
	apply_button.pressed.emit()
	var neutral: Dictionary = editor.doc.data.persons[1]
	_check(neutral.faction.is_empty() and neutral.cost == 75 and neutral.base == east_home,
		"在野として登用費を持つ人材を追加する")
	var capture := OS.get_environment("VAHREN_PERSON_AUTHORING_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		dialog.get_texture().get_image().save_png(capture)
	_text(name_field, "未適用の名前")
	dialog.canceled.emit()
	await process_frame
	_check(neutral.name == "旅の修理工", "適用せず閉じた入力は反映しない")

	var path := "user://person-authoring-%d.json" % Time.get_ticks_usec()
	editor._save(path)
	var restored := Editor.Document.new()
	var saved := restored.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(saved and restored.data.persons.size() == 2, "作品を保存して新しい人材を開き直す"):
		var core = Data.make_core(restored.data)
		core.new_game(413)
		_check(core.persons_in(east_home, east.id)[0].id == FIXTURE_ID
			and core.persons_in(east_home, "")[0].id == neutral.id,
			"戦略の開始時に二人とも指定した拠点に配置される")
		var money: int = core.faction(east.id).money
		_check(core.recruit(neutral.id, east.id).is_empty()
			and core.persons[neutral.id].faction == east.id and core.faction(east.id).money == money - 75,
			"通常の登用命令で指定した75金を払い、在野の人材が加わる")
		var stage := Battle.build_stage(core, {"from": east_home, "to": west_home, "seed": 4,
			"attackers": [FIXTURE_ID], "defenders": []}, "attack")
		_check(stage.squads[0].leader == "soldier" and stage.squads[0].troops == [{"type": "soldier", "count": 4}],
			"通常の出撃設定に隊長と初期兵数が届く")
	_check(restored.open(PROJECT) == OK and restored.data.persons[0].troops == 14,
		"従来の作品に書かれた補充上限を超える初期兵数もそのまま開く")
	_finish()


func _latest(parent: Node) -> Node:
	return parent.get_child(parent.get_child_count() - 1)


func _find(parent: Node, node_name: String) -> Node:
	return parent.find_child(node_name, true, false)


func _contains(picker: OptionButton, value: String) -> bool:
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value and not picker.is_item_disabled(i):
			return true
	return false


func _pick(picker: OptionButton, value: String) -> bool:
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value and not picker.is_item_disabled(i):
			picker.select(i)
			picker.item_selected.emit(i)
			return true
	return false


func _selected(picker: OptionButton) -> String:
	return String(picker.get_selected_metadata()) if picker.selected >= 0 else ""


func _text(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func _press(parent: Node, title: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == title:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(ok: bool, title: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + title)
	return ok


func _finish() -> void:
	print("戦略の人材制作　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
