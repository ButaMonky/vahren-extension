# Lua の条件を満たした台本だけが、それぞれ独立して1回動くことを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Trigger := preload("res://scripts/gimmick_trigger.gd")
const Playback := preload("res://scripts/gimmick_view.gd")

class PreviewView extends Node2D:
	var sim

var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	await process_frame
	var monitor := Trigger.new()
	monitor.prepare("return io == nil and os == nil and debug == nil and load == nil and _G == nil", "隔離の試験")
	check("条件Luaからファイルやグローバル環境を取得できない", monitor.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 1, 30))
	var runaway := Trigger.new()
	runaway.prepare("while true do end", "命令数の試験")
	check("ループする条件を命令数の上限で止める", not runaway.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 1, 30) and not runaway.problem.is_empty())

	var resources := Loader.load_all()
	var raw := Map.blank_dict(20, 16)
	raw.areas = {"橋の範囲": [[4, 4], [10, 9]]}
	raw.objects = [{"id": "bridge_wood", "x": 6, "y": 6, "event_name": "木橋"},
		{"id": "town_house_red", "x": 8, "y": 6, "team": 1}]
	var map := Map.new()
	map.setup(raw, resources.terrains, resources.rules, resources.objects)
	var sim := Sim.new()
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": [{"type": "soldier", "count": 9}]},
		{"team": 1, "leader": "soldier", "x": 17, "y": 13, "facing": [-1, 0], "troops": [{"type": "soldier", "count": 9}]}]}
	var rain := {"name": "雨", "start": {"t": 0}, "tracks": [{"type": "rain", "keys": [[0, 0.4]]}]}
	var collapse := {"name": "崩落", "tracks": [{"type": "rain", "keys": [[0, 0.8]]}],
		"trigger": {"area": "橋の範囲", "object": "木橋", "lua": "return unit_count() >= 20 and unit_count(0) == 10 and units_on_object(1) == 1 and units_on_footing(1) == 1"}}
	var later := {"name": "後から強まる雨", "start": {"t": 0.2},
		"tracks": [{"type": "rain", "keys": [[0, 0.95]]}], "trigger": {"lua": "return battle_tick() >= 13"}}
	sim.setup(map, stage, resources.units, resources.rules, 12345, [rain, collapse, later])
	var bridge_member := -1
	var outside := -1
	var living := 0
	for i in sim.pos.size():
		if i == sim.structures.list[0].unit:
			continue
		sim.pos[i] = Vector2(5.5, 5.5)
		living += 1
		if sim.team[i] == 1:
			if bridge_member < 0:
				sim.pos[i] = Vector2(6.5, 6.5)
				bridge_member = i
			else:
				outside = i
	check("両軍に20人集まる配置を作る", living == 20 and outside >= 0 and bridge_member >= 0)
	if outside < 0 or bridge_member < 0:
		quit(1)
		return
	sim.pos[outside] = Vector2(11.5, 6.5)
	var world_view := PreviewView.new()
	world_view.sim = sim
	var camera := Camera2D.new()
	var graphics := Playback.new()
	root.add_child(world_view)
	world_view.add_child(camera)
	world_view.add_child(graphics)
	graphics.setup(world_view, camera)
	graphics.update(0.0, 0.0)
	var weather: Node = graphics._weather.rain.rain
	check("雨は戦闘開始から動く", sim.gimmicks.gimmicks.size() == 1 and is_equal_approx(weather.amount_ratio, 0.4))
	sim.gimmicks.step(10)
	check("区域に19人と家1棟では発動しない", sim.gimmicks.gimmicks.size() == 1)
	sim.pos[outside] = Vector2(5.5, 5.5)
	sim.fly[bridge_member] = 1
	sim.gimmicks.step(11)
	check("橋の上を飛ぶユニットは橋の上の人数に入らない", sim.gimmicks.gimmicks.size() == 1)
	sim.fly[bridge_member] = 0
	sim.gimmicks.step(12)
	check("20人の刻みが崩落台本の0秒", sim.gimmicks.gimmicks.size() == 2 and sim.gimmicks.gimmicks[1].start == 12)
	graphics.update(12.0 / 30.0, 0.0)
	check("後から発動した演出を既存の雨を作り直さず追加", graphics._seen_gimmicks == 2 and graphics._weather.rain.rain == weather
		and is_equal_approx(weather.amount_ratio, 0.8))
	sim.gimmicks.step(13)
	check("条件を満たし続けても台本は二重に始まらない", sim.gimmicks.gimmicks.size() == 3 and sim.gimmicks.gimmicks[2].start == 19)
	graphics.update(18.0 / 30.0, 0.0)
	check("開始までの待ち時間は後の演出を表示しない", is_equal_approx(weather.amount_ratio, 0.8))
	graphics.update(19.0 / 30.0, 0.0)
	check("待ち時間後に既存の演出と一緒に表示", is_equal_approx(weather.amount_ratio, 0.95))
	world_view.queue_free()
	await process_frame
	print("台本の開始条件：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
