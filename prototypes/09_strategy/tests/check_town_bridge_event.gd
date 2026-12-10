# 実際に見本地図を読み込み、雨と木橋の崩落を同じ戦闘の時刻で確かめる。
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Clips := preload("res://scripts/map_anim_clip.gd")

var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	var data := Loader.load_all({"map": "maps/town_workshop.json", "squads": [
		{"team": 0, "leader": "soldier", "x": 20, "y": 14, "facing": [1, 0], "troops": [{"type": "soldier", "count": 9}]},
		{"team": 1, "leader": "soldier", "x": 26, "y": 14, "facing": [-1, 0], "troops": [{"type": "soldier", "count": 9}]}]})
	OldWater.block_in_catalog(data.terrains)
	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, data.stage, data.units, data.rules, 283001, data.gimmicks, data.effects, data.move_types)
	var runner = sim.gimmicks
	var bridge := map.object_by_event_name("水路の木橋")
	var units: Array[int] = []
	for i in sim.pos.size():
		if sim.team[i] in [0, 1]:
			units.append(i)
	check("見本戦闘に両軍20人が出る", units.size() == 20)
	if units.size() != 20:
		quit(1)
		return
	for i in units.size():
		sim.pos[units[i]] = Vector2(22.4 + i % 3, 14.4 + (i / 3) % 2)
	sim.pos[units.back()] = Vector2(21.5, 14.5)
	runner.step(10)
	check("雨は始まり、19人の木橋は残る", runner.gimmicks.size() == 1 and bridge.id == "bridge_wood")
	sim.pos[units.back()] = Vector2(23.5, 14.5)
	runner.step(11)
	check("20人に達した刻みから崩落の台本が一度始まる", runner.gimmicks.size() == 2 and runner.gimmicks[1].start == 11)
	check("崩落前は橋を渡れる", map.can_step(Vector2i(21,14), Vector2i(22,14), "foot"))
	runner.step(11 + runner.rate - 1)
	check("指定時刻の直前まで橋の絵を維持", bridge.id == "bridge_wood")
	runner.step(11 + runner.rate)
	check("指定時刻で橋が崩れ歩兵が渡れなくなる", bridge.id == "bridge_debris" and not map.can_step(Vector2i(21,14), Vector2i(22,14), "foot"))
	check("名前を維持し6マスの更新を通知", is_same(bridge, map.object_by_event_name("水路の木橋")) and runner.changed.size() == 6)
	runner.step(11 + 2 * runner.rate)
	check("雨は続き、崩落は再発動しない", runner.gimmicks.size() == 2 and runner.gimmicks[0].data.name == "天気：雨")
	check("崩落の自作画像8コマを取り込める", Clips.get_clip("bridge_collapse").get("frames", []).size() == 8)
	check_real_damage(data)
	check_later_terrain(data)
	print("見本の街の雨と木橋：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))

# 動かない試験用の兵で、狭い範囲から広い範囲へ切り替わる刻みを実戦計算に通す。
func check_real_damage(data: Dictionary) -> void:
	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var units: Dictionary = data.units.duplicate(true)
	units["bridge_probe"] = units["soldier"].duplicate(true)
	units["bridge_probe"].merge({"hp": 500, "atk": 0, "speed": 0, "range": 0, "radius": 0.03}, true)
	var squads: Array = []
	for i in 20:
		squads.append({"team": int(i >= 10), "leader": "bridge_probe", "x": 22.2 + i % 3 + (i / 6) * 0.12,
			"y": 14.2 + (i / 3) % 2, "facing": [1, 0], "hold": true, "troops": []})
	squads.append({"team": 0, "leader": "bridge_probe", "x": 20.5, "y": 14.5, "facing": [1, 0], "hold": true, "troops": []})
	var battle := Sim.new()
	battle.setup(map, {"squads": squads}, units, data.rules, 283001, data.gimmicks, data.effects, data.move_types)
	for tick in 30:
		battle.step()
	check("足場が切り替わる直前は無傷", is_equal_approx(battle.hp[0], 500.0) and is_equal_approx(battle.hp[1], 500.0))
	for tick in 2:
		battle.step()
	check("狭い判定の刻みは中央だけ傷つく", is_equal_approx(battle.hp[0], 500.0) and battle.hp[1] < 500.0)
	for tick in 5:
		battle.step()
	check("広い判定へ切り替わり、区域外の兵には効かない", battle.hp[0] < 500.0 and is_equal_approx(battle.hp[20], 500.0))
	for tick in 20:
		battle.step()
	var after: PackedFloat32Array = battle.hp.duplicate()
	for tick in 20:
		battle.step()
	check("判定の終了後は中央も外側も追加のダメージを受けない", battle.hp == after)


# 同じマスの過去の変化を、後から始まった別の台本に書き戻さない。
func check_later_terrain(data: Dictionary) -> void:
	var map := Map.new()
	var raw := Map.blank_dict(20,16)
	map.setup(raw,data.terrains,data.rules,data.objects)
	var cell := Vector2i(5,5)
	var start: int = map.h_at(cell)
	var later := {"tracks":[{"type":"terrain","t0":1.0,"duration":0.1,"cells":[[5,5,8,""]]}]}
	var earlier := {"tracks":[{"type":"terrain","t0":0.0,"duration":0.1,"cells":[[5,5,4,""]]}]}
	var battle := Sim.new()
	battle.setup(map,{"squads":[]},data.units,data.rules,12345,[later,earlier])
	for tick in 60:
		battle.gimmicks.step(tick)
	check("先に終了した地形変化を別の台本の上に書き戻さない", map.h_at(cell) == start + 8)
