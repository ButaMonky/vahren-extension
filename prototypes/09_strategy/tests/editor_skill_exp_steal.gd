# #1362 成長④：スキルエディターの「当てるたびに奪う経験値」（exp_steal）の欄を、実際のマウスとキーの入力で操作する。
#   入力した値が技に入る・0 に戻すと欄を書かない・保存と再読込で残る・槍突きにも出て回復技には出ない。
# 使い方：godot --path . --script res://tests/editor_skill_exp_steal.gd（描画が要るので --headless を付けない）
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
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await _settle()
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	await _settle()
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "追尾弾を追加"), "追尾弾を追加する"):
		_finish()
		return
	await _settle()
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var field := dialog.find_child("SkillExpSteal", true, false) as SpinBox
	if not _check(field != null and field.is_visible_in_tree(), "奪う経験値の欄が見える"):
		_finish()
		return
	_check(field.value == 0.0 and not skill.has("exp_steal"), "最初は 0 で、技に欄を書かない")
	await _type_into(field, "12.5")
	_check(is_equal_approx(float(skill.get("exp_steal", 0.0)), 12.5) and Skill.valid(skill),
		"クリックして 12.5 と入力すると技の exp_steal が 12.5 になる（%s）" % str(skill.get("exp_steal")))
	var path := "user://exp-steal-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	_check(loaded and is_equal_approx(float(saved.data.battle_skills[id].get("exp_steal", 0.0)), 12.5),
		"保存と再読込で奪う量が残る")
	var applied := Skill.apply({"name": "弓", "hp": 10, "atk": 3}, skill)
	_check(is_equal_approx(float(applied.get("exp_steal", 0.0)), 12.5), "戦闘の兵種へ exp_steal が渡る")
	field = dialog.find_child("SkillExpSteal", true, false) as SpinBox
	await _type_into(field, "0")
	_check(not skill.has("exp_steal"), "0 を入力すると欄を消し、従来と同じ保存に戻る")
	# 槍突き（命中する技）には出て、回復には出ない。
	_press(dialog, "槍突きを追加")
	await _settle()
	_check(dialog.find_child("SkillExpSteal", true, false) != null, "槍突きにも奪う経験値の欄がある")
	var bad := Skill.homing_shot("検査")
	bad.exp_steal = -1
	_check(not Skill.valid(bad), "負の奪う量は保存できない")
	bad.exp_steal = Skill.EXP_STEAL_MAX + 1.0
	_check(not Skill.valid(bad), "上限を超える奪う量は保存できない")
	editor.queue_free()
	await process_frame
	_finish()


# 欄の文字の部分を実際にクリックし、全部選んで文字を打ち、Enter で確定する。
func _type_into(spin: SpinBox, text: String) -> void:
	var line := spin.get_line_edit()
	var scroll := spin.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(spin)
		await _settle()
	var at := line.get_global_rect().get_center()
	# 埋め込みの窓の中なら、窓の位置を足して画面の座標にする。
	var window := line.get_window()
	if window != root:
		at += Vector2(window.position)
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
	var enter := InputEventKey.new()
	enter.pressed = true
	enter.keycode = KEY_ENTER
	root.push_input(enter, true)
	var release := enter.duplicate() as InputEventKey
	release.pressed = false
	root.push_input(release, true)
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
	print("奪う経験値の欄　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
