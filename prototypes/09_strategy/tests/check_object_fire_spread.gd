# 燃え移り（#3119）：燃えている物から隣の fire_spread の物へ火が移る・0 なら移らない・離れていれば移らない・
#   雨や雪では移りにくい・景観物にも移る・燃えている間の子の物が出る・同じ地図なら同じ刻みに移る・fire_spread の無い地図は何もしない。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Structures := preload("res://scripts/structures.gd")
const ObjectChildren := preload("res://scripts/object_children.gd")

var passed := 0
var failed := 0
var data: Dictionary


func _initialize() -> void:
	data = Data.load_all()
	# 倍率と判定の数
	_check(is_equal_approx(Structures.weather_factor("clear", 0.0), 1.0) and is_equal_approx(Structures.weather_factor("rain", 1.0), 0.4)
		and is_equal_approx(Structures.weather_factor("snow", 1.0), 0.25) and is_equal_approx(Structures.weather_factor("storm", 0.5), 0.7)
		and is_equal_approx(Structures.weather_factor("blood_rain", 1.0), 1.0), "雨・嵐・雪で燃え移りにくくなる（強さに合わせる）。作品の天気はそのまま")
	_check(Structures.roll(3, 60, 2) == Structures.roll(3, 60, 2) and Structures.roll(3, 60, 2) != Structures.roll(3, 90, 2), "判定の数は刻みと番号で決まる")
	var hits := 0
	for t in 400:
		if Structures.roll(0, (t + 1) * 30, 0) < 4000: hits += 1
	_check(hits > 120 and hits < 200, "40%% の見込みなら、だいたい 4 割で移る（%d / 400）" % hits)
	_check(Structures.spread_of({"fire_spread": 150}) == 100.0 and Structures.spread_of({"fire_spread": "x"}) == 0.0 and Structures.spread_of({}) == 0.0, "fire_spread を 0〜100 で読む")

	# 隣に fire_spread 100：晴れならすぐ移り、燃えている間の子の物が出る
	var clear := _run(100, "", 12)
	_check(clear.caught > 0 and clear.caught <= 60, "隣の fire_spread 100 の物に 2 秒以内に火が移る（刻み %d）" % clear.caught)
	_check(clear.child_on, "火が移った物にも、燃えている間の子の物が出る")
	_check(clear.event, "火が移ったことを画面に知らせる")
	_check(clear.far == "normal", "2 マス離れた物には移らない")
	_check(clear.tree_tick > 0, "隣の景観物（fire_spread のある木）にも移る（刻み %d）" % clear.tree_tick)
	var again := _run(100, "", 12)
	_check(again.caught == clear.caught and again.tree_tick == clear.tree_tick, "同じ地図なら同じ刻みに移る（刻み %d・%d）" % [again.caught, again.tree_tick])
	# fire_spread 0：移らない
	var none := _run(0, "", 10)
	_check(none.caught < 0 and none.targets == 0, "fire_spread 0 なら移らない（組も作らない）")
	# 雨・雪：見込みが下がる。移る刻みは判定の数から決まる（fire_spread 50：晴れ 50%・雨 20%・雪 12.5%）
	var half := _run(50, "", 40)
	var rain := _run(50, "rain", 40)
	var snow := _run(50, "snow", 40)
	_check(half.caught == _expected(5000), "晴れの fire_spread 50 は判定の数どおりに移る（刻み %d・見込み %d）" % [half.caught, _expected(5000)])
	_check(rain.caught == _expected(2000) and rain.caught > half.caught, "雨では見込みが 4 割になる（刻み %d・見込み %d）" % [rain.caught, _expected(2000)])
	_check(snow.caught == _expected(1250) and snow.caught > rain.caught, "雪では見込みが 4 分の 1 になる（刻み %d・見込み %d）" % [snow.caught, _expected(1250)])
	# fire_spread の物が無い地図は何もしない
	var plain := _run(-1, "", 3)
	_check(plain.targets == 0 and plain.caught < 0, "fire_spread の物が無い地図では燃え移りの組が空")
	print("燃え移り：成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 隣の物（燃え移りの組の 0 番）に火が移るはずの刻み（1 秒目から。見つからなければ -1）
func _expected(threshold: int) -> int:
	for s in range(1, 41):
		if Structures.roll(4, s * 30, 0) < threshold: return s * 30
	return -1


# spread が -1 なら fire_spread を書かない。A を燃やして seconds 秒進め、B が燃えた刻みなどを返す
func _run(spread: int, weather: String, seconds: int) -> Dictionary:
	var defs: Dictionary = data.objects.duplicate()
	var hut := {"name": "小屋", "cells": [[0, 0]], "passable": false, "hp": 100, "burnable": true}
	var target := hut.duplicate(true)
	if spread >= 0: target["fire_spread"] = spread
	target["children"] = [{"effect": "fire", "when": "burning"}]
	defs.test_hut = hut
	defs.test_target = target
	var tree := {"name": "木", "cells": [[0, 0]], "scenery": true, "hp": 50, "burnable": true}
	if spread >= 0: tree["fire_spread"] = spread
	defs.test_tree = tree
	var raw := BattleMap.blank_dict(16, 12)
	raw.variation_seed = 4
	raw.objects = [{"id": "test_hut", "x": 6, "y": 5}, {"id": "test_target", "x": 7, "y": 5},
		{"id": "test_target", "x": 10, "y": 5}, {"id": "test_tree", "x": 6, "y": 6}]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 10, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	if weather != "": stage["weather"] = weather
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 5, [], data.effects, data.move_types)
	var a: Dictionary = sim.structures.list[0]
	var b: Dictionary = sim.structures.list[1]
	sim.native.adjust_unit_hp(a.unit, -70.0)
	var out := {"caught": -1, "event": false, "tree_tick": -1}
	var rate := int(data.rules.get("tick_rate", 30))
	for i in seconds * rate:
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.type == "object_state" and int(ev.get("index", -1)) == 1 and ev.state == "burning": out.event = true
		sim.view_events.clear()
		if out.caught < 0 and String(b.state) == "burning": out.caught = int(sim.tick)
		if out.tree_tick < 0 and sim.scenery.life_state(0) == "burning": out.tree_tick = int(sim.tick)
	out["targets"] = sim.structures._fire_targets.size()
	out["far"] = String(sim.structures.list[2].state)
	out["tree"] = sim.scenery.life_state(0)
	out["child_on"] = false
	for child: Dictionary in sim.map.child_effects:
		if is_same(child._parent, b.ob): out.child_on = ObjectChildren.visible(child, 0.0)
	return out


func _check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("OK " if ok else "NG ") + label)
