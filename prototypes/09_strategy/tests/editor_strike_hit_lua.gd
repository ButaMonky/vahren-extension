# 槍突きのLuaを作者画面で保存し、通常出撃の構えをF5保存してから実命中まで進める。
extends "res://tests/editor_skill_hit_lua.gd"

func _author_hit_lua() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.effect_defs = {EFFECT: {"name": "夕暮れの印", "duration_sec": 3.0}}
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "通常の制作画面から技を開く"):
		editor.queue_free()
		return
	var skills = editor.get_child(editor.get_child_count() - 1)
	if not _check(_press(skills, "技を追加", true) and _press(skills, "槍突きを追加"), "槍突きを追加"):
		editor.queue_free()
		return
	_skill_id = skills._active
	(skills.find_child("SkillReach", true, false) as SpinBox).value = 4.0
	var open := skills.find_child("SkillHitLuaOpen", true, false) as Button
	if not _check(open != null, "槍にも命中Luaの入口がある"):
		editor.queue_free()
		return
	open.pressed.emit()
	await process_frame
	var dialog := skills.find_child("SkillHitLuaDialog", true, false) as ConfirmationDialog
	if not _check(dialog != null and dialog.title.begins_with("槍突き"), "槍突きの編集として表示する"):
		editor.queue_free()
		return
	var source := dialog.find_child("SkillHitLuaSource", true, false) as CodeEdit
	var trial := dialog.find_child("SkillHitLuaTry", true, false) as Button
	var status := dialog.find_child("SkillHitLuaProblem", true, false) as Label
	source.text = CODE
	if DisplayServer.get_name() == "headless":
		trial.pressed.emit()
	else:
		_click_lua_trial(dialog, trial)
		await process_frame
	var skill: Dictionary = editor.doc.data.battle_skills[_skill_id]
	_check(status.text.contains(EFFECT) and not skill.has("on_hit_lua"), "Luaの試し実行で効果IDを表示し、作品にはまだ書かない")
	var capture := OS.get_environment("VAHREN_STRIKE_HIT_LUA_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080の槍のLua画面を撮影")
	dialog.get_ok_button().pressed.emit()
	await process_frame
	var fixed := skills.find_child("SkillOnHitEffect", true, false) as OptionButton
	_check(skill.get("on_hit_lua") == CODE and fixed.disabled, "本文を保存し、固定状態は休止")
	var captain: Dictionary = editor.doc.data.persons.filter(func(person: Dictionary) -> bool: return person.id == "pilot")[0]
	var people: OptionButton = skills._people
	for row in people.item_count:
		if editor.doc.data.persons[row].id == "pilot":
			people.select(row)
			people.item_selected.emit(row)
			break
	_check(_press(skills, "選んだ人材に割り当てる") and captain.get("battle_skill") == _skill_id,
		"実戦に出る人材に作者画面で槍を割り当てる")
	var work: Dictionary = editor.doc.data.duplicate(true)
	editor.queue_free()
	await process_frame
	_check(_export_hit_lua_work(work), "Lua付きの槍と効果を含めた作品を保存")

# 通常の近接AIが敵を探す距離に、作者の槍と相手を配置する。
func _export_hit_lua_work(work: Dictionary) -> bool:
	var tile_map := Map.blank_dict(16, 12)
	tile_map.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[3, 6], [3, 6]]},
		{"name": "東", "role": "defend", "rect": [[6, 6], [6, 6]]},
	]
	var file := FileAccess.open(_fixture_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(Map.dict_to_text(tile_map))
	file.close()
	for base: Dictionary in work.bases:
		if base.id == "workshop_city":
			base.maps = {"default": ProjectSettings.globalize_path(_fixture_path)}
			base.battle_gimmicks = []
	var stock: Dictionary = Loader.load_json("res://data/units.json")
	work.unit_defs = {
		"lua_spear": stock.soldier.merged({"speed": 0.0, "atk": 32.0, "cooldown": 8.0}, true),
		"lua_guard": stock.soldier.merged({"speed": 0.0, "hp": 260.0, "atk": 0.0, "def": 0.0}, true),
	}
	for person: Dictionary in work.persons:
		if person.id == "pilot":
			person.leader = "lua_spear"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "lua_guard"
			person.troops = 0
	var writer := Authoring.new()
	writer.begin_trial_edit(work, {})
	if writer.export_portable(_folder) != OK:
		print(writer.problem)
		return false
	return true

func _start_hit_lua_battle(path: String) -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "通常タイトルから作品を開く"):
		return
	var editor = game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "保存した作品のファイルを選ぶ"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	var reopened: Dictionary = editor.doc.data.battle_skills.get(_skill_id, {})
	if not _check(reopened.get("kind") == "fixed_strike" and reopened.get("on_hit_lua") == CODE
			and _press(editor, "試遊"), "読み直した槍の本文が一致し、通常の試遊へ進める"):
		return
	if not _check(_press(game.dialog, "渡し場の評議会　（", true), "作者の勢力を選ぶ"):
		return
	var story: Control = game._story_view
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"), "会話から戦略地図に出る"):
		return
	await process_frame
	game.on_map_click(game.base_pos("workshop_west"), MOUSE_BUTTON_LEFT)
	await process_frame
	for row in game.person_list.item_count:
		if game.person_list.get_item_metadata(row) == "pilot":
			game.person_list.select(row)
			game.person_list.item_selected.emit(row)
			break
	if not _check(_press(game, "出撃") and game.selected_base == "workshop_west", "槍を持たせた人材が出撃"):
		return
	game.on_map_click(game.base_pos("workshop_city"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	battle.sim.set_auto(0, true)
	for step in 240:
		battle.sim.step()
		if not battle.sim.native.get_fixed_strikes().is_empty():
			break
	var target: int = battle.sim.squad_leader[1]
	if not _check(not battle.sim.native.get_fixed_strikes().is_empty() and
			battle.sim.native.get_unit_effects(target).is_empty(), "構えの間はまだ状態を付けない"):
		return
	_save_tick = battle.sim.tick
	_key(KEY_F5)
	var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
	if not _check(int(saved.get("active_battle", {}).get("tick", -1)) == _save_tick, "構えている刻みをF5保存"):
		return
	if not _check(_press(battle, "保存してタイトルへ"), "通常の操作で戦闘を中断"):
		return
	await scene_changed
