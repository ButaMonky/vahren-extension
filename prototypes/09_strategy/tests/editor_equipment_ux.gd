# 装備の画面の使いやすさ（#519）：名前から作る・枠ごとの一覧・削除の確認。
extends SceneTree

const EquipmentEditor := preload("res://scripts/strategy/scenario_equipment_editor.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var scenario := {"persons": [{"id": "isa", "name": "イサ"}]}
	var editor := EquipmentEditor.new()
	editor.scenario = scenario
	var edits := [0]
	editor.edited.connect(func(): edits[0] += 1)
	root.add_child(editor)
	editor.popup_centered()
	await process_frame
	await process_frame
	var new_name := editor.find_child("ScenarioEquipmentNewName", true, false) as LineEdit
	var id := editor.find_child("ScenarioEquipmentId", true, false) as LineEdit
	var slot := editor.find_child("ScenarioEquipmentSlot", true, false) as OptionButton
	var add := editor.find_child("ScenarioEquipmentAdd", true, false) as Button
	var status := editor.find_child("ScenarioEquipmentStatus", true, false) as Label
	var list := editor.find_child("ScenarioEquipmentList", true, false) as ItemList
	_check(new_name != null and id != null and slot != null and add != null, "名前の欄・IDの欄・枠・足すボタンがある")
	add.pressed.emit()
	_check(status.text.contains("名前を入力") and not scenario.has("equipment_defs"), "名前もIDも空なら作らずに知らせる")
	new_name.text = "鉄の槍"
	new_name.text_changed.emit(new_name.text)
	_check(id.placeholder_text.contains("weapon_1"), "日本語の名前ならIDの見本に枠の名前と番号を示す")
	add.pressed.emit()
	_check(scenario.equipment_defs.has("weapon_1") and scenario.equipment_defs.weapon_1.name == "鉄の槍"
		and new_name.text.is_empty(), "名前だけで武器を作り、IDは weapon_1 になる")
	_select(slot, "armor")
	new_name.text = "Leather Coat"
	add.pressed.emit()
	_check(scenario.equipment_defs.has("leather_coat") and scenario.equipment_defs.leather_coat.slot == "armor",
		"英字の名前は小文字と下線のIDにし、選んだ枠で作る")
	_select(slot, "weapon")
	new_name.text = "青銅の剣"
	add.pressed.emit()
	var texts: Array[String] = []
	for i in list.item_count:
		texts.append(list.get_item_text(i))
	_check(texts == ["［武器］鉄の槍", "［武器］青銅の剣", "［防具］Leather Coat"] or texts == ["［武器］青銅の剣", "［武器］鉄の槍", "［防具］Leather Coat"],
		"一覧は枠ごとにまとめ、枠と名前を出す（IDはツールチップ）")
	_check(not list.get_item_tooltip(0).is_empty() and list.get_item_tooltip(0).contains("weapon_"), "ツールチップにIDを出す")
	var remove := editor.find_child("ScenarioEquipmentRemove", true, false) as Button
	var confirm := editor.find_child("ScenarioEquipmentRemoveConfirm", true, false) as ConfirmationDialog
	_check(remove.text == "削除…" and confirm != null, "削除は小さなボタンで、確認の窓がある")
	var target: String = editor.selected_equipment
	remove.pressed.emit()
	await process_frame
	_check(confirm.visible and scenario.equipment_defs.has(target), "消す前に確認を出す")
	confirm.hide()
	confirm.canceled.emit()
	_check(scenario.equipment_defs.has(target), "やめると消さない")
	remove.pressed.emit()
	await process_frame
	confirm.hide()
	confirm.confirmed.emit()
	_check(not scenario.equipment_defs.has(target), "消すを押すと消える")
	scenario.persons[0]["equipment"] = {"armor": "leather_coat"}
	for i in list.item_count:
		if list.get_item_metadata(i) == "leather_coat":
			list.select(i)
			list.item_selected.emit(i)
	remove.pressed.emit()
	await process_frame
	_check(not confirm.visible and status.text.contains("イサ") and scenario.equipment_defs.has("leather_coat"),
		"人材が使っている装備は確認を出さずに使っている人材を知らせる")
	_check(edits[0] > 0, "変更は作品の未保存として知らせる")
	editor.queue_free()
	await process_frame
	print("装備の画面の使いやすさ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _select(picker: OptionButton, value: String) -> void:
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value:
			picker.select(i)
			picker.item_selected.emit(i)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
