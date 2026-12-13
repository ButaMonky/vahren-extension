# #1383 成長⑤c：スキルエディターの補助の技（ally_buff）の欄を、実際のマウスとキーの入力で操作する。
#   「技を追加 ▾」→「補助を追加」、4種の対象、範囲・人材・状態・重ね数・待ち時間・自分にも、保存と再読込、
#   手書きの扇の対象を書き換えないこと、回復・槍突きの欄が変わらないことを確かめる。
# 使い方：godot --path . --script res://tests/editor_ally_buff_skill.gd（描画が要るので --headless を付けない）
#   環境変数 ALLY_BUFF_SHOT に PNG の場所を書くと、途中の画面を保存する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

const AROUND_ALL := {"shape": "circle"}
const AROUND_ONE := {"shape": "circle", "skip_affected": true, "pick": "nearest", "count": 1}
const EVERYONE := {"shape": "all"}
const FAN := {"shape": "fan", "radius": 5.0, "angle": 90.0, "include_self": false}

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var effects := Loader.effects_for(data)
	var choices := Skill.on_hit_effect_ids(effects)
	if not _check(choices.size() >= 2 and data.persons.size() >= 3, "続く時間のある状態が2つ以上、人材が3人以上ある"):
		_finish()
		return
	# 手書きの扇の対象を持つ補助の技を、最初から作品に入れておく。
	data["battle_skills"] = {"fan_buff": {"name": "扇の加護", "kind": "ally_buff", "reach": 4.0, "cooldown": 12.0,
		"status": choices[0], "target": FAN.duplicate(true)}}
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

	# 「技を追加 ▾」→「補助を追加」を実際にクリックする。
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	var add := dialog.find_child("SkillAddBuff", true, false) as Button
	_check(add != null and add.is_visible_in_tree() and add.text == "補助を追加", "追加の一覧に「補助を追加」が出る")
	await _click(add)
	var id: String = dialog._active
	var skill: Dictionary = skills.get(id, {})
	if not _check(id.begins_with("buff_") and skill.get("kind") == "ally_buff", "補助の技が増えて選ばれる（%s）" % id):
		_finish()
		return
	var target := dialog.find_child("SkillBuffTarget", true, false) as OptionButton
	var radius := dialog.find_child("SkillBuffRadius", true, false) as SpinBox
	var person := dialog.find_child("SkillBuffPerson", true, false) as OptionButton
	_check(target != null and target.is_visible_in_tree() and target.selected == 0, "対象の欄が見え、最初は「範囲内の味方全員」")
	_check(radius != null and radius.is_visible_in_tree() and person != null and not person.is_visible_in_tree(),
		"範囲の欄は見え、人材の欄は隠れている")
	_check(dialog.find_child("SkillPreview", true, false) != null and dialog.find_child("SkillExpSteal", true, false) == null
		and dialog.find_child("SkillFriendlyFire", true, false) == null and dialog.find_child("SkillOnHitEffect", true, false) == null,
		"下見があり、攻撃用の欄（奪う経験値・味方への当たり方・命中で付く状態）は出ない")

	# 4種の対象を順に選ぶ。
	await _choose(target, 1)
	_check(skill.target == AROUND_ONE, "「範囲内の味方1人」で %s になる（%s）" % [AROUND_ONE, skill.target])
	await _type_into(radius, "7.5")
	_check(is_equal_approx(float(skill.reach), 7.5) and skill.target == AROUND_ONE, "範囲 7.5 で reach が変わり、対象は変わらない")
	await _choose(target, 3)
	_check(skill.target == EVERYONE and not radius.is_visible_in_tree() and not person.is_visible_in_tree(),
		"「範囲に関係なく味方全員」で {shape: all}、範囲と人材の欄は隠れる（%s）" % skill.target)
	await _choose(target, 0)
	_check(skill.target == AROUND_ALL and radius.is_visible_in_tree(), "「範囲内の味方全員」で {shape: circle}、範囲の欄が戻る")
	await _choose(target, 2)
	var first_id := String(data.persons[0].id)
	_check(skill.target == {"shape": "all", "persons": [first_id]}, "「人材を名指し」で先頭の人材 %s が入る（%s）" % [first_id, skill.target])
	_check(not radius.is_visible_in_tree() and person.is_visible_in_tree(), "名指しで範囲の欄が隠れ、人材の欄が出る")
	var third_id := String(data.persons[2].id)
	await _choose(person, 2)
	_check(skill.target == {"shape": "all", "persons": [third_id]}, "人材を選ぶと名指しの ID が %s になる（%s）" % [third_id, skill.target])

	# 状態・重ね数・待ち時間・自分にも。
	var status := dialog.find_child("SkillBuffStatus", true, false) as OptionButton
	_check(status.selected == 0 and status.get_item_text(0) == "なし（Luaだけ）", "かける状態は最初「なし（Luaだけ）」")
	var problem := dialog.find_child("SkillBuffProblem", true, false) as Label
	_check(problem != null and not problem.text.is_empty() and not Skill.valid(skill, effects),
		"状態もLuaも無いうちは案内が出て、技はまだ使えない")
	await _choose(status, 2)
	_check(skill.get("status") == choices[1] and problem.text.is_empty(), "状態を選ぶと status=%s、案内が消える" % choices[1])
	await _type_into(dialog.find_child("SkillBuffStacks", true, false) as SpinBox, "3")
	_check(skill.get("stacks") == 3, "重ね数 3 が入る（%s）" % str(skill.get("stacks")))
	await _type_into(dialog.find_child("SkillBuffCooldown", true, false) as SpinBox, "25")
	_check(is_equal_approx(float(skill.cooldown), 25.0), "待ち時間 25 秒が入る")
	var self_check := dialog.find_child("SkillBuffSelf", true, false) as CheckBox
	_check(self_check.button_pressed, "自分にもかける、は最初オン")
	await _click(self_check)
	_check(not self_check.button_pressed and skill.target == {"shape": "all", "persons": [third_id], "include_self": false},
		"自分にもかける、を外すと include_self=false（%s）" % skill.target)
	_check(Skill.valid(skill, effects), "入力した補助の技は正しい")
	var path := "user://ally-buff-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	var back: Dictionary = saved.data.get("battle_skills", {}).get(id, {}) if loaded else {}
	_check(loaded and back.get("kind") == "ally_buff" and is_equal_approx(float(back.get("reach", 0)), 7.5)
		and back.get("status") == choices[1] and int(back.get("stacks", 0)) == 3
		and is_equal_approx(float(back.get("cooldown", 0)), 25.0)
		and back.get("target", {}).get("persons") == [third_id] and back.get("target", {}).get("include_self") == false,
		"保存と再読込で範囲・人材・状態・重ね数・待ち時間・自分にもが残る（%s）" % str(back))
	_check(loaded and Skill.valid(back, Loader.effects_for(saved.data)), "読み直した補助の技も正しい")

	# 「かけたときのLua」は命中時のLuaと同じ画面を開く。
	var lua_open := dialog.find_child("SkillHitLuaOpen", true, false) as Button
	_check(lua_open != null and dialog.find_child("SkillCastLuaOpen", true, false) != null, "発動条件とかけたときのLuaのボタンがある")
	await _click(lua_open)
	var lua_dialog := dialog.find_child("SkillHitLuaDialog", true, false) as ConfirmationDialog
	_check(lua_dialog != null and lua_dialog.title.ends_with("かけたときのLua"), "ボタンで「かけたときのLua」の画面が開く")
	if lua_dialog != null:
		await _click(lua_dialog.get_cancel_button())
	await _choose(dialog.find_child("SkillBuffTarget", true, false) as OptionButton, 0)
	var shot := OS.get_environment("ALLY_BUFF_SHOT")
	if not shot.is_empty():
		await _settle()
		root.get_texture().get_image().save_png(shot)

	# 手書きの扇の対象は、他の欄を直しても書き換えない。
	var list := dialog.find_child("SkillList", true, false) as ItemList
	await _click_item(list, skills.keys().find("fan_buff"))
	_check(dialog._active == "fan_buff", "一覧のクリックで扇の技を開く")
	var fan: Dictionary = skills.fan_buff
	target = dialog.find_child("SkillBuffTarget", true, false) as OptionButton
	_check(target.get_item_text(target.selected) == "詳細（データで設定）", "手書きの扇は「詳細（データで設定）」と出る")
	_check(not (dialog.find_child("SkillBuffRadius", true, false) as Control).is_visible_in_tree()
		and (dialog.find_child("SkillBuffSelf", true, false) as CheckBox).disabled, "詳細のときは範囲の欄が隠れ、自分にもは変えられない")
	await _type_into(dialog.find_child("SkillBuffCooldown", true, false) as SpinBox, "30")
	await _type_into(dialog.find_child("SkillBuffStacks", true, false) as SpinBox, "2")
	await _choose(dialog.find_child("SkillBuffStatus", true, false) as OptionButton, 2)
	await _click(dialog.find_child("SkillBuffSelf", true, false) as Control)
	_check(fan.target == FAN and is_equal_approx(float(fan.cooldown), 30.0) and fan.get("stacks") == 2 and fan.status == choices[1],
		"待ち時間・重ね数・状態を直しても扇の target はそのまま（%s）" % fan.target)
	await _choose(target, 3)
	_check(fan.target == {"shape": "all", "include_self": false}, "対象を選び直すと4種の形に置き換わる（%s）" % fan.target)

	# 回復と槍突きの欄は今までと同じ。
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button_with(dialog, "回復を追加"))
	_check(String(dialog._active).begins_with("heal_"), "回復を追加する")
	# 合図の追加（SkillHookAdd）は #1608 から全部の技に付く。
	# 対象の選び方（SkillTarget…）は #1836 から回復の技にも付く。補助の欄（SkillBuff…）は出ない。
	var heal_fields := _named_fields(dialog)
	var heal_own := heal_fields.filter(func(n: String) -> bool: return not n.begins_with("SkillTarget"))
	_check(heal_own == ["SkillCastLuaOpen", "SkillHealAmount", "SkillHookAdd", "SkillReach"] and heal_fields.has("SkillTargetMode"),
		"回復の欄は射程・回復量・発動条件のLua・合図・対象の選び方だけ（%s）" % str(heal_fields))
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button_with(dialog, "槍突きを追加"))
	_check(String(dialog._active).begins_with("spear_"), "槍突きを追加する")
	var spear := _named_fields(dialog)
	_check(spear.has("SkillOnHitEffect") and spear.has("SkillExpSteal") and spear.has("SkillHitLuaOpen")
		and spear.has("SkillRadius") and spear.has("SkillHitStart") and not spear.any(func(n: String) -> bool: return n.begins_with("SkillBuff")),
		"槍突きの欄は今まで通りで、補助の欄は出ない（%s）" % str(spear))
	editor.queue_free()
	await process_frame
	_finish()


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
	print("補助の技の欄　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
