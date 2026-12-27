# #1112：スキルエディターで、人材のほかの攻撃の技（battle_extra_skills）を実際のクリックで足す・外す。
#   槍突きを1つ目の技にする → 追尾弾を「ほかの技として足す」→ 2回押しても重ならない → 1つ目と同じ技は足さない →
#   下の欄にほかの技が出る → 保存と再読込で残る → 追尾弾を選び直して「割り当てを外す」で欄ごと消え、1つ目は残る。
# 使い方：godot --path . --script res://tests/editor_person_extra_skills.gd（描画が要るので --headless を付けない）
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await _settle()
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	await _settle()
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var people := dialog.find_child("SkillAssignmentPerson", true, false) as OptionButton
	await _click(people)
	for i in _item(people, "escort") + 1:
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	var person: Dictionary = editor.doc.data.persons[_item(people, "escort")]
	_check(people.get_item_metadata(people.selected) == "escort", "人材の一覧で escort を選ぶ")
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button(dialog, "槍突きを追加"))
	var spear: String = dialog._active
	await _click(_button(dialog, "選んだ人材に割り当てる"))
	_check(person.get("battle_skill") == spear, "槍突きが1つ目の技になる")
	await _click(_button(dialog, "ほかの技として足す"))
	_check(not person.has("battle_extra_skills"), "1つ目と同じ技はほかの技に足さない")
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button(dialog, "追尾弾を追加"))
	var arrow: String = dialog._active
	await _click(dialog.find_child("SkillAssignExtra", true, false) as Control)
	_check(person.get("battle_extra_skills") == [arrow] and person.get("battle_skill") == spear,
		"追尾弾がほかの技に入り、1つ目は変わらない（%s）" % str(person.get("battle_extra_skills")))
	await _click(dialog.find_child("SkillAssignExtra", true, false) as Control)
	_check(person.get("battle_extra_skills") == [arrow], "同じ技は2回入らない")
	var notice := dialog._notice as Label
	_check(notice.text.contains("ほかの技（この順に使う）："), "人材のほかの技が下の欄に出る（%s）" % notice.text)
	var path := "user://editor_person_extra_skills.json"
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	var back: Dictionary = {}
	if loaded:
		for row: Dictionary in saved.data.persons:
			if row.id == "escort":
				back = row
	_check(loaded and back.get("battle_extra_skills") == [arrow] and back.get("battle_skill") == spear,
		"保存と再読込でほかの技が残る")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await _click(_button(dialog, "割り当てを外す"))
	_check(not person.has("battle_extra_skills") and person.get("battle_skill") == spear,
		"「割り当てを外す」で選んでいるほかの技だけ外し、空の欄を書かない")
	# #2834 E：同じ技を選んだまま、もう一度押しても1つ目の技は消えない。
	await _click(_button(dialog, "割り当てを外す"))
	_check(person.get("battle_skill") == spear and not person.has("battle_extra_skills"),
		"ほかの技を外した後にもう一度押しても、1つ目の技は残る（%s）" % str(person.get("battle_skill")))
	# 1つ目の技を選んでいるときは、今までどおり外せる。
	dialog._active = spear
	await _click(_button(dialog, "割り当てを外す"))
	_check(not person.has("battle_skill"), "1つ目の技を選んで押すと、1つ目の技が外れる")
	editor.queue_free()
	await process_frame
	_finish()


# 一覧の行を実際にクリックする（行の位置はスクロールを引いて画面の座標へ直す）。
func _click_item(list: ItemList, index: int) -> void:
	var rect := list.get_item_rect(index)
	rect.position.y -= list.get_v_scroll_bar().value
	var at := list.get_global_transform() * rect.get_center()
	var window := list.get_window()
	if window != root:
		at += Vector2(window.position)
	root.push_input(_mouse(at, true), true)
	root.push_input(_mouse(at, false), true)
	await _settle()


func _button(parent: Node, label: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			return button
	return null


func _item(options: OptionButton, id: String) -> int:
	for i in options.item_count:
		if options.get_item_metadata(i) == id:
			return i
	return -1


func _screen(control: Control) -> Vector2:
	var at := control.get_global_rect().get_center()
	var window := control.get_window()
	if window != root:
		at += Vector2(window.position)
	return at


# 部品を見える所までスクロールし、その真ん中を実際にクリックする。
func _click(control: Control) -> void:
	if control == null:
		return
	var scroll := control.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(control)
		await _settle()
	var at := _screen(control)
	if DisplayServer.get_name() != "headless":
		root.warp_mouse(at)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	await process_frame
	root.push_input(_mouse(at, true), true)
	root.push_input(_mouse(at, false), true)
	await _settle()


# SpinBox か LineEdit をクリックし、全部選んで文字を打ち、Enter で確定する。
func _type_into(control: Control, text: String) -> void:
	var line: LineEdit = (control as SpinBox).get_line_edit() if control is SpinBox else control as LineEdit
	await _click(line)
	line.select_all()
	await _type(text)
	await _key(KEY_ENTER)


func _type(text: String) -> void:
	for c in text:
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = c.unicode_at(0)
		key.keycode = OS.find_keycode_from_string(c)
		root.push_input(key, true)
		var up := key.duplicate() as InputEventKey
		up.pressed = false
		root.push_input(up, true)
	await _settle()


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = code
	root.push_input(key, true)
	var up := key.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up, true)
	await _settle()


func _mouse(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	return event


func _settle() -> void:
	for frame in 3:
		await process_frame


func _press(parent: Node, label: String) -> bool:
	if parent == null:
		return false
	for button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("  ok: ", label)
	else:
		failed += 1
		print("  NG: ", label)
	return ok


func _finish() -> void:
	print("人材のほかの攻撃の技の割り当て　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
