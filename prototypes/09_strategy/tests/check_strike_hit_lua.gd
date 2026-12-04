# 実際に当たった槍と、構え・回避・自動近接を区別する。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const ORIGIN := Vector2(3.5, 5.5)
const TARGET := Vector2(5.5, 5.5)
const EFFECT := "strike_dusk"
const SOURCE := 'if hit_damage() >= 12 then apply_status("strike_dusk") end'

var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var skill := Skill.spear("黎明の槍")
	skill.merge({"reach": 2.0, "duration": 0.7, "hit_start": 0.28, "hit_end": 0.4,
		"radius": 0.3, "on_hit_effect": "poison", "on_hit_lua": SOURCE}, true)
	_check(Skill.valid(skill), "槍突きにもLua本文を保存できる")
	var definition := Skill.apply({}, skill)
	_check(definition.get("on_hit_lua") == SOURCE and not definition.has("on_hit_effect"),
		"Luaは固定効果を保存に残し、発動の処理だけを上書きする")
	_fixed_point(skill, false)
	_fixed_point(skill, true)
	_lunge(skill)
	_fixed_effect_returns(skill)
	_ordinary_melee()
	print("槍突きの命中Lua　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))

func _fixed_point(skill: Dictionary, moved: bool) -> void:
	var sim := _battle(skill)
	var target: int = sim.squad_leader[1]
	var prepared := _wait_strike(sim)
	if prepared and moved:
		var move_tick := sim.tick + 1
		sim.native.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.4,
			"t0": move_tick, "t1": move_tick + 1, "push": Vector2(0, 30)})
	_check(prepared and sim.hp[target] == 100.0 and sim.native.get_unit_effects(target).is_empty(),
		"構えた時点では命中も状態もまだない")
	for frame in 20:
		sim.step()
	if moved:
		_check(sim.pos[target].distance_to(TARGET) >= 1.0 and sim.hp[target] == 100.0
			and sim.native.get_unit_effects(target).is_empty(), "相手が動き固定点の槍が外れると状態を付けない")
	else:
		_check(sim.hp[target] == 80.0 and _only_effect(sim, target, EFFECT),
			"固定点の実命中だけでLuaが選んだ状態が一重付く")

func _lunge(skill: Dictionary) -> void:
	var stepping := skill.duplicate(true)
	stepping.reach = 1.0
	stepping.hit_start = 0.3
	stepping.lunge = {"distance": 1.5, "start": 0.1, "end": 0.3}
	var sim := _battle(stepping, Vector2(6.25, 5.5))
	var prepared := _wait_strike(sim)
	for frame in 15:
		sim.step()
	var source: int = sim.squad_leader[0]
	var target: int = sim.squad_leader[1]
	_check(prepared and sim.pos[source].x >= 4.9 and sim.hp[target] == 80.0 and _only_effect(sim, target, EFFECT),
		"通常射程の外へ踏み込み、実際に当たった時だけ同じLuaを使う")

func _fixed_effect_returns(skill: Dictionary) -> void:
	var plain := skill.duplicate()
	plain.erase("on_hit_lua")
	var sim := _battle(plain)
	for frame in 21:
		sim.step()
	var target: int = sim.squad_leader[1]
	_check(sim.hp[target] == 80.0 and _only_effect(sim, target, "poison"),
		"Luaを省いた旧作品の槍は固定の状態を付ける")

func _ordinary_melee() -> void:
	var sim := _battle({})
	var target: int = sim.squad_leader[1]
	for frame in 48:
		sim.step()
		if sim.hp[target] < 100.0:
			break
	_check(sim.hp[target] == 80.0 and sim.native.get_unit_effects(target).is_empty(),
		"槍を設定していない普通の近接攻撃はLuaを実行しない")

# 部隊ごとの初期攻撃間隔が違うため、実際の構えが出るまで先に進める。
func _wait_strike(sim: Sim) -> bool:
	for frame in 48:
		sim.step()
		if not sim.native.get_fixed_strikes().is_empty():
			return true
	return false

func _only_effect(sim: Sim, unit: int, effect: String) -> bool:
	var active: PackedInt32Array = sim.native.get_unit_effects(unit)
	return active.size() == 3 and active[0] == sim.effect_ids.find(effect) and active[1] == 1

func _battle(skill: Dictionary, target := TARGET) -> Sim:
	var stage := {"squads": [
		{"team": 0, "leader": "striker", "x": ORIGIN.x, "y": ORIGIN.y, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "guard", "x": target.x, "y": target.y, "facing": [-1, 0], "hold": true, "troops": []},
	]}
	if not skill.is_empty():
		stage.squads[0].leader_skill = skill
	var data := Loader.load_all(Loader.load_json("res://data/stage_motion.json"))
	var stock: Dictionary = data.units
	var units := {
		"striker": stock.soldier.merged({"hp": 100.0, "atk": 20.0, "def": 0.0, "speed": 0.0,
			"range": 2.0, "radius": 0.25, "cooldown": 8.0, "on_hit_lua": SOURCE}, true),
		"guard": stock.archer.merged({"hp": 100.0, "atk": 0.0, "def": 0.0, "speed": 0.0,
			"range": 0.01, "radius": 0.25}, true),
	}
	var rules: Dictionary = data.rules.duplicate(true)
	rules.damage_random = 0.0
	var raw_map := Map.blank_dict(12, 12)
	var map := Map.new()
	map.setup(raw_map, data.terrains, rules, data.objects)
	var effects: Dictionary = data.effects.duplicate(true)
	effects[EFFECT] = {"name": "夕暮れの印", "duration_sec": 3.0, "period_sec": 1.0}
	var catalog := {"format": "vahren-effects", "version": 2, "effects": effects}
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 175, [], catalog, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim

func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
