# 召喚の設定の部品（BATTLE-SUMMON-SKILLS §10・§13 S7-1、#1767）を、実際のマウスとキーの入力で操作する。
#   「技を追加 ▾」→「召喚を追加」で★の summon が入る → ①〜⑨と grant をクリックとキーで変える（⑨ は行の追加・削除）
#   → 保存→読み直しで残る。人材を呼ぶに切り替えると兵種の欄が隠れ、名指しの人材を選べる。
#   今の召喚の技（summon 無し）を開いても、欄を触るまで書き換わらない。
# 使い方：godot --path . --script res://tests/editor_summon_options.gd（描画が要るので --headless を付けない）
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const LEGACY := {"name": "古い召喚", "kind": "summon_wave", "unit": "soldier", "count": 1, "alive_cap": 3, "reach": 6.0, "windup": 0.5}

var passed := 0
var failed := 0
var dialog: AcceptDialog


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.battle_skills = {"old_summon": LEGACY.duplicate(true)}
	editor.initial_data = data
	root.add_child(editor)
	await _settle()
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	await _settle()
	dialog = editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	await _check_legacy(editor)
	# 付ける技に使う常に効く技を先に作る。
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(dialog.find_child("SkillAddPassive", true, false) as Control)
	var passive_id: String = dialog._active
	await _click(dialog.find_child("SkillAddMenu", true, false) as Control)
	await _click(_button("召喚を追加"))
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills.get(id, {})
	_check(skill.get("kind") == "summon_wave" and skill.get("summon") == {"squad": "new", "vanish_with_caster": true,
		"seconds": 0, "level": {"percent": 20}, "place": "caster", "side": "ally"} and Skill.valid(skill),
		"クリックで召喚の技ができ、★の召喚の設定が入る（%s）" % str(skill.get("summon")))
	# ⑧ 陣営を中立にすると、部隊は「別の部隊」だけになる。
	await _pick("SkillSummonSide", "neutral")
	_check(skill.summon.side == "neutral" and (_find("SkillSummonSquad") as OptionButton).disabled, "中立にすると部隊は選べない")
	await _pick("SkillSummonSide", "ally")
	await _pick("SkillSummonSquad", "join")
	_check(skill.summon.side == "ally" and skill.summon.squad == "join", "味方に戻すと使い手の部隊に入れる")
	# ⑥ 出る場所＝指定の人材のそば。
	await _pick("SkillSummonPlace", "person")
	_check(skill.summon.place == "person" and _find("SkillSummonPlacePerson") != null and skill.summon.get("place_person") == "pilot",
		"指定の人材のそばにすると人材の欄が出る")
	await _pick("SkillSummonPlacePerson", "escort")
	_check(skill.summon.get("place_person") == "escort", "そばに出る人材を選べる")
	# ③ 動ける範囲。
	await _pick("SkillSummonFollow", "caster")
	await _type_into(_find("SkillSummonFollowRadius"), "5")
	_check(skill.summon.get("follow") == {"to": "caster", "radius": 5.0}, "使い手の周り5マスにできる（%s）" % str(skill.summon.get("follow")))
	# ④ 消えるとき。
	await _click(_find("SkillSummonVanish"))
	await _type_into(_find("SkillSummonSeconds"), "30")
	_check(skill.summon.vanish_with_caster == false and int(skill.summon.seconds) == 30, "使い手が倒れても残り、30秒で消える")
	# ⑤ 強さ。
	await _pick("SkillSummonLevelMode", "fixed")
	await _type_into(_find("SkillSummonLevelValue"), "7")
	_check(skill.summon.level == {"fixed": 7}, "決まったレベル7にできる（%s）" % str(skill.summon.level))
	# ① 兵種を足して並べ替える。
	var pick := _find("SkillSummonAddPick") as OptionButton
	pick.select(_item(pick, "archer"))
	await _click(_find("SkillSummonAdd"))
	await _click(_find("SkillSummonItem0").find_child("SkillSummonItemDown", true, false) as Control)
	_check(skill.get("unit") == ["archer", "soldier"] and Skill.valid(skill), "兵種を足して並べ替えられる（%s）" % str(skill.get("unit")))
	# grant。
	var grant := _find("SkillSummonGrantPick") as OptionButton
	grant.select(_item(grant, passive_id))
	await _click(_find("SkillSummonGrantAdd"))
	_check(skill.summon.get("grant") == [passive_id], "常に効く技を付けられる")
	# ⑨ 限度数の行を足して直し、もう1行足して消す。
	await _click(_find("SkillSummonLimitAdd"))
	await _pick("SkillSummonLimitWhat", "spawned")
	await _type_into(_find("SkillSummonLimitMax"), "6")
	await _click(_find("SkillSummonLimitAdd"))
	_check((skill.summon.limits as Array).size() == 2, "限度数の行を2行にできる")
	# 2行目を「ずっと」にする（段階 S6b、#1779）。今いる数にすると「ずっと」は外れて選べなくなる。
	await _pick_in("SkillSummonLimit1", "SkillSummonLimitSpan", 1)
	_check(skill.summon.limits[1].get("span") == "forever" and Skill.valid(skill), "限度数の行を「ずっと」にできる")
	await _pick_in("SkillSummonLimit1", "SkillSummonLimitWhat", 2)
	var span := _find("SkillSummonLimit1").find_child("SkillSummonLimitSpan", true, false) as OptionButton
	_check(skill.summon.limits[1].get("what") == "alive" and not skill.summon.limits[1].has("span")
		and span != null and span.disabled and Skill.valid(skill), "今いる数にすると「ずっと」が外れ、選べない")
	await _click(_find("SkillSummonLimit1").find_child("SkillSummonLimitRemove", true, false) as Control)
	_check(skill.summon.get("limits") == [{"what": "spawned", "by": "caster", "max": 6}] and Skill.valid(skill),
		"限度数の行を直し、消せる（%s）" % str(skill.summon.get("limits")))
	_check(String((_find("SkillSummonProblem") as Label).text).is_empty(), "誤りの表示が無い")
	var path := "user://summon-options-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	var back: Dictionary = saved.data.battle_skills.get(id, {}) if loaded else {}
	# JSON は数をすべて小数で読むので、同じく JSON を通した値と比べる。
	_check(loaded and back.get("summon") == JSON.parse_string(JSON.stringify(skill.summon)) and back.get("unit") == skill.unit and Skill.valid(back),
		"保存と再読込で召喚の設定が残る")
	# ① 人材を呼ぶに切り替える。
	await _pick_index("SkillSummonMode", 1)
	var count := _find("SkillSummonCount") as SpinBox
	_check(skill.summon.get("persons") == "pilot" and not skill.has("unit") and not skill.has("count")
		and not skill.summon.has("level") and count != null and not count.is_visible_in_tree()
		and _find("SkillSummonLevelMode") == null and Skill.valid(skill), "人材を呼ぶにすると兵種・数・強さの欄が隠れる")
	pick = _find("SkillSummonAddPick") as OptionButton
	pick.select(_item(pick, "scout"))
	await _click(_find("SkillSummonAdd"))
	_check(skill.summon.get("persons") == ["pilot", "scout"] and int(skill.alive_cap) >= 2 and Skill.valid(skill),
		"名指しの人材を2人並べられる（%s）" % str(skill.summon.get("persons")))
	editor.queue_free()
	await process_frame
	_finish()


# 今の召喚の技（summon 無し）は、開いただけでは書き換わらない。「召喚の設定を使う」で★が入る。
func _check_legacy(editor: Node) -> void:
	var list := dialog._skills as ItemList
	list.select(0)
	list.item_selected.emit(0)
	await _settle()
	var skill: Dictionary = editor.doc.data.battle_skills.old_summon
	_check(skill == LEGACY and _find("SkillSummonUse") != null and _find("SkillSummonUnit") != null,
		"今の召喚の技を開いても書き換わらず、今の兵種の欄と「召喚の設定を使う」が出る")
	await _click(_find("SkillSummonUse"))
	_check(skill.get("summon", {}).get("side") == "ally" and _find("SkillSummonUnit") == null and _find("SkillSummonAddPick") != null,
		"「召喚の設定を使う」で★が入り、兵種は一覧で選ぶ")


func _find(node_name: String) -> Control:
	return dialog.find_child(node_name, true, false) as Control


func _button(text: String) -> Button:
	for button: Button in dialog.find_children("*", "Button", true, false):
		if button.text == text:
			return button
	return null


func _item(options: OptionButton, id: String) -> int:
	for i in options.item_count:
		if options.get_item_metadata(i) == id:
			return i
	return -1


# 一覧をクリックで開き、下矢印と Enter で選ぶ（開いた一覧はどの行も選んでいないので、1回目で先頭へ移る）。
func _pick(node_name: String, id: String) -> void:
	var options := _find(node_name) as OptionButton
	if options == null:
		return
	await _pick_index(node_name, _item(options, id))


# 行 row_name の中の一覧 node_name を、開いて下矢印と Enter で index 番目にする。
func _pick_in(row_name: String, node_name: String, index: int) -> void:
	var row := _find(row_name)
	var options := row.find_child(node_name, true, false) as OptionButton if row != null else null
	if options == null:
		return
	await _click(options)
	for i in index + 1:
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)


func _pick_index(node_name: String, index: int) -> void:
	var options := _find(node_name) as OptionButton
	if options == null or index < 0:
		return
	await _click(options)
	for i in index + 1:
		await _key(KEY_DOWN)
	await _key(KEY_ENTER)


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
	print("召喚の設定の部品　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
