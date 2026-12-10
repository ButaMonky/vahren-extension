# 作った人材から、別のIDの人材の下書きを作る（#420）。
# 元の人材が変わらないこと、下書きをやめると件数が変わらないこと、追加して保存すると両方のIDから選べること、
# 複製した技・装備を変えても元に伝わらないことを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Equipment := preload("res://scripts/strategy/scenario_equipment.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	_press(editor, "新規")
	_press(editor, "見本の島で始める")
	var faction: Dictionary = editor.doc.data.factions[editor.doc.add_faction()]
	faction.name = "潮道の一行"
	var home: String = editor.doc.add_base("船着場", Vector2(300, 250), "town", faction.id)
	var other: String = editor.doc.add_base("灯台", Vector2(500, 250), "town", faction.id)
	faction.capital = home
	var lamp := _person("tide_a", "灯守", faction.id, other)
	lamp.leader = "knight"
	lamp.troop = "archer"
	lamp.troops = 7
	lamp.level = 3
	lamp.skills = ["fire_arrow", "rally"]
	editor.doc.data["equipment_defs"] = {
		"long_bow": Equipment.defaults("長弓", "weapon"), "short_bow": Equipment.defaults("短弓", "weapon"),
		"salt_charm": Equipment.defaults("塩のお守り", "trinket"), "lantern": Equipment.defaults("小さな灯り", "trinket")}
	lamp["equipment"] = {"weapon": "long_bow", "trinket": "salt_charm"}
	editor.doc.data.persons = [lamp, _person("guide", "荷運び", faction.id, home)]
	var original: Dictionary = editor.doc.data.persons[0].duplicate(true)
	if not _check(_press(editor, "人材…"), "戦略地図から人材の窓を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var list := dialog.find_child("StrategyPersonList", true, false) as ItemList
	var id_field := dialog.find_child("StrategyPersonId", true, false) as LineEdit
	var name_field := dialog.find_child("StrategyPersonName", true, false) as LineEdit
	var duplicate := dialog.find_child("StrategyPersonDuplicate", true, false) as Button
	var discard := dialog.find_child("StrategyPersonDiscard", true, false) as Button
	var apply := dialog.find_child("StrategyPersonApply", true, false) as Button
	var search := dialog.find_child("StrategyPersonSearch", true, false) as LineEdit
	if not _check(duplicate != null and discard != null, "複製と下書きをやめるボタンがある"):
		_finish()
		return
	list.select(0)
	list.item_selected.emit(0)
	_check(not duplicate.disabled and not discard.visible, "登録済みの人材を選ぶと複製でき、やめるボタンは出ない")

	# 1) 複製して、やめる
	duplicate.pressed.emit()
	_check(id_field.text == "tide_a_2" and id_field.editable, "未使用のIDを提案し、IDを直せる")
	_check(name_field.text == "灯守（複製）", "名前は元の名前に（複製）を付ける")
	_check(not apply.disabled and apply.text == "追加", "所属と配置を引き継ぐので、そのまま追加できる")
	_check(discard.visible and list.get_selected_items().is_empty(), "下書きの間は、やめるボタンが出て一覧の選択を外す")
	_check(editor.doc.data.persons.size() == 2, "下書きの間は作品の人数が変わらない")
	discard.pressed.emit()
	_check(editor.doc.data.persons.size() == 2 and name_field.text == "灯守" and not id_field.editable,
		"やめると人数は変わらず、元の人材の表示に戻る")

	# 2) 複製して、名前を直して追加する
	duplicate.pressed.emit()
	_enter(name_field, "夜の灯守")
	apply.pressed.emit()
	var people: Array = editor.doc.data.persons
	_check(people.size() == 3, "追加すると人数が1人増える")
	var copy: Dictionary = people[2] if people.size() == 3 else {}
	_check(copy.get("id", "") == "tide_a_2" and copy.get("name", "") == "夜の灯守", "新しいIDと直した名前で入る")
	_check(copy.get("faction", "") == faction.id and copy.get("base", "") == other and copy.get("leader", "") == "knight"
		and copy.get("troop", "") == "archer" and int(copy.get("troops", 0)) == 7 and int(copy.get("level", 0)) == 3,
		"所属・初期配置・兵種・兵数・レベルを引き継ぐ")
	_check(copy.get("skills", []) == ["fire_arrow", "rally"] and copy.get("equipment", {}) == original.equipment,
		"技と装備を引き継ぐ")
	_check(people[0] == original, "元の人材は変わらない")
	# 共有していないこと：複製の技・装備を変えても元に伝わらない
	if not copy.is_empty():
		(copy.skills as Array).append("night_watch")
		(copy.equipment as Dictionary).weapon = "short_bow"
		(copy.equipment as Dictionary).trinket = "lantern"
	_check(people[0].skills == ["fire_arrow", "rally"] and people[0].equipment.weapon == "long_bow"
		and people[0].equipment.trinket == "salt_charm", "複製した技・装備を変えても元に伝わらない")
	_check(list.get_selected_items().size() == 1 and name_field.text == "夜の灯守" and not id_field.editable,
		"追加した人材を選んだ状態になり、IDは固定される")

	# 3) 続けて複製すると次の番号。複製元が _2 の名前でも _3 を提案する
	duplicate.pressed.emit()
	_check(id_field.text == "tide_a_3", "続けて複製すると次の未使用の番号を提案する")
	discard.pressed.emit()
	_check(editor.doc.data.persons.size() == 3 and name_field.text == "夜の灯守", "やめると直前に選んでいた人材へ戻る")

	# 4) 検索中の人材からも複製でき、下書きのまま窓を閉じると作品は変わらない
	_enter(search, "guide")
	list.select(0)
	list.item_selected.emit(0)
	duplicate.pressed.emit()
	_check(id_field.text == "guide_2", "絞り込んだ一覧の人材から複製できる")
	var capture := OS.get_environment("VAHREN_PERSON_DUPLICATE_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080の複製画面を記録する")
	dialog.confirmed.emit()
	await process_frame
	_check(editor.doc.data.persons.size() == 3, "下書きのまま窓を閉じると人数は変わらない")

	# 5) 保存して開き直すと、両方のIDから選べる
	var path := "user://person-duplicate-%d.json" % Time.get_ticks_usec()
	editor._save(path)
	if editor.doc.problem != "": print("保存の問題：", editor.doc.problem)
	var restored := Editor.Document.new()
	var opened := restored.open(path) == OK
	DirAccess.remove_absolute(path)
	var ids: Array = []
	if opened:
		for p: Dictionary in restored.data.persons: ids.append(p.id)
	_check(opened and ids == ["tide_a", "guide", "tide_a_2"], "保存して開き直すと、元と複製の両方のIDがある")
	if opened:
		_check(restored.data.persons[0].skills == ["fire_arrow", "rally"] and restored.data.persons[2].skills == ["fire_arrow", "rally", "night_watch"]
			and restored.data.persons[0].equipment.weapon == "long_bow" and restored.data.persons[2].equipment.weapon == "short_bow",
			"保存後も元と複製の技・装備は別々")
	_press(editor, "人材…")
	var reopened := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var search2 := reopened.find_child("StrategyPersonSearch", true, false) as LineEdit
	var list2 := reopened.find_child("StrategyPersonList", true, false) as ItemList
	_enter(search2, "tide_a")
	_check(list2.item_count == 2 and list2.get_item_text(0).contains("tide_a") and list2.get_item_text(1).contains("tide_a_2"),
		"開き直した窓でも、元と複製の両方を検索して選べる")
	reopened.confirmed.emit()
	_finish()


func _person(id: String, label: String, faction: String, base: String) -> Dictionary:
	return {"id": id, "name": label, "faction": faction, "base": base, "leader": "soldier",
		"troop": "soldier", "troops": 4, "level": 1, "skills": [], "cost": 0}


func _enter(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("人材の複製　成功 %d、失敗 %d" % [_passed, _failed])
	quit(1 if _failed else 0)
