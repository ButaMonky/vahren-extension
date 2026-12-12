# #1580（#1482 段階⑤）：兵種の編集画面で原作と同じ能力（魔力・技術・魔力量・耐性の表・自作の能力など）を直せるか。
#   欄を直して保存・開き直しで同じ値、開くだけでは作品の中身を変えない（旧方式の作品を開いて保存しても同じ）、
#   新方式の作品では行動の速さの欄が出て speed に、移動の速さは move に書く。
# 使い方：godot --path . --script res://tests/editor_vt_unit_stats.gd（窓を使う。画面なしでは xvfb-run で）
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const VT_KEYS := ["mp", "magic", "magdef", "dext", "hprec", "mprec", "brave", "summon_max", "consti", "custom"]

var _passed := 0
var _failed := 0
var _paths: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	var id := await _make_unit(editor)
	if not id.is_empty():
		await _open_keeps_data(editor, id)
		await _edit_and_reload(editor, id)
		await _vt_scenario(editor, id)
	for path: String in _paths:
		DirAccess.remove_absolute(path)
	print("兵種の原作の能力の欄　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 歩兵を複製して作品の兵種を作る。複製しただけでは原作の能力の欄を書かない。
func _make_unit(editor: Node) -> String:
	var window := _open(editor)
	if not _check(window != null and _pick(window.find_child("UnitRosterKind", true, false), "soldier"),
			"兵種と配属を開いて歩兵を選ぶ"):
		return ""
	var stock := window.find_child("UnitVtMagic", true, false) as SpinBox
	_check(stock != null and not stock.editable, "内蔵の兵種の原作の能力は見るだけ")
	_check(window.find_child("UnitVtActionSpeed", true, false) == null, "今の式の作品には行動の速さの欄を出さない")
	(window.find_child("UnitRosterDuplicate", true, false) as Button).pressed.emit()
	var kinds := window.find_child("UnitRosterKind", true, false) as ItemList
	var id: String = kinds.get_item_metadata(kinds.get_selected_items()[0])
	var unit: Dictionary = editor.doc.data.get("unit_defs", {}).get(id, {})
	var written := []
	for key: String in VT_KEYS:
		if unit.has(key):
			written.append(key)
	_check(not unit.is_empty() and written.is_empty(), "複製しただけでは原作の能力の欄を書かない %s" % [written])
	var magic := window.find_child("UnitVtMagic", true, false) as SpinBox
	_check(magic != null and magic.editable and is_zero_approx(magic.value), "作品の兵種の魔力は 0 から直せる")
	await _close(window)
	return id


# 旧方式の作品：兵種を開いて閉じても、保存した中身は開く前と同じ。
func _open_keeps_data(editor: Node, id: String) -> void:
	var before := _save(editor)
	var window := _open(editor)
	_pick(window.find_child("UnitRosterKind", true, false), id)
	await _close(window)
	var after := _save(editor)
	_check(not before.is_empty() and before == after, "兵種を開いて閉じても作品の中身は変わらない")


func _edit_and_reload(editor: Node, id: String) -> void:
	var window := _open(editor)
	_pick(window.find_child("UnitRosterKind", true, false), id)
	var unit: Dictionary = editor.doc.data.unit_defs[id]
	for row: Array in [["UnitVtMagic", 12.0], ["UnitVtDext", 5.0], ["UnitVtMp", 40.0], ["UnitVtMprec", 3.0],
			["UnitVtMagdef", 6.0], ["UnitVtBrave", 80.0], ["UnitVtSummonMax", 2.0]]:
		var spin := window.find_child(row[0], true, false) as SpinBox
		if _check(spin != null, "%s の欄がある" % row[0]):
			spin.value = row[1]
	var fire := window.find_child("RosterConsti_fire", true, false) as SpinBox
	var water := window.find_child("RosterConsti_water", true, false) as SpinBox
	if _check(fire != null and water != null and is_equal_approx(fire.value, 5.0), "耐性の表は書いていなければ 5"):
		fire.value = 2
		water.value = 9
		water.value = 5
	_check(unit.get("consti") == {"fire": 2}, "耐性は直した属性だけを書き、5 に戻した属性は外す %s" % [unit.get("consti")])
	var name_field := window.find_child("RosterCustomName", true, false) as LineEdit
	var add := window.find_child("RosterCustomAdd", true, false) as Button
	if _check(name_field != null and add != null, "自作の能力を足す欄がある"):
		for label: String in ["luck", "charm"]:
			name_field = window.find_child("RosterCustomName", true, false) as LineEdit
			name_field.text = label
			(window.find_child("RosterCustomAdd", true, false) as Button).pressed.emit()
		var luck := window.find_child("RosterCustom_luck", true, false) as SpinBox
		if _check(luck != null and luck.editable, "足した自作の能力の値を直せる"):
			luck.value = 7
		var remove := window.find_child("RosterCustomRemove_charm", true, false) as Button
		if _check(remove != null, "自作の能力を消せる"):
			remove.pressed.emit()
		_check(unit.get("custom") == {"luck": 7.0}, "自作の能力の表 %s" % [unit.get("custom")])
	var summon := window.find_child("UnitVtSummonMax", true, false) as SpinBox
	summon.value = 0
	_check(not unit.has("summon_max"), "召喚の限度を 0 にすると欄を消す")
	summon.value = 2
	await _close(window)
	var path := _path()
	var restored := Editor.Document.new()
	if _check(editor.doc.save(path) == OK and restored.open(path) == OK, "作品を保存して開き直せる"):
		var saved: Dictionary = restored.data.unit_defs[id]
		var expected := {"magic": 12.0, "dext": 5.0, "mp": 40.0, "mprec": 3.0, "magdef": 6.0, "brave": 80.0, "summon_max": 2.0}
		var wrong := []
		for key: String in expected:
			if not is_equal_approx(float(saved.get(key, -1.0)), expected[key]):
				wrong.append(key)
		_check(wrong.is_empty(), "原作の能力を保存・開き直しで同じ値で読む %s" % [wrong])
		_check(int(saved.get("consti", {}).get("fire", -1)) == 2 and float(saved.get("custom", {}).get("luck", -1)) == 7.0,
			"耐性の表と自作の能力も保存・開き直しで同じ")
		# 開き直した作品でも、欄に保存した値が出る。
		editor.doc.data = restored.data
		var again := _open(editor)
		_pick(again.find_child("UnitRosterKind", true, false), id)
		var magic := again.find_child("UnitVtMagic", true, false) as SpinBox
		var fire_again := again.find_child("RosterConsti_fire", true, false) as SpinBox
		var luck_again := again.find_child("RosterCustom_luck", true, false) as SpinBox
		_check(magic != null and magic.value == 12.0 and fire_again != null and fire_again.value == 2.0
			and luck_again != null and luck_again.value == 7.0, "開き直した作品の欄に保存した値が出る")
		await _close(again)


# 新方式の作品：行動の速さの欄が出て speed に書き、移動の速さは move に書く。
func _vt_scenario(editor: Node, id: String) -> void:
	editor.doc.data["combat"] = "vt"
	var unit: Dictionary = editor.doc.data.unit_defs[id]
	# 複製元の speed（今の式の移動の速さ）は新方式では行動の速さとして読まれるので、ここでは書いていない形から確かめる。
	unit.erase("speed")
	var window := _open(editor)
	_pick(window.find_child("UnitRosterKind", true, false), id)
	var action := window.find_child("UnitVtActionSpeed", true, false) as SpinBox
	var cooldown := float(unit.get("cooldown", 1.0))
	if _check(action != null and action.editable, "新方式の作品には行動の速さの欄が出る"):
		_check(is_equal_approx(action.value, roundf(4000.0 / (cooldown * 100.0))),
			"書いていなければ攻撃の間隔と同じ間隔の値を出す（%s）" % action.value)
		action.value = 150
		_check(unit.get("speed") == 150.0, "行動の速さは speed に書く")
	var move := window.find_child("UnitSpeed", true, false) as SpinBox
	if _check(move != null, "移動の速さの欄がある"):
		move.value = 3
		_check(unit.get("move") is float and unit.get("move") == 3.0 and unit.get("speed") == 150.0
			and unit.get("movetype") == "foot", "新方式の移動の速さは数の move に書き、動き方は movetype へ移す")
		var kind := window.find_child("UnitMove", true, false) as OptionButton
		_check(kind != null and _pick(kind, "horse") and unit.get("movetype") == "horse" and unit.get("move") == 3.0,
			"その後の動き方は movetype に書く")
	await _close(window)
	editor.doc.data.erase("combat")


func _open(editor: Node) -> AcceptDialog:
	if not _press_label(editor, "兵種と配属…"):
		return null
	return editor.get_child(editor.get_child_count() - 1) as AcceptDialog


func _close(window: AcceptDialog) -> void:
	window.get_ok_button().pressed.emit()
	await process_frame


func _save(editor: Node) -> String:
	var path := _path()
	if editor.doc.save(path) != OK:
		return ""
	return FileAccess.get_file_as_string(path)


func _path() -> String:
	var path := "user://vt-unit-stats-%d-%d.json" % [Time.get_ticks_usec(), _paths.size()]
	_paths.append(path)
	return path


func _pick(control: Control, wanted: String) -> bool:
	if control == null:
		return false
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
