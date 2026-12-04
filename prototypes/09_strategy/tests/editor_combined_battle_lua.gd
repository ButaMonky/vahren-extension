# 同じ戦場の地形Luaと命中Luaを、制作と通常出撃から別プロフィールでのF5再開まで確かめる。
extends "res://tests/editor_skill_hit_lua.gd"

const TerrainLua := preload("res://scripts/terrain_lua.gd")
const TerrainStore := preload("res://scripts/terrain_world.gd")
const MapEditor := preload("res://scenes/editor.tscn")
const TERRAIN_CODE := 'log("共存する毒沼を登録")\nadd_terrain_effect("poison")'
const RECEIPT := "引渡し.json"
const SAVE_COPY := "戦闘中.json"

class TerrainLog extends Logger:
	var starts := 0
	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with("[地形Lua:poison] 共存する毒沼を登録"): starts += 1

var _log := TerrainLog.new()
var _transfer := ""
var _world := "lua-combo-" + Crypto.new().generate_random_bytes(8).hex_encode()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	var slot := ProjectSettings.globalize_path(_bridge.save_path(0))
	var mode := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("send=") or arg.begins_with("receive="):
			mode = arg.get_slice("=", 0)
			_transfer = arg.trim_prefix(mode + "=").simplify_path()
	if mode.is_empty():
		_transfer = ProjectSettings.globalize_path("user://battle-lua-553-" + _world)
	if not _check(not FileAccess.file_exists(slot), "試験専用の空き保存枠を使う"):
		_finish_combined()
		return
	OS.add_logger(_log)
	if mode != "receive":
		await _send_work()
	if _failed == 0 and mode != "send":
		if FileAccess.file_exists(slot): DirAccess.remove_absolute(slot)
		_log.starts = 0
		await _receive_work(slot, mode == "receive")
	OS.remove_logger(_log)
	if FileAccess.file_exists(slot): DirAccess.remove_absolute(slot)
	if mode.is_empty() and DirAccess.dir_exists_absolute(_transfer):
		_folder = _transfer
		_remove_tree(_transfer)
	_finish_combined()


func _send_work() -> void:
	if not _check(not DirAccess.dir_exists_absolute(_transfer) and DirAccess.make_dir_recursive_absolute(_transfer) == OK,
		"引渡し専用の新規フォルダーを作る"):
		return
	_folder = _transfer.path_join("作者の作品")
	_moved_path = _transfer.path_join("移設した作品")
	_fixture_path = _transfer.path_join("作者の地図.json")
	if not await _author_terrain():
		return
	await _author_hit_lua()
	if _failed != 0:
		return
	await _start_combined_battle(_folder.path_join(SCENARIO_FILE))
	if _failed != 0:
		return
	var persisted := TerrainLua.start_context(_world, 0, {}).record_path()
	_check(_log.starts == 1 and FileAccess.file_exists(persisted), "作者側で開始Luaを一度実行して記録した")
	# 受け取る側へは作品とF5の枠だけを移す。制作元の地形台帳とLuaの保存値は渡さない。
	var saved := FileAccess.file_exists(_transfer.path_join(SAVE_COPY))
	var moved: bool = DirAccess.rename_absolute(_folder, _moved_path) == OK
	if not _check(saved and moved and not DirAccess.dir_exists_absolute(_folder), "元の作品を移し、F5の保存枠を引き渡す"):
		return
	DirAccess.remove_absolute(_fixture_path)
	DirAccess.remove_absolute(persisted)
	DirAccess.remove_absolute(persisted.get_base_dir())
	var file := FileAccess.open(_transfer.path_join(RECEIPT), FileAccess.WRITE)
	if _check(file != null, "別の起動に作品と保存枠の場所を引き渡す"):
		file.store_string(JSON.stringify({"world": _world, "skill": _skill_id, "tick": _save_tick}))
		file.close()


func _author_terrain() -> bool:
	var editor = MapEditor.instantiate()
	root.add_child(editor)
	await process_frame
	var catalog := _transfer.path_join("作者の地形台帳")
	editor.terrain_library_root = catalog
	var raw := Map.blank_dict(16, 12)
	raw.name = "二つのLuaを使う沼"
	raw.world = _world
	editor.replace_map(raw, false)
	editor.set_mode("terrain_maker")
	var maker = editor.terrain_maker
	maker._load_world(_world, "poison")
	maker.select_terrain("poison")
	var popup: PopupMenu = maker.find_child("TerrainMakerEffects", true, false).get_popup()
	for i in popup.item_count:
		if popup.is_item_checked(i): popup.index_pressed.emit(i)
	maker.form.lua_source.text = TERRAIN_CODE
	maker.form.lua_source.text_changed.emit()
	await process_frame
	_click(maker._save, maker._save.size * 0.5)
	await process_frame
	var stored: Dictionary = TerrainStore.resolve(editor.common_terrain_defs, _world, catalog).get("poison", {})
	if not _check(stored.get("effects", [0]).is_empty() and stored.get(TerrainLua.FIELD) == TERRAIN_CODE,
		"地形を作るで固定効果を外し、Luaだけの沼を保存し直す"):
		editor.free()
		return false
	raw.terrain_palette = {"p": "poison", "g": "grass"}
	for row in 12: raw.terrain[row] = "p".repeat(6) + "g".repeat(10)
	raw.deploy = [
		{"name": "湿地側", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "乾地側", "role": "defend", "rect": [[7, 5], [8, 7]]},
	]
	# この地図内に、制作画面から読んだ既存IDの上書きだけを移す。
	raw.terrain_overrides = {"poison": {"effects": stored.effects, TerrainLua.FIELD: stored[TerrainLua.FIELD]}}
	editor.replace_map(raw, false)
	var exported: bool = editor._export_map(_fixture_path)
	editor.free()
	DirAccess.remove_absolute(catalog.path_join(_world).path_join(TerrainStore.FILE))
	DirAccess.remove_absolute(catalog.path_join(_world))
	DirAccess.remove_absolute(catalog)
	return _check(exported and not DirAccess.dir_exists_absolute(catalog), "地図を出力し作者側の地形台帳を外す")


# 既存の作者画面で保存した技を、周期と飛行中の状態が同時に存在する小地図へ割り当てる。
func _export_hit_lua_work(work: Dictionary) -> bool:
	work.battle_skills[_skill_id].speed = 2.0
	for faction: Dictionary in work.factions:
		if faction.id == "blue": faction.initiative = 90
		elif faction.id == "red": faction.initiative = 30
	for base: Dictionary in work.bases:
		if base.id == "workshop_city":
			base.maps = {"default": _fixture_path}
			base.battle_gimmicks = []
	var stock: Dictionary = Loader.load_json("res://data/units.json")
	work.unit_defs = {
		"dual_lua_archer": stock.archer.merged({"speed": 0.0, "hp": 220, "atk": 32, "cooldown": 3.0}, true),
		"dual_lua_guard": stock.soldier.merged({"speed": 0.0, "hp": 260, "atk": 0, "def": 0}, true),
	}
	for person: Dictionary in work.persons:
		if person.id == "pilot":
			person.leader = "dual_lua_archer"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "dual_lua_guard"
			person.troops = 0
	var writer := Authoring.new()
	writer.begin_trial_edit(work, {})
	var exported := writer.export_portable(_folder)
	if exported != OK: print(writer.problem)
	return exported == OK


func _start_combined_battle(path: String) -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから作品を開く"):
		return
	var editor = game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "書き出した作品を選ぶ"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.battle_skills[_skill_id].on_hit_lua == CODE
		and _press(editor, "試遊") and _press(game.dialog, "渡し場の評議会　（", true),
		"保存した命中Luaを持つ作品を通常に試遊"):
		return
	var story: Control = game._story_view
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ")
		and game.core.is_player_turn(), "作品の分岐から通常の戦略ターンへ"):
		return
	game.on_map_click(game.base_pos("workshop_west"), MOUSE_BUTTON_LEFT)
	await process_frame
	for row in game.person_list.item_count:
		if game.person_list.get_item_metadata(row) == "pilot":
			game.person_list.select(row)
			game.person_list.item_selected.emit(row)
			break
	if not _check(_press(game, "出撃"), "技を割り当てた人材を出撃させる"):
		return
	game.on_map_click(game.base_pos("workshop_city"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃で沼の戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var target: int = sim.squad_leader[sim.stage_squad_ids[1]]
	sim.set_auto(0, true)
	for frame in 180:
		if sim.tick >= sim.rate() and not sim.native.get_homing_shots().is_empty():
			break
		sim.step()
	if not _check(not sim.native.get_homing_shots().is_empty() and sim.hp[caster] < sim.max_hp[caster]
		and sim.hp[target] == sim.max_hp[target] and _effects(sim, caster) == ["poison"] and _effects(sim, target).is_empty(),
		"沼の兵だけが毒で既に減り、乾地の敵に向かう追尾弾は未着弾"):
		return
	print("保存前 tick=%d　沼のHP %.1f→%.1f" % [sim.tick, sim.max_hp[caster], sim.hp[caster]])
	_save_tick = sim.tick
	_key(KEY_F5)
	var record: Variant = Loader.load_json(_bridge.save_path(0))
	if not _check(record is Dictionary and int(record.get("active_battle", {}).get("tick", -1)) == _save_tick
		and record.active_battle.get(TerrainLua.SAVED_EFFECTS) == [["poison", "poison", 1.0]]
		and DirAccess.copy_absolute(ProjectSettings.globalize_path(_bridge.save_path(0)), _transfer.path_join(SAVE_COPY)) == OK,
		"通常のF5で保存した毒の定義と未着弾の刻みをそのまま引き渡す"):
		return
	if _check(_press(battle, "保存してタイトルへ"), "通常操作で途中の戦闘をタイトルへ中断"):
		await scene_changed


func _receive_work(slot: String, fresh_profile: bool) -> void:
	var receipt: Variant = Loader.load_json(_transfer.path_join(RECEIPT))
	if not _check(receipt is Dictionary, "引渡しの目録を開く"):
		return
	_world = receipt.world
	_skill_id = receipt.skill
	_save_tick = int(receipt.tick)
	_folder = _transfer.path_join("作者の作品")
	_moved_path = _transfer.path_join("移設した作品")
	var persisted := TerrainLua.start_context(_world, 0, {}).record_path()
	if not _check(not FileAccess.file_exists(persisted) and not DirAccess.dir_exists_absolute(_folder)
		and not DirAccess.dir_exists_absolute(_transfer.path_join("作者の地形台帳")),
		"受取側に元の作品・地形台帳・Luaの実行記録がない"):
		return
	var made := DirAccess.make_dir_recursive_absolute(slot.get_base_dir())
	if not _check(made == OK and DirAccess.copy_absolute(_transfer.path_join(SAVE_COPY), slot) == OK,
		"移動先へ持ち運んだ通常の戦闘枠を読む"):
		return
	var saved: Dictionary = Loader.load_json(slot)
	var before := Marshalls.base64_to_raw(String(saved.active_battle.checkpoint))
	var game := await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
		and _press(game.dialog, "作品ファイルを選ぶ…") and _last_file(game) != null,
		"通常タイトルから移動先の作品を選んで再開"):
		return
	_last_file(game).file_selected.emit(_moved_path.path_join(SCENARIO_FILE))
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var target: int = sim.squad_leader[sim.stage_squad_ids[1]]
	if not _check(battle.paused and sim.tick == _save_tick and sim.capture_checkpoint() == before
		and _effects(sim, caster) == ["poison"] and _effects(sim, target).is_empty()
		and not sim.native.get_homing_shots().is_empty(),
		"途中の毒と未着弾の弾を同じ刻みに直す"):
		return
	var caster_hp: float = sim.hp[caster]
	var impact := 0.0
	var impact_tick := -1
	var poison_tick := -1
	var first_poison_hp := caster_hp
	var no_early_hit_effect := true
	for frame in 180:
		sim.step()
		battle.view.on_step()
		if poison_tick < 0 and sim.hp[caster] < caster_hp:
			poison_tick = sim.tick
			first_poison_hp = sim.hp[caster]
		var events: PackedFloat32Array = sim.native.get_events()
		for row in range(0, events.size(), 5):
			if int(events[row]) == 0 and int(events[row + 1]) == caster and int(events[row + 2]) == target:
				if impact_tick < 0:
					impact = events[row + 4]
					impact_tick = sim.tick
		if impact_tick < 0:
			no_early_hit_effect = no_early_hit_effect and _effects(sim, target).is_empty()
		if impact_tick >= 0 and poison_tick >= 0:
			break
	print("再開後 初回の毒 tick=%d、HP %.1f→%.1f、命中 tick=%d ダメージ %.1f" % [poison_tick, caster_hp, first_poison_hp, impact_tick, impact])
	_check(poison_tick > _save_tick and poison_tick <= _save_tick + sim.rate() and _effects(sim, caster) == ["poison"],
		"再開後にも沼の兵の毒が周期どおりに効く")
	_check(no_early_hit_effect and impact >= 12.0 and _effects(sim, target) == [EFFECT],
		"乾地の敵には実命中で命中Luaの別効果だけが付き、固定指定の毒は付かない")
	_check(_log.starts == 0 and not FileAccess.file_exists(persisted), "開始Luaは再開で再実行・記録されない")
	if fresh_profile:
		_check(_bridge.core.portable_work.path == _moved_path.path_join(SCENARIO_FILE),
			"別プロフィールの戦闘は移設先の作品を参照")
	var capture := OS.get_environment("VAHREN_COMBINED_BATTLE_LUA_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "再開後の実際の戦闘画面を記録")


func _effects(sim, unit: int) -> Array[String]:
	var effects: Array[String] = []
	var state: PackedInt32Array = sim.native.get_unit_effects(unit)
	for i in range(0, state.size(), 3):
		effects.append(sim.effect_ids[state[i]])
	return effects


func _finish_combined() -> void:
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_bridge.restored_battle.clear()
	_bridge.battle_save_id = ""
	print("地形と追尾弾のLua　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))