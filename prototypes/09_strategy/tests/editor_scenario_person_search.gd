# 人材一覧の絞り込み後も、編集中の人材と保存順が保たれることを確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")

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
	faction.capital = home
	editor.doc.data.persons = [
		_person("tide_a", "灯守", faction.id, home),
		_person("tide_b", "灯守", faction.id, home),
		_person("guide", "A 荷運び", faction.id, home),
	]
	if not _check(_press(editor, "人材…"), "戦略地図から人材の窓を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var search := dialog.find_child("StrategyPersonSearch", true, false) as LineEdit
	var sort := dialog.find_child("StrategyPersonSort", true, false) as CheckButton
	var summary := dialog.find_child("StrategyPersonFilterMessage", true, false) as Label
	if not _check(search != null and sort != null and summary != null, "検索・名前順・表示状態がある"):
		_finish()
		return
	var list := dialog.find_child("StrategyPersonList", true, false) as ItemList
	var person_name := dialog.find_child("StrategyPersonName", true, false) as LineEdit
	_check(list.item_count == 3 and list.get_item_text(0).contains("tide_a"), "初期は登録順")
	_enter(search, "灯守")
	_check(list.item_count == 2 and list.get_item_text(0).contains("tide_a")
		and list.get_item_text(1).contains("tide_b"), "同名の人材は表示名とIDで見分けられる")
	list.select(1)
	list.item_selected.emit(1)
	_enter(person_name, "夜の灯守")
	_enter(search, "  TIDE_A  ")
	_check(list.item_count == 1 and list.get_item_text(0).contains("tide_a")
		and list.get_selected_items().is_empty() and person_name.text == "夜の灯守"
		and summary.text.contains("tide_b"), "IDの大小と前後の空白を吸収し、隠れた下書きを保持する")
	var capture := OS.get_environment("VAHREN_PERSON_SEARCH_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080の検索画面を記録する")
	_enter(search, "存在しない人材")
	_check(list.item_count == 0 and summary.text.contains("該当") and person_name.text == "夜の灯守",
		"候補がなくても下書きを維持する")
	_enter(search, "tide_a")
	_press(dialog, "適用")
	_check(editor.doc.data.persons[0].name == "灯守" and editor.doc.data.persons[1].name == "夜の灯守",
		"表示中の別の人材へ適用されない")
	_enter(search, "")
	sort.button_pressed = true
	_check(list.get_item_text(0).contains("guide") and list.get_selected_items().size() == 1
		and list.get_item_text(list.get_selected_items()[0]).contains("tide_b"), "名前順でも同じ人材を選んだ状態を保つ")
	list.select(0)
	list.item_selected.emit(0)
	_check(person_name.text == "A 荷運び", "並べ替えた行から対応する人材を開く")
	_enter(search, "tide_a")
	_press(dialog, "人材を追加")
	_enter(person_name, "新規の見張り")
	_enter(search, "")
	_check(person_name.text == "新規の見張り" and editor.doc.data.persons.size() == 3,
		"検索を消しても新しい人材の下書きはそのまま")
	dialog.confirmed.emit()
	await process_frame
	var path := "user://person-search-%d.json" % Time.get_ticks_usec()
	editor._save(path)
	var restored := Editor.Document.new()
	var opened := restored.open(path) == OK
	DirAccess.remove_absolute(path)
	_check(opened and restored.data.persons.size() == 3 and restored.data.persons[0].id == "tide_a"
		and restored.data.persons[1].name == "夜の灯守" and restored.data.persons[2].id == "guide",
		"開き直すと登録順と正しい人材の変更が残る")
	_finish()


# 実際の人材の欄と同じ形で、同名を許す通常の開始人材を用意する。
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
	print("人材を作る画面の検索　成功 %d、失敗 %d" % [_passed, _failed])
	quit(1 if _failed else 0)
