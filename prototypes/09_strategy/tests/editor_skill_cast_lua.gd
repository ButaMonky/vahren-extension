# 技の発動条件を作品の画面で試し、保存した作品から読み直す。
extends "res://tests/editor_skill_hit_lua.gd"

const CAST_CODE := "return battle_tick() >= 12 and caster_hp() == caster_max_hp()\n    and target_hp() < target_max_hp() * 0.5"


# 実画面と画面なしで同じ編集経路を通す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	await _edit_cast_lua(editor)
	editor.queue_free()
	await process_frame
	print("技の発動条件Luaの制作画面　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 回復で候補の体力に応じて発動する条件を書き、試しと保存を分ける。
func _edit_cast_lua(editor: Control) -> void:
	if not _check(_press(editor, "技を作る…"), "作品から技の窓を開く"):
		return
	var skills := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(skills, "技を追加", true) and _press(skills, "回復を追加"), "回復技を新しく作る"):
		return
	var id: String = skills.get("_active")
	var skill: Dictionary = editor.get("doc").data.battle_skills[id]
	var dialog := await _open_cast_form(skills)
	if not _check(dialog != null and dialog.visible and dialog.title.begins_with(String(skill.name)),
		"回復にも発動条件を書く入口があり、技の名前が見える"):
		return
	var source := dialog.find_child("SkillCastLuaSource", true, false) as CodeEdit
	var trial := dialog.find_child("SkillCastLuaTry", true, false) as Button
	var tick := dialog.find_child("SkillCastLuaTick", true, false) as SpinBox
	var target := dialog.find_child("SkillCastLuaTargetHp", true, false) as SpinBox
	var notice := dialog.find_child("SkillCastLuaProblem", true, false) as Label

	source.text = "return ("
	_click_cast_button(dialog, dialog.get_ok_button())
	await process_frame
	_check(is_instance_valid(dialog) and dialog.visible and not skill.has("cast_lua")
		and notice.text.contains("Lua"), "構文が壊れた本文は保存せず、エラーを画面に出す")

	source.text = CAST_CODE
	tick.value = 12
	target.value = 50
	_click_cast_button(dialog, trial)
	await process_frame
	_check(notice.text.contains("保留") and not skill.has("cast_lua"), "体力が半分のときは保留と表示し、試すだけでは作品を変えない")
	target.value = 49
	_click_cast_button(dialog, trial)
	await process_frame
	_check(notice.text.contains("発動できます") and not skill.has("cast_lua"), "49まで減らすと発動可能になり、試すだけでは作品を変えない")
	source.text = "return 1"
	_click_cast_button(dialog, trial)
	await process_frame
	_check(notice.text.contains("Lua") and not notice.text.contains("発動できます"), "真偽値以外を返した試し実行はエラーを表示")

	source.text = CAST_CODE
	_click_cast_button(dialog, trial)
	await process_frame
	await _capture_cast_form(dialog, source, trial)
	_click_cast_button(dialog, dialog.get_ok_button())
	await process_frame
	_check(not is_instance_valid(dialog) and skill.get("cast_lua") == CAST_CODE, "保存でLua本文を改行も含めて記録")

	var reopened := Editor.Document.new()
	var file := "user://skill-cast-lua-%d.json" % Time.get_ticks_usec()
	var roundtrip: bool = editor.get("doc").save(file) == OK and reopened.open(file) == OK
	var saved: Dictionary = reopened.data.get("battle_skills", {}).get(id, {})
	_check(roundtrip and saved.get("kind") == "ally_heal" and saved.get("cast_lua") == CAST_CODE,
		"作品を読み直すと回復技とLua本文が残る")
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)

	dialog = await _open_cast_form(skills)
	if not _check(dialog != null and dialog.visible, "保存後も発動条件を編集できる"):
		return
	source = dialog.find_child("SkillCastLuaSource", true, false) as CodeEdit
	source.text = "  "
	_click_cast_button(dialog, dialog.get_ok_button())
	await process_frame
	_check(not skill.has("cast_lua"), "空欄を保存すると条件のない技に戻せる")


# スクロールして、実際に表示中のボタンから開く。
func _open_cast_form(skills: Window) -> ConfirmationDialog:
	var entry := skills.find_child("SkillCastLuaOpen", true, false) as Button
	if entry == null:
		return null
	var scroll := skills.find_child("SkillSettingsScroll", true, false) as ScrollContainer
	scroll.ensure_control_visible(entry)
	await process_frame
	_click_cast_button(skills, entry)
	await process_frame
	return skills.find_child("SkillCastLuaDialog", true, false) as ConfirmationDialog


# 本文・試行・保存が画面内に収まる様子を残す。
func _capture_cast_form(dialog: ConfirmationDialog, source: CodeEdit, trial: Button) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_check(root.size == Vector2i(1920, 1080)
		and Rect2(Vector2.ZERO, Vector2(root.size)).encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size)))
		and dialog.get_visible_rect().encloses(source.get_global_rect())
		and dialog.get_visible_rect().encloses(trial.get_global_rect())
		and dialog.get_visible_rect().encloses(dialog.get_ok_button().get_global_rect()),
		"1920×1080で本文、試す、保存が画面に収まる")
	var screenshot := OS.get_environment("VAHREN_CAST_LUA_SCREENSHOT")
	if not screenshot.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(screenshot) == OK, "発動条件Luaの制作画面を撮影")


# 表示があるときはボタンの位置にマウス入力を送る。
func _click_cast_button(window: Window, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		_click_lua_trial(window, button)
