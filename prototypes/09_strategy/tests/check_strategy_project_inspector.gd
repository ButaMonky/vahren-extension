# 作品の検査から問題の場所を開いて直し、空の下書きと普通の試遊を保つ。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"
const TARGET_BASE := "workshop_city"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	var sample: Dictionary = Loader.load_json(WORKSHOP)
	editor.initial_data = sample.duplicate(true)
	root.add_child(editor)
	await process_frame
	_press(editor, "新規")
	_press(editor, "見本の島で始める")
	if not _check(_press(editor, "作品の検査…"), "戦略地図から作品の検査を開く"):
		_finish()
		return
	var dialog := _inspection(editor)
	var list := _list(dialog)
	_check(list.item_count > 0 and editor.doc.data.bases.is_empty(), "空の作品では試遊に必要な作業を案内する")
	_close(dialog)
	await process_frame
	var path := "user://strategy-check-draft-%d.json" % Time.get_ticks_usec()
	editor._save(path)
	_check(FileAccess.file_exists(path) and Loader.load_json(path).bases.is_empty(), "検査の案内があっても空の下書きを保存できる")
	DirAccess.remove_absolute(path)
	editor.free()

	# 外部から届いた壊れた参照を、編集画面が表示した時点の作業データで表す。
	editor = Editor.new()
	editor.initial_data = sample.duplicate(true)
	var draft: Dictionary = editor.initial_data
	var old_map: String = _from(draft.bases, TARGET_BASE).maps.default
	_from(draft.bases, TARGET_BASE).maps.default = "user://does-not-exist-strategy-audit.json"
	_from(draft.factions, "red").capital = "workshop_west"
	var escort := _from(draft.persons, "escort")
	var original_leader: String = escort.leader
	escort.base = "unknown_base"
	escort.leader = "unknown_unit"
	escort.battle_skill = "unknown_skill"
	var story: Dictionary = draft.events[0]
	var battle_nodes: Array = story.nodes.filter(func(n: Dictionary) -> bool: return n.kind == "battle")
	var battle_id: String = battle_nodes[0].id
	battle_nodes[0].base = "unknown_base"
	root.add_child(editor)
	await process_frame
	var original := JSON.stringify(editor.doc.data)
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	_check(_issue(list, "base", TARGET_BASE) >= 0 and _issue(list, "faction", "red") >= 0
		and _issue(list, "person", "escort") >= 0 and _issue(list, "event", story.id, battle_id) >= 0,
		"拠点の地図・勢力の本拠地・人材の配置・イベントの戦闘を一度に案内する")
	_check(JSON.stringify(editor.doc.data) == original, "検査を開いても作品を変えない")
	var capture := OS.get_environment("VAHREN_PROJECT_CHECK_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)

	if not _jump(dialog, _issue(list, "base", TARGET_BASE)):
		_finish()
		return
	await process_frame
	await process_frame
	_check(editor.selected == TARGET_BASE, "問題の行から戦略地図の拠点を選ぶ")
	if not _check(_press(editor, "ゲーム用の地図を選ぶ…"), "問題を見つけた画面から地図の選択を開く"):
		_finish()
		return
	var map_dialog: FileDialog = null
	for opened: FileDialog in editor.find_children("*", "FileDialog", false, false):
		if opened.visible:
			map_dialog = opened
	if not _check(map_dialog != null, "地図を指定するファイル選択が開く"):
		_finish()
		return
	map_dialog.file_selected.emit(Loader.battle_map_path(old_map))
	await process_frame
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	_check(_issue(list, "base", TARGET_BASE) < 0, "地図の場所を修正すると、再検査でその項目が消える")
	if not _jump(dialog, _issue(list, "faction", "red")):
		_finish()
		return
	await process_frame
	await process_frame
	var faction_editor := _dialog(editor)
	var factions := faction_editor.find_child("StrategyFactionList", true, false) as OptionButton
	_check(factions != null and factions.selected == 1, "問題の勢力を選んで勢力画面を開く")
	_pick_id(faction_editor.find_child("StrategyFactionCapital", true, false), "workshop_east")
	_close(faction_editor)
	await process_frame
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	_check(_issue(list, "faction", "red") < 0, "本拠地を直すと問題が消える")
	if not _jump(dialog, _issue(list, "person", "escort")):
		_finish()
		return
	await process_frame
	await process_frame
	var people := _dialog(editor)
	var person_id := people.find_child("StrategyPersonId", true, false) as LineEdit
	_check(person_id != null and person_id.text == "escort", "問題の人材を選んで人材画面を開く")
	_pick_id(people.find_child("StrategyPersonBase", true, false), "workshop_west")
	_press(people, "適用")
	_close(people)
	await process_frame
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	_check(_issue(list, "person", "escort") < 0, "初期配置を直すと問題が消える")
	if not _jump(dialog, _issue(list, "roster", "escort")):
		_finish()
		return
	await process_frame
	await process_frame
	var roster := _dialog(editor)
	var roster_person := roster.find_child("RosterPerson", true, false) as OptionButton
	_check(roster_person.get_selected_metadata() == "escort", "兵種が見つからないときは対象の配属画面へ移る")
	_pick_id(roster.find_child("RosterLeader", true, false), original_leader)
	_close(roster)
	await process_frame
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	_check(_issue(list, "roster", "escort") < 0, "配属を直すと問題が消える")
	if not _jump(dialog, _issue(list, "skill", "escort")):
		_finish()
		return
	await process_frame
	await process_frame
	var skill := _dialog(editor)
	_check(skill._people.selected == 1 and _press(skill, "割り当てを外す"), "技が見つからない人材を選んで割り当てを外す")
	_close(skill)
	await process_frame
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	_check(_issue(list, "skill", "escort") < 0, "技の割り当てを直すと問題が消える")
	if not _jump(dialog, _issue(list, "event", story.id, battle_id)):
		_finish()
		return
	await process_frame
	await process_frame
	var event_editor := editor.get_child(editor.get_child_count() - 1)
	_check(event_editor._event().id == story.id and event_editor._node().id == battle_id,
		"問題のイベントと戦闘の場面を選んで開く")
	var base_name: String = _from(draft.bases, TARGET_BASE).name
	_pick_text(_after(event_editor._fields, "出撃先"), base_name)
	_press(event_editor, "地図に戻る")
	await process_frame
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	list = _list(dialog)
	_check(list.item_count == 0, "該当する参照を直すと検査の一覧が空になる")
	_close(dialog)
	await process_frame
	var play := []
	editor.play_requested.connect(func(data: Dictionary): play.append(data))
	_press(editor, "試遊")
	_check(play.size() == 1 and Editor.Document.validate(play[0]).is_empty(), "修正後の通常の試遊を始められる")
	editor.free()
	_finish()


func _dialog(parent: Node) -> AcceptDialog:
	return parent.get_child(parent.get_child_count() - 1) as AcceptDialog


func _inspection(editor: Control) -> Control:
	return editor.find_child("StrategyProjectInspectDock", true, false) as Control


func _list(dialog: Node) -> ItemList:
	return dialog.find_child("StrategyProjectIssues", true, false) as ItemList


func _from(values: Array, id: String) -> Dictionary:
	for item: Dictionary in values:
		if item.id == id:
			return item
	return {}


func _issue(list: ItemList, route: String, id: String, node := "") -> int:
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.route == route and issue.id == id and issue.get("node", "") == node:
			return i
	return -1


func _jump(dialog: Node, index: int) -> bool:
	if not _check(index >= 0, "修正先の行がある"):
		return false
	var list := _list(dialog)
	list.select(index)
	list.item_selected.emit(index)
	return _check(_press(dialog, "問題の場所へ"), "検査から修正先へ移る")


func _after(parent: Node, title: String) -> Control:
	var nodes := parent.get_children()
	for i in range(nodes.size() - 1):
		if nodes[i] is Label and nodes[i].text == title:
			return nodes[i + 1] as Control
	return null


func _pick_id(menu: OptionButton, value: String) -> void:
	for i in menu.item_count:
		if menu.get_item_metadata(i) == value:
			menu.select(i)
			menu.item_selected.emit(i)
			return


func _pick_text(menu: OptionButton, value: String) -> void:
	for i in menu.item_count:
		if menu.get_item_text(i) == value:
			menu.select(i)
			menu.item_selected.emit(i)
			return


func _press(parent: Node, title: String) -> bool:
	for q: Button in parent.find_children("*", "Button", true, false):
		if q.text == title and not q.disabled:
			q.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _close(dialog: Node) -> void:
	if dialog is AcceptDialog:
		dialog.get_ok_button().pressed.emit()
	else:
		_press(dialog, "閉じる")


func _check(ok: bool, title: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + title)
	return ok


func _finish() -> void:
	print("戦略作品の検査　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
