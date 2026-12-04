# 範囲技の命中Luaを、実画面で開いて試し、保存した作品から読み直す。
extends "res://tests/editor_skill_hit_lua.gd"

const AREA_NAME := "水路の朝霧"
const AREA_CODE := 'if hit_damage() >= 12 then\n    apply_status("meadow_chill")\nend'


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.effect_defs = {EFFECT: {"name": "朝霧の印", "duration_sec": 3.0}}
	root.add_child(editor)
	await process_frame
	await _edit_area_lua(editor)
	editor.queue_free()
	await process_frame
	print("範囲技の命中Luaの制作画面　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _edit_area_lua(editor: Control) -> void:
	if not _check(_press(editor, "技を作る…"), "作品の制作画面から技の窓を開く"):
		return
	var skills := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(skills, "技を追加", true) and _press(skills, "範囲技を追加"), "範囲技を追加"):
		return
	var id: String = skills.get("_active")
	var name_box := skills.find_child("SkillName", true, false) as LineEdit
	name_box.text = AREA_NAME
	name_box.text_changed.emit(name_box.text)

	var open := skills.find_child("SkillHitLuaOpen", true, false) as Button
	if not _check(open != null, "範囲技にも命中時のLuaの入口がある"):
		return
	var scroll := skills.find_child("SkillSettingsScroll", true, false) as ScrollContainer
	await process_frame
	scroll.ensure_control_visible(open)
	await process_frame
	_click_button(skills, open)
	await process_frame

	var dialog := skills.find_child("SkillHitLuaDialog", true, false) as ConfirmationDialog
	if not _check(dialog != null and dialog.visible and dialog.title.begins_with(AREA_NAME), "範囲技の名前をLua欄の見出しに表示"):
		return
	var source := dialog.find_child("SkillHitLuaSource", true, false) as CodeEdit
	var trial := dialog.find_child("SkillHitLuaTry", true, false) as Button
	var damage := dialog.find_child("SkillHitLuaDamage", true, false) as SpinBox
	var status := dialog.find_child("SkillHitLuaProblem", true, false) as Label
	var skill: Dictionary = editor.get("doc").data.battle_skills[id]
	source.text = AREA_CODE

	damage.value = 11
	_click_button(dialog, trial)
	await process_frame
	_check(status.text.contains("付けません") and not skill.has("on_hit_lua"), "試したダメージが条件未満なら状態を付けない")
	damage.value = 12
	_click_button(dialog, trial)
	await process_frame
	_check(status.text.contains(EFFECT) and not skill.has("on_hit_lua"), "条件を満たしたときの効果IDが見え、試すだけでは作品を変えない")

	if DisplayServer.get_name() != "headless":
		_check(root.size == Vector2i(1920, 1080)
			and Rect2(Vector2.ZERO, Vector2(root.size)).encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size)))
			and dialog.get_visible_rect().encloses(source.get_global_rect())
			and dialog.get_visible_rect().encloses(trial.get_global_rect())
			and dialog.get_visible_rect().encloses(dialog.get_ok_button().get_global_rect()),
			"1920×1080で本文、試す、保存が表示範囲に収まる")
		var capture := OS.get_environment("VAHREN_EXTENDED_HIT_SCREENSHOT")
		if not capture.is_empty():
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "範囲技の命中時のLuaの画面を撮影")

	_click_button(dialog, dialog.get_ok_button())
	await process_frame
	_check(not is_instance_valid(dialog) and skill.get("on_hit_lua") == AREA_CODE, "保存を押すと窓が閉じ、入力したLuaを保持")
	var file := "user://area-hit-lua-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	var roundtrip: bool = editor.get("doc").save(file) == OK and reopened.open(file) == OK
	var saved: Dictionary = reopened.data.get("battle_skills", {}).get(id, {})
	_check(roundtrip and saved.get("name") == AREA_NAME and saved.get("kind") == "area_burst"
		and saved.get("on_hit_lua") == AREA_CODE, "保存した作品から範囲技の種類と名前、Lua本文を読み直す")
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)


func _click_button(window: Window, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		_click_lua_trial(window, button)
