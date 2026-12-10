# 公開する稽古作品を作者用の読み込みから通常戦闘へ渡す。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Stage := preload("res://scripts/strategy/strategy_battle.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/combat_skill_editor.gd")
const CastLua := preload("res://scripts/skill_cast_lua.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"
const SEED := 650

var _scenario := {}
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc := Document.new()
	var opened := doc.open(SAMPLE)
	if _check(opened == OK and doc.asset_issues().is_empty(), "作者用読み込みで作品・技・稽古場を解決 (%s)" % doc.problem):
		_scenario = doc.data
		_preview()
		_healing()
		_status()
		_volley()
		_dispel()
	print("技の稽古：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _preview() -> void:
	var cast := CastLua.new()
	var heal: Dictionary = _scenario.battle_skills.b04_heal
	_check(cast.compile("heal", heal.cast_lua).is_empty()
		and not cast.evaluate("heal", 12, 100, 100, 95, 100).allowed
		and cast.evaluate("heal", 12, 100, 100, 89, 100).allowed, "発動条件の下見でHP不足5は待ち、不足11は許す")
	var preview := Editor.SkillPreview.new()
	preview.skill = heal
	preview.time = 0.0
	var before: PackedFloat64Array = preview.heal_preview_health()
	preview.time = 0.1
	var after: PackedFloat64Array = preview.heal_preview_health()
	_check(before == PackedFloat64Array([40.0, 100.0, 40.0, 100.0])
		and after == PackedFloat64Array([58.0, 100.0, 40.0, 100.0]), "回復の下見で術者を含む4枠のうち傷ついた味方だけが18回復")
	preview.skill = _scenario.battle_skills.b04_volley
	preview.time = 0.59
	var burst: Dictionary = preview.volley_state()
	preview.time = 0.60
	var recovery: Dictionary = preview.volley_state()
	preview.time = 0.91
	var finished: Dictionary = preview.volley_state()
	_check(burst.fired == 2 and recovery.fired == 3 and recovery.phase == "recovery"
		and finished.phase == "finished", "連射の下見で三発の後に硬直し、0.9秒で終了")
	preview.free()
	var hit := HitLua.new()
	var mark: Dictionary = _scenario.battle_skills.b04_mark
	_check(hit.compile("mark", mark.on_hit_lua).is_empty() and hit.evaluate("mark", 0, 4, ["b04_damp"]).effect == ""
		and hit.evaluate("mark", 4, 4, ["b04_damp"]).effect == "b04_damp", "命中Luaの下見で成立時に鈍足だけを要求")


# 通常画面と同じ戦略の出撃、舞台の読み込みと初期化を行う。
func _battle(attackers: Array, scenario := {}):
	var core = Strategy.make_core(_scenario if scenario.is_empty() else scenario)
	core.new_game(SEED)
	if not _check(core.can_attack(attackers, "yard").is_empty(), "作品の出撃条件を満たす %s" % [attackers]):
		return null
	var attack: Dictionary = core.make_attack(attackers, "yard")
	var stage := Stage.build_stage(core, attack, "attack")
	stage._seed = SEED
	var data := Loader.load_all(stage)
	if not _check(not data.is_empty() and stage.squads.size() == attackers.size() + 1, "指定した味方と稽古相手の編成を読み込む"):
		return null
	var sim = Active.make_sim(data, SEED, stage)
	if not _check(sim != null and sim.squad_n == stage.squads.size(), "通常戦闘で全員を配置"):
		return null
	return sim


func _healing() -> void:
	var sim = _battle(["suzu", "mio"])
	if sim == null:
		return
	var ally: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var caster: int = sim.squad_members[sim.stage_squad_ids[1]][0]
	var hits := []
	var recipients := {}
	var only_allies := true
	for step in 180:
		sim.step()
		var events: PackedFloat32Array = sim.native.get_heal_events()
		for row in range(0, events.size(), 3):
			var source := int(events[row])
			var target := int(events[row + 1])
			only_allies = only_allies and source == caster and sim.team[target] == 0 \
				and events[row + 2] > 0.0 and events[row + 2] <= 18.0
			recipients[target] = true
			hits.append([sim.tick, target, events[row + 2]])
	print("HEAL ", hits)
	_check(hits.size() == 5 and only_allies and recipients.has(ally) and recipients.has(caster),
		"ミオは傷ついたスズと自分の両方を回復し、敵を回復しない")
	var waited := true
	for i in range(1, hits.size()):
		waited = waited and int(hits[i][0]) - int(hits[i - 1][0]) >= 24
	_check(hits.size() >= 2 and waited, "回復は24刻み以上の間隔を置く")
	var enemy: int = sim.squad_members[sim.stage_squad_ids[2]][0]
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[enemy], "radius": 0.1,
		"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 30000.0})
	sim.step()
	var settled: int = sim.winner
	sim.step()
	var stopped: PackedFloat32Array = sim.native.get_heal_events()
	_check(settled == 0 and stopped.is_empty(), "通常戦闘が決着した後に回復を追加しない")


func _status() -> void:
	var sim = _battle(["suzu"])
	if sim == null:
		return
	var source: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var target: int = sim.squad_members[sim.stage_squad_ids[1]][0]
	var status: int = sim.effect_ids.find("b04_damp")
	var applied := -1
	var started_for := 0
	var expired := -1
	var hits := []
	for step in 150:
		sim.step()
		if _hit(sim, source, target):
			hits.append(sim.tick)
		var remaining := _remaining(sim, target, status)
		if remaining > 0 and applied < 0:
			applied = sim.tick
			started_for = remaining
		if remaining <= 0 and applied >= 0 and expired < 0:
			expired = sim.tick
	print("STATUS hits=", hits, " apply=", applied, " expire=", expired, " duration=", started_for)
	_check(applied >= 1 and hits == [applied] and sim.team[target] == 1 and _remaining(sim, source, status) <= 0,
		"一発の追尾弾が実際に当たった敵だけに鈍足を付ける")
	_check(started_for == 36 and expired == applied + 36 and _remaining(sim, target, status) <= 0,
		"鈍足は36刻みで消え、二発目でかけ直さない")


func _volley() -> void:
	var sim = _battle(["nagi"])
	if sim == null:
		return
	var source: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var target: int = sim.squad_members[sim.stage_squad_ids[1]][0]
	var started := -1
	var shots := []
	var hits := []
	var finished := -1
	for step in 150:
		sim.step()
		var pending: PackedInt32Array = sim.native.get_projectile_volleys()
		if not pending.is_empty() and started < 0:
			started = pending[2]
		var projectiles: PackedVector2Array = sim.native.get_homing_shots()
		if projectiles.has(sim.pos[source]):
			shots.append(sim.tick - started)
		if _hit(sim, source, target):
			hits.append(sim.tick)
		if pending.is_empty() and started >= 0 and finished < 0:
			finished = sim.tick - started
	print("VOLLEY starts=", started, " release=", shots, " hits=", hits, " recovery_end=", finished)
	_check(started >= 0 and shots == [6, 12, 18] and hits.size() == 3,
		"下見と同じ刻みに三発出て、同じ相手に三発命中する")
	_check(finished == 27 and sim.native.get_homing_shots().is_empty()
		and sim.native.get_projectile_volleys().is_empty(), "発射後9刻みで硬直が終わり、連射や弾が残らない")


func _dispel() -> void:
	var runner := HitLua.new()
	var skill: Dictionary = _scenario.battle_skills.b04_dispel
	var compiled := runner.compile("解除", skill.on_hit_lua)
	var checked := runner.evaluate("解除", 10.0, 1, ["b04_guard"])
	_check(compiled.is_empty() and checked.get("remove") == "b04_guard" and checked.problem.is_empty(),
		"作品の命中Luaを下見して守りだけの解除を要求")
	var probe := _scenario.duplicate(true)
	for person: Dictionary in probe.persons:
		if person.id == "suzu":
			person.battle_skill = "b04_dispel"
	var sim = _battle(["suzu"], probe)
	if sim == null:
		return
	var source: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var target: int = sim.squad_members[sim.stage_squad_ids[1]][0]
	var buff: int = sim.effect_ids.find("b04_guard")
	# 両者に同じ強化を付け、出撃した本人の命中で実際の敵からだけ解除する。
	sim.native.apply_effect(target, buff, 1)
	sim.native.apply_effect(source, buff, 1)
	var hit_tick := -1
	var before := 0
	for step in 90:
		before = _remaining(sim, target, buff)
		sim.step()
		if _hit(sim, source, target):
			hit_tick = sim.tick
			break
	_check(hit_tick > 0 and before > 1 and _remaining(sim, target, buff) < 0
		and _remaining(sim, source, buff) == before - 1 and sim.native.get_unit_mods(target)[3] == 0.0,
		"出撃したスズの実命中で敵の守りがその場で解け、術者の守りは続く")


func _remaining(sim, unit: int, effect: int) -> int:
	var effects: PackedInt32Array = sim.native.get_unit_effects(unit)
	for row in range(0, effects.size(), 3):
		if effects[row] == effect:
			return effects[row + 2]
	return -1


func _hit(sim, source: int, target: int) -> bool:
	var events: PackedFloat32Array = sim.native.get_events()
	for row in range(0, events.size(), 5):
		if int(events[row]) == 0 and int(events[row + 1]) == source and int(events[row + 2]) == target:
			return true
	return false


func _check(condition: bool, caption: String) -> bool:
	if condition:
		_passed += 1
		print("OK ", caption)
	else:
		_failed += 1
		print("NG ", caption)
	return condition
