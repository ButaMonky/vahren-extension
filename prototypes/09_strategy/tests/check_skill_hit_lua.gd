# Luaを付けた技だけが条件を実行し、正常終了後に一つの状態を要求できることを確かめる。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const HIT_SCRIPT := "res://scripts/skill_hit_lua.gd"

var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, caption: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", caption)

func _run() -> void:
	var shot := Skill.homing_shot("試験")
	shot.on_hit_effect = "poison"
	_check(Skill.valid(shot) and Skill.apply({}, shot).on_hit_effect == "poison", "従来の固定効果を引き継ぐ")
	var bad := shot.merged({"on_hit_lua": 21}, true)
	_check(not Skill.valid(bad), "Luaの文字列以外を保存できない")
	var code := 'if hit_damage() >= 12 and battle_tick() == 8 then apply_status("frost") end'
	var scripted := shot.merged({"on_hit_lua": code}, true)
	var resolved := Skill.apply({}, scripted)
	_check(Skill.valid(scripted) and resolved.get("on_hit_lua") == code and not resolved.has("on_hit_effect"),
		"Luaがある間は固定効果を保存に保持し、戦闘ではLuaだけを使う")
	var recovery := Skill.ally_heal("回復")
	recovery.on_hit_lua = code
	_check(not Skill.valid(recovery), "敵への命中がない回復技に命中Luaを付けない")
	var huge := shot.merged({"on_hit_lua": "あ".repeat(22000)}, true)
	_check(not Skill.valid(huge), "Lua本文はUTF-8で64 KiBまで")
	if ResourceLoader.exists(HIT_SCRIPT):
		_sandbox(load(HIT_SCRIPT).new())
		_battle()
	_finish()

func _sandbox(runtime: RefCounted) -> void:
	var effects := ["poison", "frost"]
	var code := 'if hit_damage() >= 12 and battle_tick() == 8 then apply_status("frost") end'
	_check(runtime.compile("条件", code).is_empty(), "執筆したLuaを組み立てる")
	_check(runtime.evaluate("条件", 12.0, 8, effects) == {"effect": "frost", "problem": ""}, "真で効果を要求")
	_check(runtime.evaluate("条件", 11.0, 8, effects) == {"effect": "", "problem": ""}, "偽では何も要求しない")
	_check(runtime.evaluate("条件", 12.0, 7, effects) == {"effect": "", "problem": ""}, "戦闘の刻みが条件になる")
	_check(not runtime.compile("構文", "if true then").is_empty(), "構文エラーを検出")
	for program: String in [
		'apply_status("missing_effect")',
		'apply_status("poison")\napply_status("frost")',
		'apply_status("poison")\nmissing_function()',
		'apply_status(12)',
		'apply_status("poison")\nwhile true do end',
		'return io.open("secret")',
		'return os.time()',
		'return require("probe")',
		'return load("return 1")()',
		'return debug.sethook()',
	]:
		_check(runtime.compile("拒否", program).is_empty(), "構文の正しい試験を登録")
		var result: Dictionary = runtime.evaluate("拒否", 20.0, 8, effects)
		_check(result.get("effect") == "" and not String(result.get("problem", "")).is_empty(),
			"失敗時に適用しない " + program)
	_check(runtime.compile("再実行", 'apply_status("frost")\n_ENV = {}').is_empty(), "環境を書き替える本文を登録")
	var first: Dictionary = runtime.evaluate("再実行", 0.0, 0, effects)
	var again: Dictionary = runtime.evaluate("再実行", 0.0, 0, effects)
	_check(first.get("effect") == "frost" and again == first, "呼ぶたびに同じ環境なので復元前後で挙動が変わらない")
	_check(runtime.evaluate("条件", 12.0, 8, effects).get("effect") == "frost", "エラー後も別の技は正常に動く")

func _finish() -> void:
	print("命中Luaのモデルと実行　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 通常の戦闘シミュレーターで、実弾の命中と状態の有無を照合する。
func _battle() -> void:
	var scripted := Skill.homing_shot("命中Luaの検査")
	scripted.on_hit_effect = "poison"
	scripted.on_hit_lua = 'if hit_damage() > 0 then apply_status("ash_trace") end'
	var sim := _start_battle(scripted)
	var hits := _wait_lua_hit(sim)
	var target := int(hits.get("target", -1))
	var values: PackedInt32Array = sim.native.get_unit_effects(target) if target >= 0 else PackedInt32Array()
	_check(target >= 0 and not sim.want_events and values.size() == 3
		and values[0] == sim.effect_ids.find("ash_trace") and values[1] == 1,
		"描画用イベントを使わない実戦でも、実命中した敵にLuaの状態だけが付く")
	scripted.on_hit_lua = 'if hit_damage() > 99999 then apply_status("ash_trace") end'
	sim = _start_battle(scripted)
	hits = _wait_lua_hit(sim)
	target = int(hits.get("target", -1))
	_check(target >= 0 and sim.native.get_unit_effects(target).is_empty(),
		"偽のときは固定の毒に戻らず、状態を付けない")
	scripted.on_hit_lua = 'apply_status("ash_trace")'
	sim = _start_battle(scripted, true)
	hits = _wait_lua_hit(sim)
	target = int(hits.get("target", -1))
	_check(target >= 0 and sim.native.get_unit_effects(target).is_empty(),
		"Luaから指定しても作品の耐性で防げる")
	scripted.erase("on_hit_lua")
	sim = _start_battle(scripted)
	hits = _wait_lua_hit(sim)
	target = int(hits.get("target", -1))
	values = sim.native.get_unit_effects(target) if target >= 0 else PackedInt32Array()
	_check(target >= 0 and values.size() == 3 and values[0] == sim.effect_ids.find("poison"),
		"Luaを省いた追尾弾は固定の状態が従来どおり付く")
	_exclude_other_hits()


func _start_battle(skill: Dictionary, immune := false, followup := false) -> Sim:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 657
	stage.effect_defs = {"ash_trace": {"name": "灰の印", "duration_sec": 3.0, "resist": "ashward"}}
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = skill.duplicate(true)
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	if followup:
		var field := Skill.ground_field("派生の円")
		field.radius = 3.0
		stage.squads[0].leader_impact_followup = {"delay": 0, "field": field}
		var neighbor: Dictionary = stage.squads[1].duplicate(true)
		neighbor.y += 1.4
		stage.squads.append(neighbor)
	var data := Loader.load_all(stage)
	if immune:
		for def: Dictionary in data.units.values():
			def.resist = {"ashward": 1.0}
	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	var effects := {"format": "vahren-effects", "version": 2, "effects": data.effects}
	sim.setup(map, data.stage, data.units, data.rules, stage._seed, data.gimmicks, effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _wait_lua_hit(sim: Sim) -> Dictionary:
	var source: int = sim.squad_leader[0]
	for step in 240:
		sim.step()
		var raw: PackedFloat32Array = sim.native.get_events()
		for row in range(0, raw.size(), 5):
			if int(raw[row]) == 0 and int(raw[row + 1]) == source and (int(raw[row + 3]) & 4) != 0:
				return {"target": int(raw[row + 2]), "damage": raw[row + 4]}
	return {}


# 実際の飛沫・地面の命中を起こし、直接の弾だけがLuaを呼んだことを確かめる。
func _exclude_other_hits() -> void:
	var skill := Skill.homing_shot("派生成分の検査")
	skill.on_hit_lua = 'apply_status("ash_trace")'
	skill.impact_splash = {"radius": 3.0, "power": 35.0}
	var sim := _start_battle(skill, false, true)
	var source: int = sim.squad_leader[0]
	var first := -1
	var splash := -1
	var field := -1
	for step in 150:
		sim.step()
		var raw: PackedFloat32Array = sim.native.get_events()
		for row in range(0, raw.size(), 5):
			if int(raw[row]) != 0 or int(raw[row + 1]) != source:
				continue
			var target := int(raw[row + 2])
			var flags := int(raw[row + 3])
			if (flags & 8) != 0:
				splash = target
			elif (flags & 16) != 0:
				if target != first:
					field = target
			else:
				first = target
		if first >= 0 and splash >= 0 and field >= 0:
			break
	_check(first >= 0 and splash >= 0 and field >= 0 and first != splash and first != field
		and not sim.native.get_unit_effects(first).is_empty() and sim.native.get_unit_effects(splash).is_empty()
		and sim.native.get_unit_effects(field).is_empty(), "飛沫と設置の実命中はLuaの効果を二人目に付けない")

	skill.erase("impact_splash")
	skill.distance = 0.25
	sim = _start_battle(skill)
	var launched := false
	var did_hit := false
	var target: int = sim.squad_leader[1]
	for step in 120:
		sim.step()
		launched = launched or not sim.native.get_homing_shots().is_empty()
		var raw: PackedFloat32Array = sim.native.get_events()
		for row in range(0, raw.size(), 5):
			did_hit = did_hit or (int(raw[row]) == 0 and int(raw[row + 1]) == sim.squad_leader[0])
	_check(launched and not did_hit and sim.native.get_unit_effects(target).is_empty(),
		"飛距離を使い切った本物の弾はLuaの状態を付けない")
