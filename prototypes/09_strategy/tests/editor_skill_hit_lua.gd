# 状態と命中Luaを制作し、通常出撃から途中保存、移設後の実命中まで通す。
extends "res://tests/editor_active_battle_save.gd"

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EFFECT := "meadow_chill"
const CODE := 'if hit_damage() >= 12 then\n    apply_status("meadow_chill")\nend'

var _skill_id := ""
var _fixture_path := ""
var _moved_path := ""
var _save_tick := -1

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	var save_path: String = _bridge.save_path(0)
	if not _check(not FileAccess.file_exists(save_path), "空の試験用保存枠を使用"):
		_finish_hit_lua()
		return
	_bridge.settings["auto_battle_default"] = false
	var prefix := "user://skill-hit-lua-%d" % Time.get_ticks_usec()
	_fixture_path = prefix + ".json"
	_folder = ProjectSettings.globalize_path(prefix + "-before")
	_moved_path = ProjectSettings.globalize_path(prefix + "-after")
	await _author_hit_lua()
	if _failed == 0:
		await _start_hit_lua_battle(_folder.path_join(SCENARIO_FILE))
	if _failed == 0 and _check(DirAccess.rename_absolute(_folder, _moved_path) == OK
			and not DirAccess.dir_exists_absolute(_folder), "元の作品を隠して別の場所へ移す"):
		await _resume_hit_lua()
	DirAccess.remove_absolute(save_path)
	DirAccess.remove_absolute(_fixture_path)
	for folder: String in [_folder, _moved_path]:
		if DirAccess.dir_exists_absolute(folder):
			_remove_tree(folder)
	_finish_hit_lua()

func _author_hit_lua() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "効果を作る…"), "作品の効果の制作画面を開く"):
		editor.queue_free()
		return
	var effects := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var effect_id := effects.find_child("ScenarioEffectId", true, false) as LineEdit
	effect_id.text = EFFECT
	(effects.find_child("ScenarioEffectAdd", true, false) as Button).pressed.emit()
	(effects.find_child("ScenarioEffect_duration_sec", true, false) as SpinBox).value = 3.0
	_check(editor.doc.data.effect_defs[EFFECT].duration_sec == 3.0, "作者が作った状態効果の続く秒を設定")
	effects.get_ok_button().pressed.emit()
	await process_frame
	if not _check(_press(editor, "技を作る…"), "作品の技の制作画面を開く"):
		editor.queue_free()
		return
	var skills = editor.get_child(editor.get_child_count() - 1)
	if not _check(_press(skills, "技を追加", true) and _press(skills, "追尾弾を追加"), "追尾弾を追加"):
		editor.queue_free()
		return
	_skill_id = skills._active
	var fixed := skills.find_child("SkillOnHitEffect", true, false) as OptionButton
	for index in fixed.item_count:
		if fixed.get_item_metadata(index) == "poison":
			fixed.select(index)
			fixed.item_selected.emit(index)
			break
	var skill: Dictionary = editor.doc.data.battle_skills[_skill_id]
	_check(skill.get("on_hit_effect") == "poison", "旧方式の固定状態も選べる")
	(skills.find_child("SkillReach", true, false) as SpinBox).value = 8.0
	(skills.find_child("SkillShotSpeed", true, false) as SpinBox).value = 30.0
	(skills.find_child("SkillShotDistance", true, false) as SpinBox).value = 10.0
	var open := skills.find_child("SkillHitLuaOpen", true, false) as Button
	if not _check(open != null, "追尾弾の命中Luaに入口がある"):
		editor.queue_free()
		return
	open.pressed.emit()
	await process_frame
	var dialog := skills.find_child("SkillHitLuaDialog", true, false) as ConfirmationDialog
	var source := dialog.find_child("SkillHitLuaSource", true, false) as CodeEdit
	var trial := dialog.find_child("SkillHitLuaTry", true, false) as Button
	var damage := dialog.find_child("SkillHitLuaDamage", true, false) as SpinBox
	var status := dialog.find_child("SkillHitLuaProblem", true, false) as Label
	source.text = "if true then"
	dialog.get_ok_button().pressed.emit()
	_check(dialog.visible and not status.text.is_empty() and not skill.has("on_hit_lua"),
		"構文エラーは画面に残り作品を変更しない")
	source.text = 'apply_status("missing_status")'
	trial.pressed.emit()
	_check(status.text.contains("missing_status") and not skill.has("on_hit_lua"),
		"見つからない効果IDを試し実行で案内")
	source.text = CODE
	damage.value = 8
	trial.pressed.emit()
	_check(status.text.contains("付けません"), "ダメージが足りない下見は状態なし")
	damage.value = 12
	if DisplayServer.get_name() == "headless":
		trial.pressed.emit()
	else:
		_click_lua_trial(dialog, trial)
		await process_frame
	_check(status.text.contains(EFFECT) and not skill.has("on_hit_lua"), "試すだけでは作品を変更しない")
	var window_rect := Rect2(Vector2(dialog.position), Vector2(dialog.size))
	_check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(window_rect)
		and dialog.get_visible_rect().encloses(trial.get_global_rect())
		and dialog.get_visible_rect().encloses(dialog.get_ok_button().get_global_rect()),
		"試す・保存ボタンとLua欄が1920×1080に収まる")
	var capture := OS.get_environment("VAHREN_HIT_LUA_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080のLua制作画面を撮影")
	dialog.get_ok_button().pressed.emit()
	await process_frame
	fixed = skills.find_child("SkillOnHitEffect", true, false) as OptionButton
	_check(skill.get("on_hit_lua") == CODE and skill.on_hit_effect == "poison" and fixed.disabled,
		"Luaを保存すると従来の選択が控えとして残る")
	var captain: Dictionary = editor.doc.data.persons.filter(func(person: Dictionary) -> bool: return person.id == "pilot")[0]
	var people: OptionButton = skills._people
	for row in people.item_count:
		if editor.doc.data.persons[row].id == "pilot":
			people.select(row)
			people.item_selected.emit(row)
			break
	_check(_press(skills, "選んだ人材に割り当てる") and captain.get("battle_skill") == _skill_id,
		"出撃する人材に制作画面で技を割り当てる")
	var work: Dictionary = editor.doc.data.duplicate(true)
	await _check_rewind_buttons(editor, skills, skill)
	editor.queue_free()
	await process_frame
	_check(_export_hit_lua_work(work), "Lua本文と状態効果を作品に同梱")

# 段階E2：戻る直前のLua・印のLuaの入口。本物のクリックと入力で書き、保存・削除・種類ごとの出方を確かめる。
func _check_rewind_buttons(editor: Node, skills: Node, skill: Dictionary) -> void:
	var rewind := skills.find_child("SkillRewindLuaOpen", true, false) as Button
	var timer := skills.find_child("SkillTimerLuaOpen", true, false) as Button
	if not _check(rewind != null and timer != null and rewind.text == "Luaを書く…" and timer.text == "Luaを書く…",
			"E2 命中する技に「戻る直前のLua」「印のLua」のボタンがある"):
		return
	var cases := [["rewind_lua", "SkillRewindLuaOpen", "SkillRewindLua", 'unit_damage(0, 1)\nlocal x = 1'],
		["timer_lua", "SkillTimerLuaOpen", "SkillTimerLua", "local y = 2"]]
	for row: Array in cases:
		var open := skills.find_child(row[1], true, false) as Button
		await _click_lua_trial(skills.get_window(), open)
		await process_frame
		var dialog := skills.find_child(row[2] + "Dialog", true, false) as ConfirmationDialog
		if not _check(dialog != null and dialog.visible, "E2 %s の画面が開く" % row[0]):
			return
		var source := dialog.find_child(row[2] + "Source", true, false) as CodeEdit
		source.text = "if true then"
		await _click_lua_trial(dialog, dialog.get_ok_button())
		await process_frame
		_check(dialog.visible and not skill.has(row[0]) and not (dialog.find_child(row[2] + "Problem", true, false) as Label).text.is_empty(),
			"E2 %s の構文エラーは画面に残り保存しない" % row[0])
		source.text = ""
		source.grab_focus()
		for ch: String in String(row[3]):
			var key := InputEventKey.new()
			if ch == "\n":
				key.keycode = KEY_ENTER
				key.physical_keycode = KEY_ENTER
				key.unicode = 10
			else:
				key.keycode = ch.to_upper().unicode_at(0) as Key
				key.physical_keycode = key.keycode
				key.unicode = ch.unicode_at(0)
			for down in [true, false]:
				key.pressed = down
				root.push_input(key.duplicate(), true)
		await process_frame
		var typed_ok := _check(source.text == String(row[3]), "E2 %s はキー入力で本文が入った" % row[0])
		if typed_ok:
			print("E2 %s：キー入力で本文が入った（%d文字）" % [row[0], source.text.length()])
		var typed: String = row[3]
		await _click_lua_trial(dialog, dialog.get_ok_button())
		await process_frame
		_check(skill.get(row[0]) == typed and not skill.get(row[0], "").is_empty(), "E2 %s を保存すると技に入る" % row[0])
	_check(skill.get("on_hit_lua") == CODE, "E2 命中時のLuaは変わらない")
	var again := skills.find_child("SkillRewindLuaOpen", true, false) as Button
	_check(again != null and again.text == "Luaを編集…", "E2 保存後はボタンが「Luaを編集…」になる")
	for row: Array in cases:
		await _click_lua_trial(skills.get_window(), skills.find_child(row[1], true, false) as Button)
		await process_frame
		var dialog2 := skills.find_child(row[2] + "Dialog", true, false) as ConfirmationDialog
		(dialog2.find_child(row[2] + "Source", true, false) as CodeEdit).text = "  "
		await _click_lua_trial(dialog2, dialog2.get_ok_button())
		await process_frame
		_check(not skill.has(row[0]), "E2 空にして保存すると %s の欄が消える" % row[0])
	# 補助の技には出る。命中しない種類（回復）には出ない。
	_check(_press(skills, "技を追加", true) and _press(skills, "補助を追加"), "E2 補助の技を追加")
	_check(skills.find_child("SkillRewindLuaOpen", true, false) != null and skills.find_child("SkillTimerLuaOpen", true, false) != null,
		"E2 補助の技にも2つのボタンがある")
	_check(_press(skills, "技を追加", true) and _press(skills, "回復を追加"), "E2 回復の技を追加")
	_check(skills.find_child("SkillRewindLuaOpen", true, false) == null and skills.find_child("SkillTimerLuaOpen", true, false) == null,
		"E2 命中しない種類の技には出ない")

# 動かない敵と短い移動距離で、着弾する刻みを試験しやすくする。
func _export_hit_lua_work(work: Dictionary) -> bool:
	var tile_map := Map.blank_dict(16, 12)
	tile_map.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "東", "role": "defend", "rect": [[7, 5], [8, 7]]},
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
		"lua_archer": stock.archer.merged({"speed": 0.0, "atk": 32.0, "cooldown": 8.0}, true),
		"lua_guard": stock.soldier.merged({"speed": 0.0, "hp": 260.0, "atk": 0.0, "def": 0.0}, true),
	}
	for person: Dictionary in work.persons:
		if person.id == "pilot":
			person.leader = "lua_archer"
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
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから作品を開く道具へ"):
		return
	var editor = game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "保存作品を選ぶ"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.battle_skills[_skill_id].on_hit_lua == CODE and _press(editor, "試遊"),
			"保存したLuaが一致し、普通の試遊を開始"):
		return
	if not _check(_press(game.dialog, "渡し場の評議会　（", true), "作品の勢力を選ぶ"):
		return
	var story: Control = game._story_view
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"), "作品の会話から戦略地図へ"):
		return
	await process_frame
	game.on_map_click(game.base_pos("workshop_west"), MOUSE_BUTTON_LEFT)
	await process_frame
	for row in game.person_list.item_count:
		if game.person_list.get_item_metadata(row) == "pilot":
			game.person_list.select(row)
			game.person_list.item_selected.emit(row)
			break
	if not _check(_press(game, "出撃") and game.selected_base == "workshop_west", "技を割り当てた人材が出撃"):
		return
	game.on_map_click(game.base_pos("workshop_city"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘を開始する"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	battle.sim.set_auto(0, true)
	for step in 240:
		battle.sim.step()
		if not battle.sim.native.get_homing_shots().is_empty():
			break
	var target: int = battle.sim.squad_leader[1]
	if not _check(not battle.sim.native.get_homing_shots().is_empty() and
			battle.sim.native.get_unit_effects(target).is_empty(), "発射しても未命中なら状態を付けない"):
		return
	_save_tick = battle.sim.tick
	_key(KEY_F5)
	var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
	if not _check(int(saved.get("active_battle", {}).get("tick", -1)) == _save_tick, "弾が飛んでいる刻みをF5で保存"):
		return
	if not _check(_press(battle, "保存してタイトルへ"), "通常の操作で戦闘を中断"):
		return
	await scene_changed

func _resume_hit_lua() -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
			and _press(game.dialog, "作品ファイルを選ぶ…"), "通常ロードで移動先の作品を選ぶ"):
		return
	var picker := _last_file(game)
	if not _check(picker != null, "移動先の作品を指定するファイル窓"):
		return
	picker.file_selected.emit(_moved_path.path_join(SCENARIO_FILE))
	await scene_changed
	var battle := current_scene
	if not _check(battle.sim.tick == _save_tick, "移動先から同じ刻みに戻る"):
		return
	var source: int = battle.sim.squad_leader[0]
	var target: int = battle.sim.squad_leader[1]
	var damage := 0.0
	for step in 240:
		battle.sim.step()
		battle.view.on_step()
		var raw: PackedFloat32Array = battle.sim.native.get_events()
		for row in range(0, raw.size(), 5):
			if int(raw[row]) == 0 and int(raw[row + 1]) == source and int(raw[row + 2]) == target:
				damage = raw[row + 4]
				break
		if damage > 0.0:
			break
	var state: PackedInt32Array = battle.sim.native.get_unit_effects(target)
	_check(damage >= 12.0 and state.size() == 3 and state[0] == battle.sim.effect_ids.find(EFFECT) and state[1] == 1,
		"移動後も確定した命中でだけLuaの状態が一重付き、固定の毒は付かない")

# 埋め込んだダイアログにも、表示されているボタンの位置で入力を送る。
func _click_lua_trial(dialog: Window, button: Button) -> void:
	var point := Vector2(dialog.position) + dialog.get_final_transform() * button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var input := InputEventMouseButton.new()
		input.position = point
		input.global_position = point
		input.button_index = MOUSE_BUTTON_LEFT
		input.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		input.pressed = down
		root.push_input(input, true)

func _finish_hit_lua() -> void:
	print("命中Luaを制作し通常出撃　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
