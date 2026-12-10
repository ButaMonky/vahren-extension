# 兵種を作り、人材に別々に配属・解除できることを制作画面の操作で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Rig := "res://library/共通/motions/workshop_spearman/motion.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	if not _check(_press_label(editor, "兵種と配属…"), "戦略地図から兵種と配属を開く"):
		_finish()
		return
	var window := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var kinds := window.find_child("UnitRosterKind", true, false) as ItemList
	var duplicate := window.find_child("UnitRosterDuplicate", true, false) as Button
	var remove := window.find_child("UnitRosterDelete", true, false) as Button
	if not _check(kinds != null and duplicate != null and remove != null and _pick(kinds, "soldier"),
			"内蔵の歩兵を名前付きの一覧から選ぶ"):
		_finish()
		return
	var original_hp: float = Loader.load_json("res://data/units.json").soldier.hp
	var stock_fields := window.find_child("UnitHp", true, false) as SpinBox
	_check(remove.disabled and stock_fields != null and not stock_fields.editable,
		"内蔵の兵種を書き換えない")
	if stock_fields != null:
		stock_fields.value = original_hp + 10
	duplicate.pressed.emit()
	var id: String = kinds.get_item_metadata(kinds.get_selected_items()[0])
	var definitions: Dictionary = editor.doc.data.get("unit_defs", {})
	if not _check(id == "custom_1" and definitions.has(id), "複製して作品専用の兵種IDを作る"):
		_finish()
		return
	var unit: Dictionary = definitions[id]
	_check(unit.hp == original_hp and unit.chip == Loader.load_json("res://data/units.json").soldier.chip,
		"複製は元の能力と絵から始める")
	var unit_name := window.find_child("UnitName", true, false) as LineEdit
	var hp := window.find_child("UnitHp", true, false) as SpinBox
	var attack := window.find_child("UnitAttack", true, false) as SpinBox
	var move := window.find_child("UnitMove", true, false) as OptionButton
	var ranged := window.find_child("UnitRanged", true, false) as BaseButton
	if not _check(unit_name != null and hp != null and attack != null and move != null and ranged != null,
			"名前・能力・動き方の編集欄がある"):
		_finish()
		return
	unit_name.text = "渡し場の衛兵"
	unit_name.text_changed.emit(unit_name.text)
	hp.value = 180
	attack.value = 23
	_pick(move, "horse")
	ranged.button_pressed = true
	_check(unit.name == "渡し場の衛兵" and unit.hp == 180 and unit.atk == 23 and unit.move == "horse"
		and unit.ranged == true and kinds.get_item_metadata(kinds.get_selected_items()[0]) == id,
		"能力・動き方を編集し、名前を変えてもIDを保つ")

	var radius := window.find_child("UnitRadius", true, false) as SpinBox
	if _check(radius != null and radius.editable, "作品の兵種の足元の半径を編集できる"):
		_check(is_equal_approx(radius.min_value, 0.05) and is_equal_approx(radius.max_value, 5.0),
			"足元の半径の入力範囲は0.05〜5.0")
		var path := "user://roster-radius-%d.json" % Time.get_ticks_usec()
		for value: float in [0.42, 0.56]:
			radius.get_line_edit().text = "%.2f" % value
			radius.apply()
			var restored := Editor.Document.new()
			_check(is_equal_approx(radius.value, value) and is_equal_approx(unit.radius, value),
				"足元の半径 %.2f を入力欄から指定できる" % value)
			_check(editor.doc.save(path) == OK and restored.open(path) == OK
				and is_equal_approx(restored.data.unit_defs[id].radius, value),
				"足元の半径 %.2f を保存して読み直せる" % value)
		DirAccess.remove_absolute(path)

	var motion := window.find_child("UnitMotionChoose", true, false) as Button
	if _check(motion != null, "兵種共通の動きを別のファイルから選べる"):
		motion.pressed.emit()
		var chooser := _file_dialog(window)
		if _check(chooser != null and chooser.access == FileDialog.ACCESS_FILESYSTEM, "動きのファイルを選ぶ窓が開く"):
			chooser.file_selected.emit(ProjectSettings.globalize_path(Rig))
			_check(unit.get("motion") == Rig, "ボーン・動きのJSONを兵種に付ける")

	var people := window.find_child("RosterPerson", true, false) as OptionButton
	var leader := window.find_child("RosterLeader", true, false) as OptionButton
	var troop := window.find_child("RosterTroop", true, false) as OptionButton
	if not _check(people != null and leader != null and troop != null and _pick(people, "pilot"),
			"配属する人材と隊長・配下の選択欄がある"):
		_finish()
		return
	var person: Dictionary = editor.doc.data.persons[0]
	var previous_leader: String = person.leader
	var previous_troop: String = person.troop
	_check(_pick(leader, id) and person.leader == id and person.troop == previous_troop,
		"隊長だけを作品の兵種に変更できる")
	_check(_pick(troop, id) and person.troop == id and person.leader == id and remove.disabled,
		"配下の兵種を別に指定し、参照中の兵種を削除から守る")
	_pick(leader, previous_leader)
	_pick(troop, previous_troop)
	_check(not remove.disabled, "誰も参照していなければ削除できる")
	window.get_ok_button().pressed.emit()
	await process_frame

	editor.doc.data.battle_skills = {"guard": {"name": "衛兵を呼ぶ", "kind": "summon_wave",
		"unit": id, "count": 1, "alive_cap": 2, "reach": 5.0, "windup": 0.5}}
	_press_label(editor, "兵種と配属…")
	var checked := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var list := checked.find_child("UnitRosterKind", true, false) as ItemList
	_pick(list, id)
	var guarded := checked.find_child("UnitRosterDelete", true, false) as Button
	_check(guarded.disabled, "召喚技の参照がある兵種も削除から守る")
	checked.get_ok_button().pressed.emit()
	await process_frame

	_press_label(editor, "技を作る…")
	var skills := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var summon := skills.find_child("SkillSummonUnit", true, false) as OptionButton
	_check(summon != null and _pick(summon, id), "召喚の兵種一覧にも作品で作った兵種を選べる")
	skills.get_ok_button().pressed.emit()
	await process_frame

	_press_label(editor, "兵種と配属…")
	var last := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var presets := last.find_child("UnitRosterKind", true, false) as ItemList
	_pick(presets, "workshop_spearman")
	var copy_button := last.find_child("UnitRosterDuplicate", true, false) as Button
	copy_button.pressed.emit()
	var copied: String = presets.get_item_metadata(presets.get_selected_items()[0])
	_check(definitions.has(copied) and definitions[copied].get("ranged") == false
		and Editor.Document.validate(editor.doc.data).is_empty(), "遠距離の指定が省略された内蔵兵種も近接として複製・保存できる")
	var discard := last.find_child("UnitRosterDelete", true, false) as Button
	discard.pressed.emit()
	for child in last.get_children():
		if child is ConfirmationDialog:
			child.confirmed.emit()
			break
	_check(not definitions.has(copied) and definitions.has(id), "未参照の兵種だけを確認して削除する")
	_finish()


func _file_dialog(parent: Node) -> FileDialog:
	for child in parent.get_children():
		if child is FileDialog and not child.is_queued_for_deletion():
			return child
	return null


func _pick(control: Control, wanted: String) -> bool:
	for i in control.item_count:
		if control.get_item_metadata(i) == wanted:
			control.select(i)
			control.item_selected.emit(i)
			return true
	return false


func _press_label(parent: Node, title: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == title:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("兵種の制作と配属　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
