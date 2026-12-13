# 効果を作る画面の「狙われない」と「召喚の上限を足す」（BATTLE-SUMMON-SKILLS §3・§1.4 C、段階 S7b #1770）を、
# 実際のマウスとキーの入力で操作する。外した欄・空になった欄は書き残さない。
# 使い方：godot --path . --script res://tests/editor_effect_summon_rows.gd（描画が要るので --headless を付けない）
extends SceneTree

const EffectWindow := preload("res://scripts/strategy/scenario_effect_editor.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0
var window: Window


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var scenario := {"battle_skills": {
		"call": {"name": "霊を呼ぶ", "kind": "summon_wave"},
		"blast": {"name": "灰の爆発", "kind": "projectile"}},
		"effect_defs": {"veil": {"name": "霧の衣", "duration_sec": 5.0}}}
	window = EffectWindow.new()
	window.scenario = scenario
	root.add_child(window)
	window.popup_centered(Vector2i(1200, 900))
	await _settle()
	var veil: Dictionary = scenario.effect_defs.veil
	var hidden := _find("ScenarioEffect_untargetable") as CheckBox
	_check(hidden != null and not hidden.button_pressed and not veil.has("untargetable"), "狙われないの欄があり、最初は外れている")
	await _click(hidden)
	_check(veil.get("untargetable") == true, "押すと狙われないになる")
	await _click(_find("ScenarioEffect_untargetable"))
	_check(not veil.has("untargetable"), "外すと欄ごと消える")
	await _click(_find("ScenarioEffectSummonLimitMore"))
	await _settle()
	_check(veil.get("summon_limit") == [{"add": 1}], "召喚の上限を1行足す（%s）" % str(veil.get("summon_limit")))
	var row := _find("ScenarioEffectSummonLimit0")
	await _type_into(row.find_child("ScenarioEffectSummonLimitAdd", true, false) as Control, "-2")
	await _pick(_find("ScenarioEffectSummonLimit0").find_child("ScenarioEffectSummonLimitWhat", true, false) as OptionButton, 2)
	var skill := _find("ScenarioEffectSummonLimit0").find_child("ScenarioEffectSummonLimitSkill", true, false) as OptionButton
	_check(skill.item_count == 2 and skill.get_item_metadata(1) == "call", "技の一覧は召喚の技だけ")
	await _pick(skill, 1)
	_check(veil.get("summon_limit") == [{"add": -2, "what": "spawned", "skill": "call"}]
		and EffectData.private_effect_problem(scenario.effect_defs, {}).is_empty(),
		"数・数えるもの・技を選べ、効果として正しい（%s）" % str(veil.get("summon_limit")))
	await _pick(_find("ScenarioEffectSummonLimit0").find_child("ScenarioEffectSummonLimitWhat", true, false) as OptionButton, 0)
	_check(veil.summon_limit == [{"add": -2, "skill": "call"}], "「どれでも」に戻すと what を消す")
	for i in 3:
		await _click(_find("ScenarioEffectSummonLimitMore"))
		await _settle()
	_check((veil.summon_limit as Array).size() == 4 and (_find("ScenarioEffectSummonLimitMore") as Button).disabled,
		"4行で足すボタンが使えなくなる")
	await _click(_find("ScenarioEffectSummonLimit0").find_child("ScenarioEffectSummonLimitRemove", true, false) as Control)
	await _settle()
	_check(veil.summon_limit == [{"add": 1}, {"add": 1}, {"add": 1}], "行を消せる")
	for i in 3:
		await _click(_find("ScenarioEffectSummonLimit0").find_child("ScenarioEffectSummonLimitRemove", true, false) as Control)
		await _settle()
	_check(not veil.has("summon_limit") and _find("ScenarioEffectSummonLimit0") == null, "全部消すと欄ごと消える")
	window.queue_free()
	await process_frame
	_finish()


func _find(node_name: String) -> Control:
	return window.find_child(node_name, true, false) as Control


# 一覧をクリックで開き、下矢印と Enter で選ぶ。
func _pick(options: OptionButton, index: int) -> void:
	if options == null:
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


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("  ok: ", label)
	else:
		failed += 1
		print("  NG: ", label)
	return ok


func _finish() -> void:
	print("効果の狙われない・召喚の上限　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
