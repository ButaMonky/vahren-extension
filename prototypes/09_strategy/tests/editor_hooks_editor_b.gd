# #1677 合図 H5b：状態の画面の「踏みとどまる」と、常に効く技の「常にかかる状態」の行を、実際のマウスの入力で操作する。
#   状態の画面：「踏みとどまる」をクリックすると endure: true、もう一度で欄を消す。
#   技の画面：常に効く技に「常にかかる状態」の行を足す → 状態が入り正しい技 → 合図を全部消しても正しい →
#   状態の行を消すと合図が1つ戻る → 保存と再読込で statuses が残る。
# 使い方：godot --path . --script res://tests/editor_hooks_editor_b.gd（描画が要るので --headless を付けない）
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EffectWindow := preload("res://scripts/strategy/scenario_effect_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	# 状態の画面の「踏みとどまる」。
	var scenario := {"effect_defs": {"last": {"name": "踏みとどまる", "duration_sec": 1.0}}}
	var window := EffectWindow.new()
	window.scenario = scenario
	root.add_child(window)
	window.popup_centered_clamped(Vector2i(820, 620), 0.85)
	await _settle()
	var list := window.find_child("ScenarioEffectList", true, false) as ItemList
	list.select(0)
	list.item_selected.emit(0)
	await _settle()
	var endure := window.find_child("ScenarioEffect_endure", true, false) as CheckBox
	_check(endure != null and not endure.button_pressed and not scenario.effect_defs.last.has("endure"),
		"状態の画面に「踏みとどまる」があり、最初は外れていて欄を書かない")
	await _click(endure)
	_check(scenario.effect_defs.last.get("endure") == true, "クリックすると endure: true で保存する")
	await _click(window.find_child("ScenarioEffect_endure", true, false) as Control)
	_check(not scenario.effect_defs.last.has("endure"), "もう一度クリックすると endure の欄を消す")
	window.queue_free()
	await _settle()

	# 技の画面の「常にかかる状態」。
	var editor := Editor.new()
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data["effect_defs"] = {"last": {"name": "踏みとどまる", "duration_sec": 1.0, "endure": true}}
	editor.initial_data = data
	root.add_child(editor)
	await _settle()
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	await _settle()
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(dialog.find_child("SkillAddPassive", true, false) as Control)
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills.get(id, {})
	var effects: Dictionary = Loader.effects_for(editor.doc.data)
	var add := dialog.find_child("SkillPassiveStatusAdd", true, false) as Button
	_check(add != null and not add.disabled and not skill.has("statuses"),
		"常に効く技に「＋ 常にかかる状態を足す」があり、最初は欄を書かない")
	await _click(add)
	await _settle()
	_check((skill.get("statuses", []) as Array).size() == 1 and Skill.buff_status_known(String(skill.statuses[0].get("id", "")), effects)
		and Skill.valid(skill, effects) and dialog.find_child("SkillPassiveStatus0", true, false) != null,
		"クリックで状態の行ができ、続く時間のある状態が入って正しい技（%s）" % str(skill.get("statuses")))
	# 状態の一覧を開き、下矢印と Enter で作品の「踏みとどまる」を選ぶ。
	var pick := dialog.find_child("SkillPassiveStatusId", true, false) as OptionButton
	await _click(pick)
	for i in _item(pick, "last") + 1:
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(skill.statuses[0].get("id") == "last" and Skill.valid(skill, effects), "一覧から「踏みとどまる」を選べる")
	var stacks := dialog.find_child("SkillPassiveStatusStacks", true, false) as SpinBox
	await _type_into(stacks, "2")
	_check(int(skill.statuses[0].get("stacks", 0)) == 2 and Skill.valid(skill, effects), "重ね数を 2 にできる")
	await _type_into(dialog.find_child("SkillPassiveStatusStacks", true, false) as Control, "1")
	_check(not skill.statuses[0].has("stacks"), "重ね数を 1 に戻すと欄を書かない")
	var remove_hook := _hook_row(dialog, 0).find_child("SkillHookRemove", true, false) as Button
	_check(remove_hook != null and not remove_hook.disabled, "状態があれば最後の合図も消せる")
	await _click(remove_hook)
	await _settle()
	_check(not skill.has("hooks") and Skill.valid(skill, effects), "合図を全部消しても状態だけの正しい技（%s）" % str(skill))
	var path := "user://hooks-editor-b-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	var back: Dictionary = saved.data.battle_skills.get(id, {}) if loaded else {}
	_check(loaded and back.get("statuses") == [{"id": "last"}] and not back.has("hooks")
		and Skill.valid(back, Loader.effects_for(saved.data)), "保存と再読込で statuses が残る")
	await _click(dialog.find_child("SkillPassiveStatusRemove", true, false) as Control)
	await _settle()
	_check(not skill.has("statuses") and (skill.get("hooks", []) as Array).size() == 1 and Skill.valid(skill, effects),
		"状態の行を消すと、合図が1つ戻って正しい技のまま（%s）" % str(skill))
	editor.queue_free()
	await process_frame
	_finish()


func _item(options: OptionButton, id: String) -> int:
	for i in options.item_count:
		if options.get_item_metadata(i) == id:
			return i
	return -1


func _hook_row(dialog: Node, index: int) -> Node:
	var row := dialog.find_child("SkillHookRow%d" % index, true, false)
	return row if row != null else Node.new()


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
	print("合図の画面B　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
