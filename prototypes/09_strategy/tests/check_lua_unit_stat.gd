# #1582（#1482 段階⑥）：Lua の unit_stat(u, "magic") などで能力を読めるかを確かめる。
#   原作と同じ名前の能力（兵種の値＋レベルの加算）、旧方式と新方式の speed・move、耐性 consti と自作の能力 custom、
#   知らない名前・倒れた人は nil、名前の誤り、命中時の Lua と合図の Lua の両方から読めること。
# 使い方：godot --headless --path . --script res://tests/check_lua_unit_stat.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
# Lua が nil を返したときに書く印。
const NIL_MARK := -999.0
# 試験の兵種（原作と同じ名前で書く）。growth の atk は1レベルで +2。
const STAT_UNIT := {"name": "能力", "hp": 300, "attack": 20, "defense": 7, "magic": 11, "magdef": 4, "dext": 6,
	"mp": 50, "hprec": 1, "mprec": 2, "brave": 70, "summon_max": 3, "cooldown": 2.0,
	"consti": {"fire": 3, "水": 8}, "custom": {"luck": 9}, "growth": {"atk": 2}}

var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_exists("LuaAPI") and ClassDB.class_exists("BattleNative"), "Lua と戦闘コアがある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_old_combat()
		_vt_combat()
		_growth_battle()
		_hook_place()
		_errors()
		_reference()
	print("Lua で能力を読む　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _units(extra: Dictionary) -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	# 見た目・大きさは歩兵のまま、能力だけ原作の名前で書き直す。
	var stat_unit: Dictionary = data.units.soldier.duplicate(true)
	for key: String in ["atk", "def", "speed"]:
		stat_unit.erase(key)
	stat_unit.merge(STAT_UNIT.duplicate(true), true)
	units["stat_unit"] = stat_unit.merged(extra, true)
	units["plain_unit"] = data.units.soldier.duplicate(true)
	return units


# 2部隊：0番は stat_unit の隊長（レベル3）、1番は敵の plain_unit。vt なら新方式の作品。
func _fixture(vt: bool, extra := {}, growth_on := false) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(20, 16), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "stat_unit", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": [],
			"leader_level": 3},
		{"team": 1, "leader": "plain_unit", "x": 14.5, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["me", "enemy"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	if vt:
		stage["combat"] = "vt"
	if growth_on:
		stage["_growth_on"] = true
	var sim := Sim.new()
	sim.setup(map, stage, _units(extra), data.rules, 7, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 本文の read_list（能力の名前の並び）を unit_stat で読み、exp_add の要求として書き出させて受け取る。
func _read(sim: Sim, unit: int, calls: Array, context := {}) -> Array:
	var lines := PackedStringArray()
	for call: String in calls:
		lines.append("do local v = %s if v == nil then v = %s end exp_add(0, v) end" % [call, NIL_MARK])
	var hit := HitLua.new()
	var problem := hit.compile("t", "local u = %d\n%s" % [unit, "\n".join(lines)])
	if not problem.is_empty():
		return [problem]
	var result := hit.evaluate("t", 0.0, sim.tick, Skill.on_hit_effect_ids(sim.effect_defs), unit, unit,
		sim._hit_lua_read, context)
	if not String(result.problem).is_empty():
		return [result.problem]
	var values := []
	for row: Array in result.get("exp", []):
		values.append(float(row[2]))
	return values


func _same(actual: Array, expected: Array, label: String) -> void:
	var ok := actual.size() == expected.size()
	for i in mini(actual.size(), expected.size()):
		ok = ok and actual[i] is float and absf(float(actual[i]) - float(expected[i])) < 0.001
	_check(ok, "%s（%s）" % [label, str(actual)])


# 旧方式：attack・defense にレベルの加算、speed は cooldown と同じ間隔の値、move は今の移動の速さ。
func _old_combat() -> void:
	var sim := _fixture(false)
	var unit := _leader(sim, 0)
	var calls := ['unit_stat(u, "hp")', 'unit_stat(u, "attack")', 'unit_stat(u, "defense")', 'unit_stat(u, "magic")',
		'unit_stat(u, "magdef")', 'unit_stat(u, "dext")', 'unit_stat(u, "mp")', 'unit_stat(u, "hprec")',
		'unit_stat(u, "mprec")', 'unit_stat(u, "brave")', 'unit_stat(u, "summon_max")', 'unit_stat(u, "speed")',
		'unit_stat(u, "move")']
	# Lv3 で attack は 20 + 2×2。speed は 4000 ÷ (2秒 × 100)。move は兵種に書いていないので既定の 1。
	_same(_read(sim, unit, calls), [300, 24, 7, 11, 4, 6, 50, 1, 2, 70, 3, 20, 1], "旧方式の能力を原作の名前で読める")
	var enemy := _leader(sim, 1)
	# 書いていない能力は 0、summon_max は nil。兵の attack・move は今の atk・speed。
	_same(_read(sim, enemy, ['unit_stat(u, "attack")', 'unit_stat(u, "move")', 'unit_stat(u, "magic")',
		'unit_stat(u, "summon_max")']), [14, 2, 0, NIL_MARK], "書いていない能力は 0、summon_max は nil")
	_same(_read(sim, unit, ['unit_stat(u, "consti", "fire")', 'unit_stat(u, "consti", "火")',
		'unit_stat(u, "consti", "water")', 'unit_stat(u, "consti", "wind")', 'unit_stat(u, "consti", "無い属性")',
		'unit_stat(u, "custom", "luck")', 'unit_stat(u, "custom", "無い")']),
		[3, 3, 8, 5, NIL_MARK, 9, NIL_MARK], "耐性は ID・表示名で読め、書いていなければ 5、自作の能力も読める")
	_same(_read(sim, unit, ['unit_stat(u, "atk")', 'unit_stat(u, "power")', 'unit_stat(u, "consti_fire")']),
		[NIL_MARK, NIL_MARK, NIL_MARK], "知らない名前（古い名前 atk を含む）は nil")
	# 倒れた人は nil。
	if sim.native.has_method("adjust_unit_hp"):
		sim.native.adjust_unit_hp(enemy, -100000.0)
	sim.step()
	if _check(sim.alive[enemy] == 0, "試験の敵を倒せた"):
		_same(_read(sim, enemy, ['unit_stat(u, "attack")']), [NIL_MARK], "倒れた人は nil")


# 新方式：speed は書いた行動の速さ、move は数の move、mp は魔力の最大。
func _vt_combat() -> void:
	var sim := _fixture(true, {"speed": 150, "move": 3})
	var unit := _leader(sim, 0)
	_same(_read(sim, unit, ['unit_stat(u, "speed")', 'unit_stat(u, "move")', 'unit_stat(u, "attack")',
		'unit_stat(u, "mp")', 'unit_stat(u, "consti", "水")']), [150, 3, 24, 50, 8], "新方式の行動の速さ・移動の速さ")
	var plain := _fixture(true)
	# 行動の速さを書いていない兵種は cooldown と同じ間隔の値（4000 ÷ (2 × 100)）、移動は既定 1。
	_same(_read(plain, _leader(plain, 0), ['unit_stat(u, "speed")', 'unit_stat(u, "move")']), [20, 1],
		"新方式で speed を書いていなければ cooldown と同じ間隔の値")


# 経験値のある戦闘では、経験値の記録のレベルから加算を求める（巻き戻し・途中保存でも合う）。
func _growth_battle() -> void:
	var sim := _fixture(false, {}, true)
	var unit := _leader(sim, 0)
	if _check(sim.growth != null and sim.growth.units.has(unit), "経験値のある戦闘になった"):
		_same(_read(sim, unit, ['unit_stat(u, "attack")']), [24], "経験値のある戦闘でもレベルの分が入る")
		sim._unit_stat_growth.clear()
		_same(_read(sim, unit, ['unit_stat(u, "attack")']), [24], "控えが無くても経験値の記録から求める")


# 合図の Lua（場所 "hook"）からも読める。
func _hook_place() -> void:
	var sim := _fixture(true)
	var unit := _leader(sim, 0)
	var context := {"place": "hook", "now": sim.native_tick, "rate": 30, "hook_unit": unit, "hook_on": "hit",
		"hook_name": "t", "hook_watcher": unit}
	_same(_read(sim, unit, ['unit_stat(hook_unit(), "magic")', 'unit_stat(hook_watcher(), "dext")'], context),
		[11, 6], "合図の Lua から能力を読める")


func _errors() -> void:
	var sim := _fixture(false)
	var unit := _leader(sim, 0)
	var rows := [['unit_stat(u)', "能力の名前を文字で指定してください"],
		['unit_stat(u, "consti")', "consti は2つ目に名前"],
		['unit_stat(u, "custom", 3)', "custom は2つ目に名前"],
		['unit_stat(-1, "magic")', "ユニット番号は0以上の整数"]]
	for row: Array in rows:
		var result := _read(sim, unit, [row[0]])
		_check(result.size() == 1 and result[0] is String and String(result[0]).contains(row[1]),
			"%s は誤りの文になる（%s）" % [row[0], str(result)])
	# 読む係が無い（戦闘の外）ときは nil。
	var hit := HitLua.new()
	hit.compile("t", 'local v = unit_stat(0, "magic") if v == nil then exp_add(0, 1) end')
	var result := hit.evaluate("t", 0.0, 0, [], 0, 0)
	_check(result.get("exp", []).size() == 1, "読む係が無いときは nil")


# 作者向けの一覧に載り、例がそのまま組み立てられる。
func _reference() -> void:
	var example := ""
	for entry: Array in Reference.EXAMPLES:
		if String(entry[1]).begins_with("unit_stat(") and entry[0] == "hit":
			example = String(entry[3])
	_check(not example.is_empty() and HitLua.new().compile("t", example).is_empty(), "作者向けの一覧に unit_stat の例が載り、組み立てられる")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗: " + label)
	return ok
