# 作品の検査を開いたまま、問題箇所への移動と修正後の再検査を行う。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"
const BASE := "workshop_west"
const PERSON := "pilot"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080) if OS.has_environment("VAHREN_PROJECT_DOCK_CAPTURE") else Vector2i(1366, 768)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json(WORKSHOP)
	var base: Dictionary = _record(editor.initial_data.bases, BASE)
	var owner_id: String = base.owner
	var owner_name: String = _record(editor.initial_data.factions, owner_id).name
	base.owner = "missing_owner"
	_record(editor.initial_data.persons, PERSON).base = "missing_base"
	root.add_child(editor)
	await _settle()
	await _check_error_notices(editor)
	await _exercise(editor, owner_id, owner_name)
	print("作品の検査を開いたまま直す　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 保存や試遊を止めた誤りも、作者が地図に戻らず検査欄から開ける。
func _check_error_notices(editor: Control) -> void:
	var dock := editor.find_child("StrategyProjectInspectDock", true, false) as Control
	if dock == null:
		_check(false, "保存・試遊の誤りを出す検査欄がある")
		return
	var path := "user://project-dock-invalid-%d.json" % Time.get_ticks_usec()
	editor._save(path)
	await _settle()
	_check(not FileAccess.file_exists(path) and dock.visible and not editor._status.text.is_empty(),
		"保存を阻む誤りを検査欄と理由で知らせる")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var close := dock.find_child("StrategyProjectClose", true, false) as Button
	await _press(close)
	var requests: Array[Dictionary] = []
	editor.play_requested.connect(func(work: Dictionary): requests.append(work))
	var play := editor.find_child("StrategyPlay", true, false) as Button
	await _press(play)
	_check(requests.is_empty() and dock.visible and not editor._status.text.is_empty(),
		"試遊を始められないときも検査欄と理由を表示する")
	await _press(close)


func _exercise(editor: Control, owner_id: String, owner_name: String) -> void:
	var tools := editor.find_child("StrategyToolsMenu", true, false) as MenuButton
	if not _check(tools != null and await _open_inspector(tools), "ツールから作品の検査を開く"):
		return
	var dock := editor.find_child("StrategyProjectInspectDock", true, false) as Control
	if not _check(dock != null and dock.is_visible_in_tree(), "戦略地図に作品の検査の欄が開く"):
		return
	_check(dock.get_global_rect().position.y > editor.map_canvas.get_global_rect().get_center().y,
		"検査欄は地図の下に置かれる")
	var issues := dock.find_child("StrategyProjectIssues", true, false) as ItemList
	var severity := dock.find_child("StrategyProjectFilter", true, false) as OptionButton
	var category := dock.find_child("StrategyProjectCategory", true, false) as OptionButton
	var refresh := dock.find_child("StrategyProjectRefresh", true, false) as Button
	var jump := _button(dock, "問題の場所へ")
	if not _check(issues != null and severity != null and category != null and jump != null
			and refresh != null and refresh.text == "もう一度検査", "一覧に移動・絞り込み・再検査がある"):
		return
	_check(category.get_item_text(category.selected) == "すべての種類"
		and _issue_row(issues, "base", BASE, "持ち主") >= 0
		and _issue_row(issues, "person", PERSON, "初期配置拠点") >= 0,
		"初めは拠点と人材の問題が同時に見える")
	if not _check(_pick(severity, "誤りだけ") and _pick(category, "拠点"), "重さと種類の両方を選べる"):
		return
	await _settle()
	var row := _issue_row(issues, "base", BASE, "持ち主")
	if not _check(row >= 0 and _issue_row(issues, "person", PERSON, "初期配置拠点") < 0,
			"拠点の誤りに絞ると人材の誤りは一覧から外れる"):
		return
	_select_issue(issues, row)
	await _press(jump)
	if not _check(editor.selected == BASE and is_instance_valid(dock) and dock.is_visible_in_tree(),
			"問題の場所へ移ると右欄に拠点が開き、検査欄は残る"):
		return
	_check(severity.get_item_text(severity.selected) == "誤りだけ"
		and category.get_item_text(category.selected) == "拠点"
		and _issue_row(issues, "base", BASE, "持ち主") >= 0, "移動後も両方の絞り込みと対象行を保つ")
	var capture := OS.get_environment("VAHREN_PROJECT_DOCK_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)

	var owner := editor.find_child("StrategyBaseOwner", true, false) as OptionButton
	if not _check(owner != null and _pick(owner, owner_name), "右欄から拠点の持ち主を指定し直す"):
		return
	_check(editor.doc.get_base(BASE).owner == owner_id, "右欄の変更が拠点に反映される")
	await _press(refresh)
	_check(_issue_row(issues, "base", BASE, "持ち主") < 0
		and severity.get_item_text(severity.selected) == "誤りだけ"
		and category.get_item_text(category.selected) == "拠点",
		"再検査で解決した行を除き、絞り込みを保つ")
	if not _check(_pick(category, "人材"), "修正後も種類を切り替えられる"):
		return
	await _settle()
	row = _issue_row(issues, "person", PERSON, "初期配置拠点")
	if not _check(row >= 0, "未修正の人材の誤りは残る"):
		return
	_select_issue(issues, row)
	await _press(jump)
	var person_list := editor.find_child("StrategyPersonList", true, false) as ItemList
	var people := person_list.get_window() as AcceptDialog if person_list != null else null
	if not _check(people != null and people.visible, "一覧の人材から人材の編集窓を開く"):
		return
	await _press(people.get_ok_button())
	_check(not is_instance_valid(people) and is_instance_valid(dock) and dock.is_visible_in_tree()
		and category.get_item_text(category.selected) == "人材"
		and _issue_row(issues, "person", PERSON, "初期配置拠点") >= 0,
		"人材の窓を閉じても同じ一覧と絞り込みに戻る")

	await _press(jump)
	person_list = editor.find_child("StrategyPersonList", true, false) as ItemList
	people = person_list.get_window() as AcceptDialog if person_list != null else null
	if not _check(people != null and people.visible, "残っていた指摘から同じ人材をもう一度開く"):
		return
	var base_picker := people.find_child("StrategyPersonBase", true, false) as OptionButton
	if not _check(base_picker != null and _pick(base_picker, "%s（%s）" % [editor.doc.get_base(BASE).name, BASE]),
			"人材画面で初期配置拠点を指定する"):
		return
	# 作った人材の修正は、選んだその場で作品に入る（#846。「適用」は押さない）。
	var fixed: Array = editor.doc.data.persons.filter(func(p: Dictionary) -> bool: return p.id == PERSON)
	if not _check(fixed.size() == 1 and fixed[0].get("base", "") == BASE, "人材の修正がその場で作品に入る"):
		return
	await _settle()
	await _press(people.get_ok_button())
	if not _check(_issue_row(issues, "person", PERSON, "初期配置拠点") >= 0, "再検査する前は元の行が残る"):
		return
	await _press(jump)
	_check(_issue_row(issues, "person", PERSON, "初期配置拠点") < 0
		and editor.find_child("StrategyPersonList", true, false) == null
		and editor._status.text.contains("選び直してください"),
		"解決済みの行を押しても別の画面へ移らず、一覧を検査し直す")


func _record(rows: Array, id: String) -> Dictionary:
	for record: Dictionary in rows:
		if record.id == id:
			return record
	return {}


func _issue_row(items: ItemList, route: String, id: String, message: String) -> int:
	for i in items.item_count:
		var issue: Variant = items.get_item_metadata(i)
		if not issue is Dictionary:
			continue
		if issue.get("route") == route and issue.get("id") == id and message in String(issue.get("message", "")):
			return i
	return -1


func _select_issue(items: ItemList, index: int) -> void:
	items.select(index)
	items.item_selected.emit(index)


func _pick(option: OptionButton, caption: String) -> bool:
	for i in option.item_count:
		if option.get_item_text(i) == caption:
			option.select(i)
			option.item_selected.emit(i)
			return true
	return false


func _open_inspector(menu: MenuButton) -> bool:
	var popup := menu.get_popup()
	for i in popup.item_count:
		if popup.get_item_text(i) != "作品の検査…":
			continue
		if DisplayServer.get_name() == "headless":
			popup.id_pressed.emit(popup.get_item_id(i))
		else:
			await _press(menu)
			if not popup.visible:
				return false
			var row := Vector2(popup.size.x * 0.5, popup.size.y * (i + 0.5) / popup.item_count)
			_click(root, Vector2(popup.position) + row)
		await _settle()
		return true
	return false


func _button(parent: Node, caption: String) -> Button:
	for child: Node in parent.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text == caption and button.is_visible_in_tree():
			return button
	return null


func _press(button: BaseButton) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		var window := button.get_window()
		var point := button.get_global_rect().get_center()
		if window != root:
			point += Vector2(window.position)
		_click(root, point)
	await _settle()


func _click(window: Window, point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	window.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		window.push_input(event, true)


func _settle() -> void:
	for i in 3:
		await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
