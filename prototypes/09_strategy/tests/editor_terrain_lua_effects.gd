# 地形の作者画面で保存したLuaを、普通の出撃とF5からの再開で確かめる。
extends "res://tests/editor_blank_project_campaign.gd"

const Map := preload("res://scripts/battle_map.gd")
const TerrainLua := preload("res://scripts/terrain_lua.gd")
const TerrainStore := preload("res://scripts/terrain_world.gd")
const Library := preload("res://scripts/library.gd")
const SWAMP := "lua_poison_swamp_547"
const SOURCE := 'log("沼を登録")\nadd_terrain_effect("poison")'

class TerrainLog extends Logger:
	var starts := 0
	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with("[地形Lua:lua_poison_swamp_547] "): starts += 1

var _world := "lua-marsh-" + Crypto.new().generate_random_bytes(8).hex_encode()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path("user://terrain-lua-effect-547-" + _world)
	DirAccess.make_dir_recursive_absolute(_folder)
	var slot: String = _bridge.save_path(0)
	var log := TerrainLog.new()
	OS.add_logger(log)
	var had_save := FileAccess.file_exists(slot)
	if _check(not had_save, "空きの試験用セーブ枠"):
		var path := _folder.path_join("霧の沼.json")
		if await _author_marsh(path):
			await _ordinary_battle(path, log)
		if FileAccess.file_exists(slot): DirAccess.remove_absolute(slot)
	OS.remove_logger(log)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_bridge.restored_battle.clear()
	_bridge.battle_save_id = ""
	DirAccess.remove_absolute(Library.ROOT.path_join(_world).path_join(TerrainStore.FILE))
	DirAccess.remove_absolute(Library.ROOT.path_join(_world))
	var record := TerrainLua.start_context(_world, 1, {}).record_path()
	DirAccess.remove_absolute(record)
	DirAccess.remove_absolute(record.get_base_dir())
	_remove_tree(_folder)
	print("地形Luaの制作と通常戦闘　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _author_marsh(path: String) -> bool:
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	var raw := Map.blank_dict(16, 12)
	raw.name = "霧の沼"
	raw.world = _world
	editor.replace_map(raw, false)
	editor.set_mode("terrain_maker")
	var maker = editor.terrain_maker
	maker._load_world(_world, "poison")
	maker.select_terrain("poison")
	maker.duplicate_terrain()
	maker.form.id_field.text = SWAMP
	maker.form.id_field.text_changed.emit(SWAMP)
	var title := maker.find_child("TerrainMakerName", true, false) as LineEdit
	title.text = "霧の毒沼"
	title.text_changed.emit(title.text)
	var popup: PopupMenu = maker.find_child("TerrainMakerEffects", true, false).get_popup()
	for i in popup.item_count:
		if popup.is_item_checked(i): popup.index_pressed.emit(i)
	maker.form.lua_source.text = SOURCE
	maker.form.lua_source.text_changed.emit()
	(maker.form.get_parent() as ScrollContainer).ensure_control_visible(maker.form.lua_source)
	await process_frame
	var capture := OS.get_environment("VAHREN_TERRAIN_LUA_EFFECT_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "作者画面を記録する")
	_click(maker._save, maker._save.size * 0.5)
	await process_frame
	var definitions := TerrainStore.resolve(editor.common_terrain_defs, _world)
	if not _check(definitions.has(SWAMP) and definitions.get(SWAMP, {}).get("effects", [0]).is_empty(),
		"地形を作るで効果欄を空にしたまま開始Luaを書いて保存"):
		editor.free()
		return false
	editor.free()
	await process_frame
	editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.replace_map(raw, false)
	editor.set_mode("terrain_maker")
	maker = editor.terrain_maker
	maker._load_world(_world, SWAMP)
	_check(maker.form.lua_source.text == SOURCE, "制作画面を開き直してLua本文と改行を読み戻す")
	raw.terrain_palette = {"m": SWAMP, "g": "grass"}
	for y in 12: raw.terrain[y] = "m".repeat(7) + "g".repeat(9)
	raw.deploy = [
		{"name": "湿地側", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "乾地側", "role": "defend", "rect": [[12, 5], [13, 7]]},
	]
	editor.replace_map(raw, false)
	var exported: bool = editor._export_map(path)
	editor.free()
	return _check(exported, "自作の沼を置いた地図をゲーム用に書き出す")


func _ordinary_battle(path: String, log: TerrainLog) -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "水路の街の見本を遊ぶ"), "通常タイトルで練習用の戦略作品を選ぶ"):
		return
	# この試験は湿地への出撃を扱う。戦略開始時の行動順の乱数で待たないように設定する。
	for faction: Dictionary in game._workshop_scenario.factions:
		if faction.id == "blue": faction.initiative = 90
		elif faction.id == "red": faction.initiative = 30
	for base: Dictionary in game._workshop_scenario.bases:
		if base.id == "workshop_city": base.maps = {"default": path}
	var base_unit: Dictionary = Loader.load_json("res://data/units.json").soldier
	game._workshop_scenario.unit_defs = {
		"bog_pilot": base_unit.merged({"name": "沼の試験兵", "speed": 0.0, "atk": 0}, true),
		"bog_keeper": base_unit.merged({"name": "乾地の試験兵", "speed": 0.0, "atk": 0}, true),
	}
	for person: Dictionary in game._workshop_scenario.persons:
		if person.id == "pilot":
			person.leader = "bog_pilot"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "bog_keeper"
			person.troops = 0
	if not _check(_press(game.dialog, "渡し場の評議会　（", true) and game._story_view != null, "普通の勢力選択から開始"):
		return
	var story: Control = game._story_view
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"), "分岐の会話から戦略地図へ"):
		return
	if not _check(game.core.is_player_turn(), "評議会の戦略ターンに出撃する"):
		return
	_click(game.overlay, game.base_pos("workshop_west"))
	await process_frame
	if not _check(_click_item(game.person_list, "pilot") and _press(game, "出撃"), "人材を通常出撃の画面で選ぶ"):
		return
	_click(game.overlay, game.base_pos("workshop_city"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "戦略画面から自作の沼へ通常出撃"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	if not _check(sim.map.name == "霧の沼" and sim.map.terrain_defs[SWAMP].effects == [{"id":"poison","stacks":1}]
		and log.starts == 1, "標準の戦闘開始でLuaの指定だけを一度反映"):
		return
	while sim.tick < sim.rate(): sim.step()
	var attacker: int = sim.squad_leader[sim.stage_squad_ids[0]]
	_check(sim.hp[attacker] == sim.max_hp[attacker] - 2.0 and _has_poison(sim, attacker),
		"通常戦闘の沼に立つ人材が既存の毒効果で2ダメージを受ける")
	var previous: PackedByteArray = sim.capture_checkpoint()
	_key(KEY_F5)
	var save: Variant = Loader.load_json(_bridge.save_path(0))
	if not _check(save is Dictionary and save.get("active_battle", {}).get(TerrainLua.SAVED_EFFECTS) == [[SWAMP, "poison", 1.0]],
		"F5のセーブに正規化済みの地形Luaの指定を収める"):
		return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true), "通常タイトルの読込から途中戦闘を再開"):
		return
	await scene_changed
	battle = current_scene
	_check(battle.paused and battle.sim.capture_checkpoint() == previous and log.starts == 1
		and _has_poison(battle.sim, attacker), "毒・刻みを復元し、地形Luaを再度実行しない")


func _has_poison(sim, unit: int) -> bool:
	var state: PackedInt32Array = sim.native.get_unit_effects(unit)
	for i in range(0, state.size(), 3):
		if sim.effect_ids[state[i]] == "poison": return true
	return false