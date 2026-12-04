# 制作画面から通常出撃し、作品を移した先から着弾の予約を再開する。
extends "res://tests/editor_active_battle_save.gd"

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const WORK := "user://impact-followup-529-work/"
const MAP_FILE := "user://impact-followup-529-map.json"
const MOVED := "user://impact-followup-moved/"
var _authored_work: Dictionary = {}
var _parent := ""
var _child := ""
var _landing := -1
var _created_preset := ""
var _range_end := OS.get_environment("VAHREN_FOLLOWUP_RANGE_END") == "1"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path(WORK).trim_suffix("/")
	var moved := ProjectSettings.globalize_path(MOVED).trim_suffix("/")
	var path: String = _bridge.save_path(0)
	if _check(not FileAccess.file_exists(path) and not FileAccess.file_exists(MAP_FILE)
			and not DirAccess.dir_exists_absolute(_folder) and not DirAccess.dir_exists_absolute(moved),
			"空の試験用保存枠と移設先"):
		await _author()
		if _failed == 0:
			await _begin()
		if _failed == 0 and _check(DirAccess.rename_absolute(_folder, moved) == OK
				and not DirAccess.dir_exists_absolute(_folder), "元の場所を消して作品を移設"):
			await _resume()
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(MAP_FILE)
		if not _created_preset.is_empty():
			DirAccess.remove_absolute(_created_preset)
		if DirAccess.dir_exists_absolute(_folder):
			_remove_tree(_folder)
		if DirAccess.dir_exists_absolute(moved):
			_folder = moved
			_remove_tree(moved)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("着弾後の技を制作し通常戦闘から再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author() -> void:
	var preset := {"format": Presets.FORMAT, "version": float(Presets.VERSION),
		"name": "着弾後の試験の煙 %d" % OS.get_process_id(), "span": 0.48,
		"emitter": {"rate": 1.0, "lifetime": 0.48, "angle": 0.0, "spread": 0.0,
			"speed": 0.0, "gravity": 0.0, "seed": 352.0},
		"properties": {"color": "#a0e8d3", "size": 28.0}, "keys": {}}
	if not _check(Presets.save_new(Presets.DIRECTORY, preset).is_empty(), "設置技の粒子を用意"):
		return
	_created_preset = Presets.DIRECTORY.path_join(String(preset.name).to_lower().sha256_text() + ".json")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "戦略エディターから技の画面を開く"):
		editor.queue_free()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "技を追加", true) and _press(dialog, "地面に残る技を追加"), "設置技を画面で追加する"):
		editor.queue_free()
		return
	_child = dialog._active
	for key in ["GroundPlaceParticles", "GroundHitParticles"]:
		var particles := dialog.find_child(key, true, false) as OptionButton
		var chosen := false
		if particles != null:
			for index in particles.item_count:
				if particles.get_item_text(index) == preset.name:
					particles.select(index)
					particles.item_selected.emit(index)
					chosen = true
					break
		_check(chosen, "設置技の設定画面で粒子を選ぶ " + key)
	if not _check(_press(dialog, "技を追加", true) and _press(dialog, "追尾弾を追加"), "着弾させる追尾弾も画面で追加する"):
		editor.queue_free()
		return
	_parent = dialog._active
	var picker := dialog.find_child("SkillImpactFollowup", true, false) as OptionButton
	var delay := dialog.find_child("SkillImpactFollowupDelay", true, false) as SpinBox
	var preview := dialog.find_child("SkillPreview", true, false)
	var seek := dialog.find_child("SkillPreviewTime", true, false) as Slider
	var selected := -1
	if picker != null:
		for index in picker.item_count:
			if picker.get_item_metadata(index) == _child:
				selected = index
	if not _check(selected > 0 and delay != null and not delay.editable and seek != null,
			"作品の設置技が選べ、未選択では遅れを指定できない"):
		editor.queue_free()
		return
	picker.select(selected)
	picker.item_selected.emit(selected)
	delay.value = 0.4
	(dialog.find_child("SkillReach", true, false) as SpinBox).value = 8.0
	(dialog.find_child("SkillShotSpeed", true, false) as SpinBox).value = 30.0
	(dialog.find_child("SkillShotDistance", true, false) as SpinBox).value = 10.0
	_check(delay.editable and preview.followup_state() == {"active": 0, "pending": 0},
		"設置技を選ぶと遅れを編集でき、発射前には予約も円もない")
	seek.value = 0.35
	_check(preview.followup_state() == {"active": 0, "pending": 1}, "命中の後、発動までの待ち時間を下見")
	seek.value = 0.70
	_check(preview.followup_state() == {"active": 1, "pending": 0}, "遅れが過ぎると設置技の円を下見")
	var trigger := dialog.find_child("SkillImpactFollowupTrigger", true, false) as OptionButton
	_check(trigger != null and not trigger.disabled and trigger.selected == 0, "従来の設置技は命中が初期値")
	if trigger != null:
		trigger.select(1)
		trigger.item_selected.emit(1)
		seek.value = 0.40
		_check(preview.followup_state() == {"active": 0, "pending": 1}, "射程切れの後に予約が始まる")
		seek.value = 0.75
		_check(preview.followup_state() == {"active": 1, "pending": 0}
			and preview.impact_followup.trigger == "range_end", "射程切れの設置技を下見")
		if not _range_end:
			trigger.select(0)
			trigger.item_selected.emit(0)
			seek.value = 0.70
	var capture := OS.get_environment("VAHREN_FOLLOWUP_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080の制作画面を撮影")
	seek.value = 0.0
	_check(preview.followup_state() == {"active": 0, "pending": 0}, "下見を戻すと発動状態も戻る")
	if _range_end:
		(dialog.find_child("SkillShotDistance", true, false) as SpinBox).value = 2.0
	var parent: Dictionary = editor.doc.data.battle_skills[_parent]
	var label: String = parent.name
	parent.name = ""
	dialog._delete_skill(_child)
	_check(editor.doc.data.battle_skills.has(_child), "参照している技の名前が空でも設置技を削除できない")
	parent.name = label
	var captain: Dictionary = editor.doc.data.persons.filter(func(person: Dictionary) -> bool: return person.id == "pilot")[0]
	_check(_press(dialog, "選んだ人材に割り当てる") and captain.get("battle_skill") == _parent,
		"制作画面で実際に出撃するイサへ追尾弾を割り当てる")
	_authored_work = editor.doc.data.duplicate(true)
	editor.queue_free()
	await process_frame


func _install_fixture(game: Node) -> bool:
	var work := _authored_work.duplicate(true)
	var tile_map := Map.blank_dict(16, 12)
	tile_map.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "東", "role": "defend", "rect": [[7, 5], [8, 7]]},
	]
	var file := FileAccess.open(MAP_FILE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(Map.dict_to_text(tile_map))
	file.close()
	for base: Dictionary in work.bases:
		if base.id == "workshop_city":
			base.maps = {"default": ProjectSettings.globalize_path(MAP_FILE)}
			base.battle_gimmicks = []
	var defs: Dictionary = Loader.load_json("res://data/units.json")
	work.unit_defs = {
		"followup_archer": defs.archer.merged({"speed": 0.0, "atk": 32, "cooldown": 8.0}, true),
		"followup_guard": defs.soldier.merged({"speed": 0.0, "hp": 260, "atk": 0, "def": 0}, true),
	}
	for person: Dictionary in work.persons:
		if person.id == "pilot":
			person.leader = "followup_archer"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "followup_guard"
			person.troops = 0
	var writer := Authoring.new()
	writer.begin_trial_edit(work, {})
	if writer.export_portable(_folder) != OK:
		print(writer.problem)
		return false
	var scenario_path := _folder.path_join(SCENARIO_FILE)
	var receiver := Authoring.new()
	if receiver.open(scenario_path) != OK:
		print(receiver.problem)
		return false
	game._workshop_scenario = receiver.data
	game._workshop_portable_work = BundleAssets.portable_identity(scenario_path)
	var expected := {"skill": _child, "delay": 0.4}
	if _range_end:
		expected.trigger = "range_end"
	return receiver.data.battle_skills[_parent].impact_followup == expected


func _begin() -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "水路の街の見本を遊ぶ") and _install_fixture(game)
			and _press(game.dialog, "渡し場の評議会　（", true), "保存した作品をタイトルから選ぶ"):
		return
	var story: Control = game._story_view
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"), "作品の会話から戦略地図へ"):
		return
	await process_frame
	game.on_map_click(game.base_pos("workshop_west"), MOUSE_BUTTON_LEFT)
	for row in game.person_list.item_count:
		if game.person_list.get_item_metadata(row) == "pilot":
			game.person_list.select(row)
			game.person_list.item_selected.emit(row)
			break
	if not _check(game.selected_base == "workshop_west" and _press(game, "出撃"),
			"作品で技を使う人材が出撃する"):
		return
	game.on_map_click(game.base_pos("workshop_city"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘を開始する"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	battle.sim.set_auto(0, true)
	var seen_flight := false
	for step in 280:
		battle.sim.step()
		battle.view.on_step()
		if _range_end:
			var flying: bool = not battle.sim.native.get_homing_shots().is_empty()
			if seen_flight and not flying:
				_landing = battle.sim.tick
				break
			seen_flight = flying
			continue
		var events: PackedFloat32Array = battle.sim.native.get_events()
		for row in range(0, events.size(), 5):
			if int(events[row]) == 0 and int(events[row + 1]) == battle.sim.squad_leader[0]:
				_landing = battle.sim.tick
				break
		if _landing >= 0:
			break
	if not _check(_landing > 0 and battle.sim.native.get_ground_fields().is_empty(),
			"通常戦闘で弾が消え、設置技がまだ出ていない刻みを選ぶ"):
		return
	_check(battle.view._ground_skill_particles != null and battle.view._ground_skill_particles.plays.is_empty(),
		"親の直撃で子の粒子を先に出さない")
	_key(KEY_F5)
	var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
	_check(int(saved.get("active_battle", {}).get("tick", -1)) == _landing, "飛行終了直後の予約を通常のF5で保存")
	if not _check(_press(battle, "保存してタイトルへ"), "通常の操作で戦闘を中断する"):
		return
	await scene_changed


func _resume() -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
			and _press(game.dialog, "作品ファイルを選ぶ…"), "通常ロードで移設先の作品を要求される"):
		return
	var picker := _last_file(game)
	if not _check(picker != null, "移設した作品を選べる"):
		return
	picker.file_selected.emit(ProjectSettings.globalize_path(MOVED.path_join(SCENARIO_FILE)))
	await process_frame
	if not _check(current_scene != game and current_scene.sim.tick == _landing, "移設先から正しい刻みで再開"):
		return
	var battle := current_scene
	var reference: Object = ClassDB.instantiate("BattleNative")
	if not _check(reference.restore_checkpoint(battle.sim.native.capture_checkpoint()), "同じ予約を描画なしの戦闘にも復元"):
		return
	var visible := PackedInt32Array()
	var correct := true
	var same := true
	var placed_particle := false
	var hit_particle := false
	var enemies_in_field := 0
	for delta in range(1, 15):
		battle.sim.step()
		battle.view.on_step()
		reference.step()
		same = same and reference.checksum() == battle.sim.checksum() and reference.get_events() == battle.sim.native.get_events()
		var fields: PackedFloat32Array = battle.sim.native.get_ground_fields()
		if not fields.is_empty():
			visible.append(delta)
			correct = correct and fields.size() == 7
		if delta == 12 and battle.view._ground_skill_particles != null:
			var phases: Array = battle.view._ground_skill_particles.plays.map(func(play: Dictionary) -> String: return play.phase)
			placed_particle = "place" in phases
			hit_particle = "hit" in phases
			if fields.size() == 7:
				var center := Vector2(fields[1], fields[2])
				var positions: PackedVector2Array = battle.sim.native.get_positions()
				for index in positions.size():
					if battle.sim.team[index] != battle.sim.team[int(fields[0])] \
							and positions[index].distance_to(center) <= fields[3] + 0.35:
						enemies_in_field += 1
	_check(correct and visible == PackedInt32Array([12, 13, 14]),
		"12刻み後から円が描かれ、保留分は一度だけ発動する")
	if _range_end:
		_check(placed_particle and not hit_particle and enemies_in_field == 0,
			"空の場所に設置粒子が出て、命中粒子は出ない")
	else:
		_check(placed_particle and hit_particle, "子の設置技で選んだ粒子が発動とともに出る")
	_check(same, "描画と粒子の有無で命中と発動順が変わらない")
