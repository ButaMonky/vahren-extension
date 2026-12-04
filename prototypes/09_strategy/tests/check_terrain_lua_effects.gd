# 自作地形の開始Luaが、既存の毒・飛行・耐性と戦闘の途中記録につながることを確かめる。
extends SceneTree

const Lua := preload("res://scripts/terrain_lua.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const MARSH := "author_marsh_547"
const SEED := 547
const SCRIPT := 'add_terrain_effect("poison")\nadd_terrain_effect("poison", 1)'
var _ok := 0
var _ng := 0
var _api: Script = Lua
var _world := "lua-model-" + Crypto.new().generate_random_bytes(8).hex_encode()


func _initialize() -> void:
	if _check(_api.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "apply_effects"), "戦闘開始Luaの登録結果を地形へ戻す入口がある"):
		_run()
		var record := Lua.start_context(_world, 1, {}).record_path()
		DirAccess.remove_absolute(record)
		DirAccess.remove_absolute(record.get_base_dir())
	print("地形Luaから状態効果　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _run() -> void:
	var authored := _data(SCRIPT)
	var plain := _data("")
	var original := _live(authored)
	var control := _live(plain)
	var declarations: Array = authored.get("terrain_lua_effects", [])
	_check(declarations == [[MARSH, "poison", 1]], "同じ効果をLuaで二度指定しても一つだけを記録する")
	_check(original.map.terrain_defs[MARSH].effects == [{"id": "poison", "stacks": 1}]
		and authored.terrains[MARSH].effects.is_empty() and plain.terrains[MARSH].effects.is_empty(),
		"毒の定義はこの戦闘だけに追加し、元の地形台帳と対照には残さない")
	if not _check(original.prepare_checkpoint(), "戦闘開始時の追加を初期の照合に含める"):
		return
	for i in 30:
		original.step()
		control.step()
	_check(_has_poison(original, 0) and original.hp[0] == original.max_hp[0] - 2.0
		and not _has_poison(control, 0) and control.hp[0] == control.max_hp[0],
		"追加した毒沼は歩兵に毒をかけて体力を減らす。Luaのない同じ地形は変えない")
	_check(not _has_poison(original, 1) and not _has_poison(original, 2) and not _has_poison(original, 3)
		and original.hp[1] == original.max_hp[1] and original.hp[2] == original.max_hp[2] and original.hp[3] == control.hp[3],
		"毒への耐性、飛行、隣の乾地にいる兵は従来どおり")
	var record := original.capture_checkpoint()
	var reopened := _data(SCRIPT)
	reopened.terrain_lua_effects = JSON.parse_string(JSON.stringify(declarations))
	var restored := _new_sim(reopened)
	if _check(not record.is_empty() and restored != null and restored.prepare_checkpoint() and restored.restore_checkpoint(record),
		"JSONに出した正規化済みの登録で途中に戻り、初期Luaを呼び直さない"):
		original.step()
		restored.step()
		_check(restored.capture_checkpoint() == original.capture_checkpoint() and _has_poison(restored, 0),
			"途中から一刻み進むと毒と戦闘の状態が一致")
	var tampered := _data(SCRIPT)
	tampered.terrain_lua_effects = [[MARSH, "heal", 1]]
	var altered := _new_sim(tampered)
	_check(altered != null and altered.prepare_checkpoint() and not altered.restore_checkpoint(record),
		"別の有効な効果にすり替えた途中記録は初期定義と合わず拒否")
	_check(_live(_data('add_terrain_effect("poison")\nmissing_command()')).map.terrain_defs[MARSH].effects.is_empty(),
		"Luaが途中でエラーなら先に指定していた毒も登録しない")
	_check(_live(_data('add_terrain_effect("unknown_terrain_547")')).map.terrain_defs[MARSH].effects.is_empty(),
		"未登録の効果IDでは地形の効果を追加しない")
	_check(_live(_data('add_terrain_effect("poison", 0.5)')).map.terrain_defs[MARSH].effects.is_empty(),
		"重数の端数は拒否する")
	var invalid := _data(SCRIPT)
	invalid.terrain_lua_effects = [[MARSH, "poison", 1], [MARSH, "missing", 1]]
	var empty_map := Map.new()
	empty_map.setup(invalid.map, invalid.terrains, invalid.rules, invalid.objects)
	var result: String = _api.apply_effects(empty_map, invalid.terrain_lua_effects, invalid.effects)
	_check(not result.is_empty() and empty_map.terrain_defs[MARSH].effects.is_empty(),
		"壊れた復元用の登録は、正しい項目を含んでいても部分適用しない")
	_check_auto()
	var old := _new_sim(_data(SCRIPT))
	_check(old != null and old.map.terrain_defs[MARSH].effects.is_empty(),
		"追加項目のない従来形式の再開では開始Luaを実行しない")



# 自動戦闘では攻撃力のない兵を沼と乾地に置く。最初の毒だけで戦闘が決まる。
func _check_auto() -> void:
	var raw := Map.blank_dict(12, 6)
	raw.world = _world
	raw.terrain_palette = {"g": "grass", "s": "sand"}
	for y in 6: raw.terrain[y] = "ggggssssssss"
	raw.terrain_overrides = {"grass": {Lua.FIELD: SCRIPT}}
	var path := OS.get_temp_dir().path_join(_world + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "自動戦闘用の沼と乾地の地図を保存する"):
		return
	file.store_string(JSON.stringify(raw))
	file.close()
	var stock: Dictionary = Loader.load_json("res://data/units.json").soldier
	var stage := {"map": path, "_seed": SEED, "_attack_team": 0, "_owners": ["湿地", "乾地"],
		"unit_defs": {"bog_auto_547": stock.merged({"name": "試験兵", "hp": 2, "atk": 0, "speed": 0.0}, true)},
		"squads": [
			{"leader": "bog_auto_547", "team": 0, "x": 1.5, "y": 2.5, "facing": [1, 0], "troops": [], "hold": true},
			{"leader": "bog_auto_547", "team": 1, "x": 9.5, "y": 3.5, "facing": [-1, 0], "troops": [], "hold": true},
		]}
	var result := StrategyBattle.run_auto(stage)
	DirAccess.remove_absolute(path)
	_check(result.winner == "defend" and result.survivors["湿地"].leader == false
		and result.survivors["乾地"].leader == true and result.ticks == 30,
		"自動戦闘の沼でも1秒で効果が出る。戦闘で攻撃せず、乾地の兵は残る")


func _data(source: String) -> Dictionary:
	var data := Loader.load_all()
	data.terrains[MARSH] = data.terrains.grass.duplicate(true)
	data.terrains[MARSH].name = "自作の毒沼"
	data.terrains[MARSH].effects = []
	data.terrains[MARSH][Lua.FIELD] = source
	data.units.immune_547 = data.units.soldier.duplicate(true)
	data.units.immune_547.resist = {"poison": 1.0}
	var m := Map.blank_dict(12, 6)
	m.name = "地形Luaの試験"
	m.world = _world
	m.terrain_palette = {"m": MARSH, "g": "grass"}
	for i in 6:
		m.terrain[i] = "mmmmgggggggg"
	data.map = m
	var squads: Array[Dictionary] = []
	for item: Array in [["soldier", 0, 1.5, 1.5], ["immune_547", 0, 2.5, 3.5], ["griffin", 0, 1.5, 4.5],
			["soldier", 0, 9.5, 3.5], ["soldier", 1, 10.5, 5.5]]:
		squads.append({"leader": item[0], "team": item[1], "x": item[2], "y": item[3],
			"facing": [1, 0], "troops": [], "hold": true})
	data.stage = {"squads": squads}
	data.gimmicks = []
	return data


func _live(data: Dictionary) -> Sim:
	var entry := Callable(Active, "make_sim")
	var sim: Sim = entry.call(data, SEED, data.stage)
	for t in 2: sim.set_auto(t, false)
	return sim


func _new_sim(data: Dictionary) -> Sim:
	var sim := Active.make_sim(data, SEED)
	if sim != null:
		for t in 2: sim.set_auto(t, false)
	return sim


func _has_poison(sim: Sim, unit: int) -> bool:
	var state: PackedInt32Array = sim.native.get_unit_effects(unit)
	for i in range(0, state.size(), 3):
		if sim.effect_ids[state[i]] == "poison":
			return true
	return false


func _check(condition: bool, label: String) -> bool:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("NG: ", label)
	return condition