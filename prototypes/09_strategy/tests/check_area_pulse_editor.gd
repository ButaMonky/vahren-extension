# 範囲技を連続発動にし、下見の印・時刻・保存を制作画面から確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const OLD := "old_area"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data["battle_skills"] = {OLD: {"name": "従来の円", "kind": "area_burst",
		"reach": 8.5, "radius": 2.25, "windup": 0.5}}
	root.add_child(editor)
	current_scene = editor
	if not _check(_press(editor, "技を作る…"), "技の制作画面を開く"):
		_finish()
		return
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if dialog == null:
		_finish()
		return
	var count := dialog.find_child("SkillPulseCount", true, false) as SpinBox
	var interval := dialog.find_child("SkillPulseInterval", true, false) as SpinBox
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(count != null and interval != null and seek != null and preview != null,
			"範囲技に発動回数と間隔の設定がある"):
		_finish()
		return
	var legacy: Dictionary = editor.doc.data.battle_skills[OLD]
	_check(count.value == 1 and interval.value == 0.5 and not interval.editable
		and not legacy.has("pulse_count") and not legacy.has("pulse_interval"),
		"前の範囲技は1回・0.50秒を表示し、開いただけでは追記しない")
	seek.value = 0.5
	_check(preview.get("active") and int(preview.get("active_pulse")) == 0
		and is_equal_approx(seek.max_value, 0.75), "前の範囲技の初回と下見の長さを保つ")

	count.value = 3
	interval.value = 0.4
	_check(interval.editable and count.max_value == 8 and count.step == 1
		and interval.min_value == 0.1 and interval.max_value == 3.0
		and int(legacy.pulse_count) == 3 and is_equal_approx(float(legacy.pulse_interval), 0.4),
		"2回以上なら間隔を編集でき、回数と間隔は指定した範囲に収まる")
	var times: PackedFloat64Array = preview.call("pulse_times")
	_check(times.size() == 3 and is_equal_approx(times[0], 0.5)
		and is_equal_approx(times[1], 0.9) and is_equal_approx(times[2], 1.3)
		and is_equal_approx(seek.max_value, 1.55), "全3回の印を持ち、最後の発動の後まで進められる")
	seek.value = 1.3
	var third: bool = preview.get("active") and int(preview.get("active_pulse")) == 2
	seek.value = 0.97
	var recent: bool = not preview.get("active") and int(preview.get("recent_pulse")) == 1
	seek.value = 0.5
	var first: bool = preview.get("active") and int(preview.get("active_pulse")) == 0
	seek.value = 0.0
	_check(third and recent and first and int(preview.get("active_pulse")) == -1
		and int(preview.get("recent_pulse")) == -1, "逆向きに探ると、発動と直後の強調表示も戻る")

	var line: Rect2 = preview.call("_pulse_track")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(line.position.x + line.size.x * times[1] / seek.max_value, line.get_center().y)
	preview.emit_signal("gui_input", click)
	_check(is_equal_approx(seek.value, 0.9) and int(preview.get("active_pulse")) == 1,
		"時間軸の印から二回目の発動に移れる")

	var path := "user://pulse-skill-%d.json" % Time.get_ticks_usec()
	var restored := Editor.Document.new()
	var roundtrip := editor.doc.save(path) == OK and restored.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(roundtrip, "連続発動の技を保存して開き直せる"):
		var skill: Dictionary = restored.data.battle_skills[OLD]
		_check(skill.get("pulse_count") == 3 and is_equal_approx(float(skill.get("pulse_interval")), 0.4)
			and skill.windup == 0.5, "保存された3回の発動と初回の溜めを保つ")

	count.value = 1
	_check(not interval.editable and is_equal_approx(seek.max_value, 0.75),
		"1回に戻すと間隔の入力と追加の発動を止める")
	var windup := dialog.find_child("SkillWindup", true, false) as SpinBox
	windup.value = 0.01
	times = preview.call("pulse_times")
	click.position = Vector2(line.position.x + line.size.x * times[0] / seek.max_value, line.get_center().y)
	preview.emit_signal("gui_input", click)
	_check(seek.step == 0.01 and int(preview.get("active_pulse")) == 0,
		"0.01秒刻みの操作を保って、秒で割り切れない発動の印も判定に合わせる")
	_finish()


func _press(parent: Node, text: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == text:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, text)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("範囲技の連続発動の制作　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
