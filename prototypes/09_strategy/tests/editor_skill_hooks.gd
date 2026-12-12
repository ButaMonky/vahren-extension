# #1608 段階 H5：スキルエディターの「合図」の欄を、実際のマウスとキーの入力で操作する。
#   「技を追加 ▾」→「常に効く技を追加」、「＋ 合図を足す」、合図の一覧を下矢印キーと Enter で「攻撃を受けた」にする、
#   「Lua」ボタンで本文を打って保存、合図に合わせた条件の欄の出し分け、攻撃の技（槍突き）にも合図の行を足せること、
#   保存して開き直しても hooks が残ること、合図の欄が無い技を壊さないことを確かめる。
# 使い方：godot --path . --script res://tests/editor_skill_hooks.gd（描画が要るので --headless を付けない）
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data["battle_skills"] = {"base_spear": Skill.spear("基本の槍")}
	var editor := Editor.new()
	editor.initial_data = data
	root.add_child(editor)
	await _settle()
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	await _settle()
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var skills: Dictionary = editor.doc.data.battle_skills

	# 「技を追加 ▾」→「常に効く技を追加」を実際にクリックする。
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	var add := dialog.find_child("SkillAddPassive", true, false) as Button
	_check(add != null and add.is_visible_in_tree() and add.text == "常に効く技を追加", "追加の一覧に「常に効く技を追加」が出る")
	await _click(add)
	var id: String = dialog._active
	var skill: Dictionary = skills.get(id, {})
	if not _check(id.begins_with("passive_") and skill.get("kind") == "passive" and skill.get("hooks", []).size() == 1, "常に効く技が増えて選ばれる（%s）" % id):
		_finish()
		return
	_check(dialog.find_child("SkillPreview", true, false) == null and dialog.find_child("SkillReach", true, false) == null
		and dialog.find_child("HookRow0", true, false) != null, "攻撃の欄は無く、合図の行が1つ出る")

	# 合図の行を足し、一覧を下矢印キーと Enter で「攻撃を受けた」にする。
	await _click(dialog.find_child("HookAdd", true, false) as Control)
	var hooks: Array = skill.hooks
	_check(hooks.size() == 2 and dialog.find_child("HookOn1", true, false) != null, "「＋ 合図を足す」で2行目が出る")
	var pick := dialog.find_child("HookOn1", true, false) as OptionButton
	_check(pick.get_item_text(0) == "（watch から呼ぶだけ）" and pick.get_item_text(3) == "攻撃を受けた", "一覧に日本語の名前と「（watch から呼ぶだけ）」がある")
	await _choose(pick, 3)
	_check(hooks[1].on == "attacked" and not dialog.find_child("HookConditions1", true, false).visible, "「攻撃を受けた」を選ぶと on が attacked で、条件の欄は出ない")

	# Lua ボタンで本文を打って保存する。
	await _click(dialog.find_child("HookLua1", true, false) as Control)
	var hook_dialog := dialog.find_child("SkillHookLuaDialog", true, false) as ConfirmationDialog
	if not _check(hook_dialog != null and hook_dialog.title.ends_with("の合図のLua"), "「合図のLua」の見出しの画面が開く"):
		_finish()
		return
	var source := hook_dialog.find_child("SkillHookLuaSource", true, false) as CodeEdit
	await _click_at(_screen_point(source, source.get_global_rect().get_center()))
	source.select_all()
	_type("exp_add(hook_unit(), 5)")
	await _settle()
	_check(source.text == "exp_add(hook_unit(), 5)", "本文を本物のキー入力で打てる（%s）" % source.text)
	await _click(hook_dialog.get_ok_button())
	_check(hooks[1].lua == "exp_add(hook_unit(), 5)" and (not is_instance_valid(hook_dialog) or hook_dialog.is_queued_for_deletion()), "保存で hooks の本文になる")

	# 条件の欄は合図に合わせて出し分ける。
	pick = dialog.find_child("HookOn1", true, false) as OptionButton
	await _choose(pick, 7)
	_check(hooks[1].on == "hp_below" and hooks[1].percent == 30 and dialog.find_child("HookPercent1", true, false) != null
		and not hooks[1].has("name"), "「体力が○％を切った」で％の欄が出る")
	await _type_into(dialog.find_child("HookPercent1", true, false) as SpinBox, "45")
	_check(hooks[1].percent == 45, "％を45にできる")
	pick = dialog.find_child("HookOn1", true, false) as OptionButton
	await _choose(pick, 8)
	_check(hooks[1].on == "status_added" and not hooks[1].has("percent") and dialog.find_child("HookStatus1", true, false) != null
		and dialog.find_child("HookPercent1", true, false) == null, "「状態が付いた」で状態の欄に替わり、％は消える")
	pick = dialog.find_child("HookOn1", true, false) as OptionButton
	await _choose(pick, 10)
	_check(hooks[1].on == "area_enter" and dialog.find_child("HookArea1", true, false) != null
		and "area" not in hooks[1] and dialog.find_child("SkillHookProblem", true, false).text.contains("条件"), "「区域に入った」で区域の欄が出て、空のあいだは知らせる")
	await _click(dialog.find_child("HookArea1", true, false) as Control)
	_type("門前")
	await _settle()
	_check(hooks[1].get("area") == "門前" and Skill.valid(skill), "区域の名前を打つと正しい技になる")
	pick = dialog.find_child("HookOn1", true, false) as OptionButton
	await _choose(pick, 12)
	_check(hooks[1].on == "touch" and hooks[1].distance == 0.5 and hooks[1].side == "enemy"
		and dialog.find_child("HookDistance1", true, false) != null and dialog.find_child("HookPeer1", true, false) != null
		and not dialog.find_child("HookOrigin1", true, false).visible, "「触れた」で距離と相手の欄が出る")
	await _choose(dialog.find_child("HookPeer1", true, false) as OptionButton, 3)
	_check(hooks[1].get("same_origin") == true and not hooks[1].has("side"), "相手を「同じ人物の別のユニット」にできる")
	pick = dialog.find_child("HookOn1", true, false) as OptionButton
	await _choose(pick, 0)
	_check(not hooks[1].has("on") and String(hooks[1].get("name", "")) != "" and Skill.valid(skill), "「watch から呼ぶだけ」にすると名前が付く")
	var name_field := dialog.find_child("HookName1", true, false) as LineEdit
	await _click(name_field)
	name_field.select_all()
	_type("時戻し")
	await _settle()
	_check(hooks[1].name == "時戻し", "名前を打てる")
	await _type_into(dialog.find_child("HookTimes1", true, false) as SpinBox, "2")
	await _type_into(dialog.find_child("HookSeconds1", true, false) as SpinBox, "30")
	_check(hooks[1].times == 2 and is_equal_approx(float(hooks[1].seconds), 30.0), "回数と秒数を打てる")
	pick = dialog.find_child("HookOn1", true, false) as OptionButton
	await _choose(pick, 3)
	_check(hooks[1].on == "attacked" and Skill.valid(skill), "「攻撃を受けた」へ戻すと、条件が消えて正しい技")

	# 削除。
	await _click(dialog.find_child("HookDelete0", true, false) as Control)
	_check(hooks.size() == 1 and hooks[0].on == "attacked" and dialog.find_child("HookRow1", true, false) == null, "削除で行が減る")
	await _click(dialog.find_child("HookAdd", true, false) as Control)

	# 攻撃の技にも合図の行を足せる。
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button_with(dialog, "槍突きを追加"))
	var spear: Dictionary = skills.get(dialog._active, {})
	_check(spear.get("kind") == "fixed_strike" and not spear.has("hooks") and dialog.find_child("HookAdd", true, false) != null,
		"槍突きにも「＋ 合図を足す」があり、足すまで hooks は無い")
	await _click(dialog.find_child("HookAdd", true, false) as Control)
	_check(spear.get("hooks", []).size() == 1 and dialog.find_child("SkillReach", true, false) != null, "槍突きに合図の行を足せて、攻撃の欄はそのまま")
	await _click(dialog.find_child("HookDelete0", true, false) as Control)
	_check(not spear.has("hooks") and Skill.valid(spear), "全部消すと hooks の欄ごとなくなる")

	# 保存して開き直す。
	var file := "user://skill-hooks-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	var roundtrip := editor.doc.save(file) == OK and reopened.open(file) == OK
	var problem: String = editor.doc.problem
	DirAccess.remove_absolute(file)
	if not _check(roundtrip, "保存して開き直す（%s）" % problem):
		_finish()
		return
	var back: Dictionary = reopened.data.battle_skills.get(id, {})
	_check(back.kind == "passive" and back.hooks.size() == 2 and back.hooks[0].on == "attacked"
		and back.hooks[0].lua == "exp_add(hook_unit(), 5)" and Skill.valid(back), "開き直しても hooks が残る")
	editor.queue_free()
	await process_frame
	_finish()


# 打つ。1文字ずつ本物のキー入力として流す。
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


func _button_with(parent: Node, label: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			return button
	return null


func _click(control: Control) -> void:
	if control == null:
		_check(false, "押す部品が見つかる")
		return
	await _reveal(control)
	await _click_at(_screen_point(control, control.get_global_rect().get_center()))


func _click_item(list: ItemList, index: int) -> void:
	await _reveal(list)
	var rect := list.get_item_rect(index)
	await _click_at(_screen_point(list, list.get_global_rect().position + rect.get_center()))


# 選択の部品をクリックして一覧を開き、上下キーで項目まで動かして Enter で決める。
func _choose(option: OptionButton, index: int) -> void:
	await _click(option)
	var popup := option.get_popup()
	if not popup.visible:
		_check(false, "%s の一覧が開く" % option.name)
		return
	var guard := 0
	while popup.get_focused_item() != index and guard < 40:
		_key(KEY_DOWN if popup.get_focused_item() < index else KEY_UP)
		await process_frame
		guard += 1
	_key(KEY_ENTER)
	await _settle()


# 実際の入力で、欄の文字の部分をクリックし、全部選んで打ち、Enter で確定する。
func _type_into(spin: SpinBox, text: String) -> void:
	var line := spin.get_line_edit()
	await _reveal(spin)
	await _click_at(_screen_point(line, line.get_global_rect().get_center()))
	line.select_all()
	for c in text:
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = c.unicode_at(0)
		key.keycode = OS.find_keycode_from_string(c)
		root.push_input(key, true)
		var up := key.duplicate() as InputEventKey
		up.pressed = false
		root.push_input(up, true)
	_key(KEY_ENTER)
	await _settle()


func _reveal(control: Control) -> void:
	var scroll := control.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(control)
		await _settle()


# 埋め込みの窓の中なら、窓の位置を足して画面の座標にする。
func _screen_point(control: Control, at: Vector2) -> Vector2:
	var window := control.get_window()
	if window != root:
		at += Vector2(window.position)
	return at


func _click_at(at: Vector2) -> void:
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


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = code
	root.push_input(key, true)
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	root.push_input(release, true)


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
	print("合図の欄　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
