# 命中Luaの関数案内から、作品固有の効果を選んで本文に挿入する。
# 画面試験では、表示されたボタンの座標をクリックする。
extends "res://tests/editor_extended_skill_hit_lua.gd"

const PROJECT_EFFECT := "winter_haze"
const NO_DURATION := "ground_haze"
const INVOCATION := 'apply_status("winter_haze")'
const DRAFT := "if hit_damage() >= 12 then\n    \nend\n-- 作者のメモ"
const COMPLETE := "if hit_damage() >= 12 then\n    " + INVOCATION + "\nend\n-- 作者のメモ"


# 空の試験用作品に二つの効果を用意して、命中Luaの編集画面を実際に開く。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.effect_defs = {
		PROJECT_EFFECT: {"name": "冬の薄霧", "duration_sec": 3.0},
		NO_DURATION: {"name": "谷の霧", "duration_sec": 0.0},
	}
	root.add_child(editor)
	await process_frame
	await _use_help(editor)
	editor.queue_free()
	await process_frame
	print("命中Luaの関数と効果ID　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 本文はそのまま保持し、コピー、挿入、試す、保存を確認する。
func _use_help(editor: Control) -> void:
	if not _check(_press(editor, "技を作る…"), "作品から技の制作画面を開く"):
		return
	var skills := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(skills, "技を追加", true) and _press(skills, "範囲技を追加"), "命中Luaを使える技を追加"):
		return
	var id: String = skills.get("_active")
	var open := skills.find_child("SkillHitLuaOpen", true, false) as Button
	if not _check(open != null, "命中Luaの編集を開く"):
		return
	open.pressed.emit()
	await process_frame

	var dialog := skills.find_child("SkillHitLuaDialog", true, false) as ConfirmationDialog
	var toggle := dialog.find_child("SkillHitLuaHelpToggle", true, false) as CheckButton
	var help := dialog.find_child("SkillHitLuaHelp", true, false) as Control
	if not _check(toggle != null and help != null and not help.is_visible_in_tree(), "関数と効果IDの案内は初めに閉じている"):
		return
	if DisplayServer.get_name() == "headless":
		toggle.button_pressed = true
	else:
		_click_button(dialog, toggle)
	await process_frame

	var functions := dialog.find_child("SkillHitLuaFunctions", true, false) as Label
	var effects := dialog.find_child("SkillHitLuaHelpEffect", true, false) as OptionButton
	if not _check(help.is_visible_in_tree() and functions != null and effects != null
			and functions.text.contains("hit_damage()") and functions.text.contains("battle_tick()")
			and functions.text.contains("apply_status(effect_id)"), "三つの関数とその引数が読める"):
		return

	var project_index := -1
	var no_duration_index := -1
	for index in effects.item_count:
		if effects.get_item_metadata(index) == PROJECT_EFFECT:
			project_index = index
		elif effects.get_item_metadata(index) == NO_DURATION:
			no_duration_index = index
	if not _check(project_index >= 0 and effects.get_item_text(project_index).contains("冬の薄霧")
			and effects.get_item_text(project_index).contains(PROJECT_EFFECT) and no_duration_index == -1,
			"作品固有の効果を表示名とIDで探せ、持続時間0の効果は出ない"):
		return
	effects.select(project_index)

	var source := dialog.find_child("SkillHitLuaSource", true, false) as CodeEdit
	var copy := dialog.find_child("SkillHitLuaHelpCopy", true, false) as Button
	var insert := dialog.find_child("SkillHitLuaHelpInsert", true, false) as Button
	var trial := dialog.find_child("SkillHitLuaTry", true, false) as Button
	var notice := dialog.find_child("SkillHitLuaProblem", true, false) as Label
	var skill: Dictionary = editor.get("doc").data.battle_skills[id]
	source.text = DRAFT
	source.set_caret_line(1)
	source.set_caret_column(4)
	if DisplayServer.get_name() != "headless":
		var prior_clipboard := DisplayServer.clipboard_get()
		_click_button(dialog, copy)
		await process_frame
		var copied := DisplayServer.clipboard_get()
		DisplayServer.clipboard_set(prior_clipboard)
		_check(copied == INVOCATION and source.text == DRAFT and not skill.has("on_hit_lua"), "コピーは選んだ呼び出しだけで本文も作品も変えない")

	_click_button(dialog, insert)
	await process_frame
	_check(source.text == COMPLETE and source.has_focus() and not skill.has("on_hit_lua"),
		"カーソル位置だけにLuaを挿入し編集に戻る")

	if DisplayServer.get_name() == "headless":
		toggle.button_pressed = false
	else:
		_click_button(dialog, toggle)
	await process_frame
	_check(not help.is_visible_in_tree() and source.text == COMPLETE, "案内を閉じても入力が残る")

	_click_button(dialog, trial)
	await process_frame
	_check(notice.text.contains(PROJECT_EFFECT) and not skill.has("on_hit_lua"), "試すと作品固有の効果の結果が出る")

	var screenshot := OS.get_environment("VAHREN_HIT_HELP_SCREENSHOT")
	if DisplayServer.get_name() != "headless":
		_click_button(dialog, toggle)
		await process_frame
		_check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(Rect2(Vector2(dialog.position), Vector2(dialog.size)))
			and dialog.get_visible_rect().encloses(insert.get_global_rect())
			and dialog.get_visible_rect().encloses(dialog.get_ok_button().get_global_rect()), "案内を開いた状態でも挿入と保存が1920×1080に収まる")
		if not screenshot.is_empty():
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(screenshot) == OK, "関数と効果IDの画面を撮影")
	_click_button(dialog, dialog.get_ok_button())
	await process_frame
	_check(not is_instance_valid(dialog) and skill.get("on_hit_lua") == COMPLETE, "保存すると本文をそのまま残す")
	var file := "user://hit-lua-help-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	var roundtrip: bool = editor.get("doc").save(file) == OK and reopened.open(file) == OK
	var saved: Dictionary = reopened.data.get("battle_skills", {}).get(id, {})
	_check(roundtrip and saved.get("on_hit_lua") == COMPLETE, "作品を再読込しても挿入したLuaが一致")
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
