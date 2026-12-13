# #1773 段階 S6a：スキルエディターで、常に効く技を人材の battle_passives へ実際のクリックで割り当てる。
#   常に効く技を作る → 人材を下矢印と Enter で選ぶ → 「選んだ人材に割り当てる」で一覧へ足す（攻撃の技は変えない）→
#   もう一度押しても重ならない → 攻撃の技は従来どおり battle_skill → 保存と再読込で残る → 「割り当てを外す」で欄ごと消える。
# 使い方：godot --path . --script res://tests/editor_person_passives.gd（描画が要るので --headless を付けない）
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
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(dialog.find_child("SkillAddPassive", true, false) as Control)
	var passive: String = dialog._active
	# 2人目（escort）を、一覧を開いて下矢印と Enter で選ぶ。
	var people := dialog.find_child("SkillAssignmentPerson", true, false) as OptionButton
	await _click(people)
	for i in _item(people, "escort") + 1:
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	var person: Dictionary = editor.doc.data.persons[_item(people, "escort")]
	_check(people.get_item_metadata(people.selected) == "escort", "人材の一覧で escort を選ぶ")
	var before_attack: Variant = person.get("battle_skill")
	await _click(_button(dialog, "選んだ人材に割り当てる"))
	_check(person.get("battle_passives") == [passive] and person.get("battle_skill") == before_attack,
		"常に効く技は battle_passives へ入り、攻撃の技は変わらない（%s）" % str(person.get("battle_passives")))
	var notice := dialog._notice as Label
	_check(notice.text.contains("常に効く技："), "人材の常に効く技が下の欄に出る（%s）" % notice.text)
	await _click(_button(dialog, "選んだ人材に割り当てる"))
	_check(person.get("battle_passives") == [passive], "同じ常に効く技は2回入らない")
	# 攻撃の技は従来どおり battle_skill。
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	var spear_button: Button = null
	for button: Button in dialog.find_children("*", "Button", true, false):
		if button.text == "槍突きを追加":
			spear_button = button
	await _click(spear_button)
	var spear: String = dialog._active
	await _click(_button(dialog, "選んだ人材に割り当てる"))
	_check(person.get("battle_skill") == spear and person.get("battle_passives") == [passive],
		"攻撃の技は battle_skill に入り、常に効く技の一覧はそのまま")
	var path := "user://editor_person_passives.json"
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	var back: Dictionary = {}
	if loaded:
		for row: Dictionary in saved.data.persons:
			if row.id == "escort":
				back = row
	_check(loaded and back.get("battle_passives") == [passive] and back.get("battle_skill") == spear,
		"保存と再読込で常に効く技の一覧が残る")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# 常に効く技を選び直して外すと、欄ごと消える。
	var list := dialog.find_child("SkillList", true, false) as ItemList
	for i in list.item_count:
		if list.get_item_metadata(i) == passive:
			await _click_item(list, i)
	await _settle()
	if _check(dialog._active == passive, "常に効く技を選び直す"):
		await _click(_button(dialog, "割り当てを外す"))
		_check(not person.has("battle_passives") and person.get("battle_skill") == spear,
			"「割り当てを外す」で常に効く技だけ外し、空の欄を書かない")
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
	print("人材の常に効く技の割り当て　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
