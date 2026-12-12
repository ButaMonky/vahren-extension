# #1608 合図 H5a：スキルエディターの「常に効く技を追加」と合図の部品を、実際のマウスとキーの入力で操作する。
#   常に効く技を足す → 合図の行を足す → 合図の一覧を下矢印と Enter で選ぶ → 条件の欄が合図に合わせて変わる →
#   名前と Lua を打つ → 保存と再読込で hooks が残る。攻撃の技にも合図の行を足せて、消すと欄を書かない。
# 使い方：godot --path . --script res://tests/editor_skill_hooks.gd（描画が要るので --headless を付けない）
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")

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
	var opener := dialog.find_child("SkillAddMenu", true, false) as Button
	await _click(opener)
	var choice := dialog.find_child("SkillAddPassive", true, false) as Button
	if not _check(choice != null and choice.is_visible_in_tree(), "「技を追加 ▾」をクリックすると「常に効く技を追加」が見える"):
		_finish()
		return
	await _click(choice)
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills.get(id, {})
	_check(skill.get("kind") == "passive" and (skill.get("hooks", []) as Array).size() == 1 and Skill.valid(skill),
		"クリックで常に効く技ができ、合図が1つ入っていて正しい技（%s）" % id)
	_check(dialog.find_child("SkillPassiveAbout", true, false) != null and dialog.find_child("SkillPreview", true, false) == null,
		"常に効く技には攻撃の欄と下見を出さない")
	var remove := _row(dialog, 0).find_child("SkillHookRemove", true, false) as Button
	_check(remove != null and remove.disabled, "常に効く技の最後の合図は消せない")
	await _click(dialog.find_child("SkillHookAdd", true, false) as Control)
	_check((skill.hooks as Array).size() == 2 and _row(dialog, 1) != null, "「＋ 合図を足す」で2行目ができる")
	# 2行目の合図を、一覧を開いて下矢印と Enter で「体力が○％を切った」にする。開いた一覧はどの行も選んでいない
	#   ので、下矢印1回目で先頭の行（watch から呼ぶだけ）へ移る。
	var on := _row(dialog, 1).find_child("SkillHookOn", true, false) as OptionButton
	await _click(on)
	for i in _item(on, "hp_below") + 1:
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	var second: Dictionary = skill.hooks[1]
	_check(Hooks.resolve(second.get("on", "")) == "hp_below" and int(second.get("percent", 0)) == 50,
		"下矢印と Enter で「体力が○％を切った」を選ぶと、体力の％が 50 で入る（%s）" % str(second))
	_check(_row(dialog, 1).find_child("SkillHookPercent", true, false) != null
		and _row(dialog, 1).find_child("SkillHookArea", true, false) == null, "条件の欄は体力の％だけが出る")
	await _type_into(_row(dialog, 1).find_child("SkillHookPercent", true, false) as Control, "30")
	_check(int(second.get("percent", 0)) == 30, "体力の％を 30 にできる")
	# 区域に入った：％の欄が消え、区域の名前の欄が出る。
	on = _row(dialog, 1).find_child("SkillHookOn", true, false) as OptionButton
	await _click(on)
	for i in _item(on, "area_enter") + 1:
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(Hooks.resolve(second.get("on", "")) == "area_enter" and not second.has("percent") and second.get("area") == "区域1"
		and _row(dialog, 1).find_child("SkillHookArea", true, false) != null
		and _row(dialog, 1).find_child("SkillHookPercent", true, false) == null,
		"区域に入ったにすると、％を外して区域の名前の欄が出る（%s）" % str(second))
	await _type_into(_row(dialog, 1).find_child("SkillHookArea", true, false) as Control, "gate")
	await _type_into(_row(dialog, 1).find_child("SkillHookName", true, false) as Control, "guard")
	await _type_into(_row(dialog, 1).find_child("SkillHookTimes", true, false) as Control, "2")
	_check(second.get("area") == "gate" and second.get("name") == "guard" and int(second.get("times", 0)) == 2,
		"区域・名前・回数を打てる（%s）" % str(second))
	# Lua の窓で本文を打ち、保存ボタンをクリックする。
	await _click(_row(dialog, 1).find_child("SkillHookLua", true, false) as Control)
	var lua_dialog := dialog.find_child("SkillHookLuaDialog", true, false) as ConfirmationDialog
	if _check(lua_dialog != null and lua_dialog.visible, "Lua… をクリックすると合図の Lua の窓が開く"):
		var source := lua_dialog.find_child("SkillHookLuaSource", true, false) as CodeEdit
		await _click(source)
		source.select_all()
		await _type("exp_add(hook_unit(), 3)")
		_check(lua_dialog.find_child("LuaSourceReference", true, false) != null, "窓に Lua関数一覧 のボタンがある")
		await _click(lua_dialog.get_ok_button())
		_check(second.get("lua") == "exp_add(hook_unit(), 3)" and (not is_instance_valid(lua_dialog) or not lua_dialog.visible),
			"保存をクリックすると本文が入り、窓が閉じる（%s）" % str(second.get("lua")))
	_check(Skill.valid(skill) and String((dialog.find_child("SkillHooksProblem", true, false) as Label).text).is_empty(),
		"できた常に効く技は正しく、誤りの表示が無い")
	var path := "user://skill-hooks-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	var back: Dictionary = saved.data.battle_skills.get(id, {}) if loaded else {}
	_check(loaded and back.get("kind") == "passive" and (back.get("hooks", []) as Array).size() == 2
		and back.hooks[1].get("area") == "gate" and back.hooks[1].get("lua") == "exp_add(hook_unit(), 3)" and Skill.valid(back),
		"保存と再読込で hooks が残る")
	# 攻撃の技（槍突き）にも合図の行を足せる。消すと欄を書かない。
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	var spear_button: Button = null
	for button: Button in dialog.find_children("*", "Button", true, false):
		if button.text == "槍突きを追加":
			spear_button = button
	await _click(spear_button)
	var spear: Dictionary = editor.doc.data.battle_skills.get(dialog._active, {})
	_check(spear.get("kind") != "passive" and not spear.has("hooks") and dialog.find_child("SkillHookAdd", true, false) != null,
		"槍突きにも合図の部品があり、最初は欄を書かない")
	await _click(dialog.find_child("SkillHookAdd", true, false) as Control)
	_check((spear.get("hooks", []) as Array).size() == 1 and Skill.valid(spear), "槍突きに合図を足しても正しい技")
	await _click(_row(dialog, 0).find_child("SkillHookRemove", true, false) as Control)
	_check(not spear.has("hooks") and Skill.valid(spear), "合図を消すと hooks の欄を書かない")
	editor.queue_free()
	await process_frame
	_finish()


func _item(options: OptionButton, id: String) -> int:
	for i in options.item_count:
		if options.get_item_metadata(i) == id:
			return i
	return -1


func _row(dialog: Node, index: int) -> Node:
	return dialog.find_child("SkillHookRow%d" % index, true, false)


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
	print("合図の部品　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
