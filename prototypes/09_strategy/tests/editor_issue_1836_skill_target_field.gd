# #1836：技の編集画面の「対象の選び方」（範囲の技・回復の技の target）の欄を、実際のマウスとキーの入力で操作する。
#   範囲の技・回復の技に欄が出ること、欄を変えると target を書くこと、「今までどおり」で target を消すこと、
#   保存と再読込で同じ値に戻ること、手書きの扇の target を書き換えないこと、ほかの技（槍突き・補助）の欄が変わらないことを確かめる。
# 使い方：xvfb-run -a -s "-screen 0 1920x1080x24" godot --audio-driver Dummy --path . --script res://tests/editor_issue_1836_skill_target_field.gd
#   描画が要るので --headless を付けない。環境変数 SKILL_TARGET_SHOT に PNG の場所を書くと、途中の画面を保存する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Field := preload("res://scripts/strategy/combat_skill_target_field.gd")

const FAN := {"shape": "fan", "radius": 3.0, "angle": 90.0}

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var effects := Loader.effects_for(data)
	if not _check(data.persons.size() >= 2, "人材が2人以上ある"):
		_finish()
		return
	# 手書きの扇の対象を持つ範囲の技を、最初から作品に入れておく。
	data["battle_skills"] = {"fan_area": Skill.area_burst("扇の炎").merged({"target": FAN.duplicate(true)}, true)}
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

	# ---------- 範囲の技 ----------
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button_with(dialog, "範囲技を追加"))
	var area_id: String = dialog._active
	var area: Dictionary = skills.get(area_id, {})
	if not _check(area.get("kind") == "area_burst", "範囲技が増えて選ばれる（%s）" % area_id):
		_finish()
		return
	var mode := dialog.find_child("SkillTargetMode", true, false) as OptionButton
	_check(mode != null and mode.is_visible_in_tree() and mode.selected == Field.UNSET and not area.has("target"),
		"範囲の技に「対象の選び方」が見え、最初は「今までどおり」で target を書かない")
	_check(not (dialog.find_child("SkillTargetBase", true, false) as Control).is_visible_in_tree(),
		"「今までどおり」のうちは細かい欄が隠れている")
	await _choose(mode, Field.SET)
	_check(area.get("target") == {}, "「指定する」を選ぶと空の target（既定）を書く（%s）" % [area.get("target")])
	var pick := dialog.find_child("SkillTargetPick", true, false) as OptionButton
	await _choose(pick, Field._meta_index(pick, "nearest"))
	var count := dialog.find_child("SkillTargetCount", true, false) as SpinBox
	_check(count.is_visible_in_tree() and area.target == {"pick": "nearest"}, "選び方「近い順」で人数の欄が出る（%s）" % [area.target])
	await _type_into(count, "2")
	await _type_into(dialog.find_child("SkillTargetRadius", true, false) as SpinBox, "1.5")
	await _click(dialog.find_child("SkillTargetRole_building", true, false) as Control)
	_check(area.target == {"pick": "nearest", "count": 2, "radius": 1.5, "roles": ["leader", "troop"]},
		"人数・半径・役割の入力が target に入る（%s）" % [area.target])
	var base := dialog.find_child("SkillTargetBase", true, false) as OptionButton
	await _choose(base, Field._meta_index(base, "mark"))
	var mark := dialog.find_child("SkillTargetBaseMark", true, false) as LineEdit
	var problem := dialog.find_child("SkillTargetProblem", true, false) as Label
	_check(mark.is_visible_in_tree() and not problem.text.is_empty(), "基準を目印にすると名前の欄と、空の名前の案内が出る")
	await _type_text(mark, "石碑")
	_check(area.target.get("base") == "mark" and area.target.get("base_mark") == "石碑" and problem.text.is_empty()
		and Skill.valid(area, effects), "目印の名前を打つと正しい技になる（%s）" % [area.target])
	var shot := OS.get_environment("SKILL_TARGET_SHOT")
	if not shot.is_empty():
		await _settle()
		root.get_texture().get_image().save_png(shot)

	# ---------- 回復の技 ----------
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button_with(dialog, "回復を追加"))
	var heal_id: String = dialog._active
	var heal: Dictionary = skills.get(heal_id, {})
	mode = dialog.find_child("SkillTargetMode", true, false) as OptionButton
	_check(heal.get("kind") == "ally_heal" and mode != null and mode.is_visible_in_tree() and mode.selected == Field.UNSET,
		"回復の技にも「対象の選び方」が見え、最初は「今までどおり」")
	await _choose(mode, Field.SET)
	pick = dialog.find_child("SkillTargetPick", true, false) as OptionButton
	await _choose(pick, Field._meta_index(pick, "hurt"))
	await _click(dialog.find_child("SkillTargetSelf", true, false) as Control)
	await _type_into(dialog.find_child("SkillTargetHpBelow", true, false) as SpinBox, "60")
	_check(heal.target == {"pick": "hurt", "include_self": false, "hp_below": 60.0} and Skill.valid(heal, effects),
		"回復の選び方・自分・体力の割合が target に入る（%s）" % [heal.target])
	_check(dialog.find_child("SkillTargetPreviewNote", true, false).is_visible_in_tree(), "下見が今までの選び方のままだと知らせる")

	# ---------- 消す ----------
	var cleared_id := heal_id
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button_with(dialog, "回復を追加"))
	var plain_id: String = dialog._active
	await _click_item(dialog.find_child("SkillList", true, false) as ItemList, skills.keys().find(area_id))
	_check(dialog._active == area_id, "一覧のクリックで範囲の技に戻る")
	mode = dialog.find_child("SkillTargetMode", true, false) as OptionButton
	pick = dialog.find_child("SkillTargetPick", true, false) as OptionButton
	_check(mode.selected == Field.SET and Field._meta_index(pick, "nearest") == pick.selected
		and is_equal_approx((dialog.find_child("SkillTargetRadius", true, false) as SpinBox).value, 1.5),
		"選び直すと入れた値が欄に出る")

	# ---------- 保存と再読込 ----------
	var path := "user://issue-1836-editor-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	var back: Dictionary = saved.data.get("battle_skills", {}) if loaded else {}
	_check(loaded and _same(back.get(area_id, {}).get("target"), {"pick": "nearest", "count": 2, "radius": 1.5,
		"roles": ["leader", "troop"], "base": "mark", "base_mark": "石碑"}), "保存と再読込で範囲の技の target が残る（%s %s）"
		% [editor.doc.problem, back.get(area_id, {}).get("target")])
	_check(loaded and _same(back.get(heal_id, {}).get("target"), {"pick": "hurt", "include_self": false, "hp_below": 60}),
		"保存と再読込で回復の技の target が残る（%s）" % [back.get(heal_id, {}).get("target")])
	_check(loaded and not back.get(plain_id, {}).has("target") and _same(back.get("fan_area", {}).get("target"), FAN),
		"書かなかった技には target が無く、手書きの扇はそのまま")

	# 「今までどおり」に戻すと消える。
	await _click_item(dialog.find_child("SkillList", true, false) as ItemList, skills.keys().find(cleared_id))
	await _choose(dialog.find_child("SkillTargetMode", true, false) as OptionButton, Field.UNSET)
	_check(not skills[cleared_id].has("target") and not (dialog.find_child("SkillTargetPick", true, false) as Control).is_visible_in_tree(),
		"「今までどおり」に戻すと target を消し、細かい欄が隠れる")
	path = "user://issue-1836-editor-clear-%d.json" % Time.get_ticks_usec()
	saved = Editor.Document.new()
	loaded = editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	_check(loaded and not saved.data.battle_skills.get(cleared_id, {}).has("target"), "消した target は保存にも残らない")

	# ---------- 手書きの扇 ----------
	await _click_item(dialog.find_child("SkillList", true, false) as ItemList, skills.keys().find("fan_area"))
	mode = dialog.find_child("SkillTargetMode", true, false) as OptionButton
	_check(dialog._active == "fan_area" and mode.get_item_text(mode.selected) == "詳細（データで設定）"
		and not (dialog.find_child("SkillTargetPick", true, false) as Control).is_visible_in_tree(),
		"手書きの扇は「詳細（データで設定）」と出て、細かい欄は隠れる")
	await _type_into(dialog.find_child("SkillRadius", true, false) as SpinBox, "2.75")
	_check(skills.fan_area.target == FAN, "ほかの欄を直しても扇の target はそのまま（%s）" % [skills.fan_area.target])

	# ---------- ほかの技 ----------
	for row: Array in [["槍突きを追加", "spear_"], ["補助を追加", "buff_"], ["追尾弾を追加", "homing_"]]:
		await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
		await _click(_button_with(dialog, row[0]))
		var names := _named_fields(dialog)
		_check(String(dialog._active).begins_with(row[1]) and not names.any(func(n: String) -> bool: return n.begins_with("SkillTarget"))
			and skills[dialog._active].has("target") == (row[1] == "buff_"),
			"%sの欄に「対象の選び方」は出ない（%s）" % [row[0].trim_suffix("を追加"), names])
	editor.queue_free()
	await process_frame
	_finish()


# 実際の入力で、文字の欄をクリックして打つ。
func _type_text(line: LineEdit, text: String) -> void:
	await _reveal(line)
	await _click_at(_screen_point(line, line.get_global_rect().get_center()))
	line.select_all()
	for c in text:
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = c.unicode_at(0)
		root.push_input(key, true)
		var up := key.duplicate() as InputEventKey
		up.pressed = false
		root.push_input(up, true)
	await _settle()


# JSON を通ると整数が小数になるので、数は値で比べる。
func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	return a == b


# 右側の欄で、名前の付いた入力部品の名前を並べて返す。
func _named_fields(dialog: Node) -> Array:
	var names := []
	var scroll := dialog.find_child("SkillSettingsScroll", true, false)
	for node: Node in scroll.find_children("Skill*", "Control", true, false):
		if node is Range or node is BaseButton:
			if not names.has(String(node.name)):
				names.append(String(node.name))
	names.sort()
	return names


func _button_with(parent: Node, label: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			return button
	return null


# 部品の真ん中を、実際のマウスで押して離す。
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
	print("技の対象の選び方の欄（画面、#1836）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
