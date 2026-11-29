extends SceneTree

const TerrainLua := preload("res://scripts/terrain_lua.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const BATTLE_SEED := 12345

class TerrainLog extends Logger:
	var lines := PackedStringArray()

	func _log_message(message: String, _error: bool) -> void:
		if message.begins_with("[地形Lua:"):
			lines.append(message.strip_edges())


var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
	print("OK " if condition else "NG ", label)


func seeded_battle(data: Dictionary) -> Dictionary:
	var map := BattleMap.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := BattleSim.new()
	sim.setup(map, data.stage, data.units, data.rules, BATTLE_SEED, data.gimmicks, data.effects, data.move_types)
	var capture := TerrainLog.new()
	OS.add_logger(capture)
	TerrainLua.battle_start(map)
	OS.remove_logger(capture)
	while sim.winner == -1 and sim.tick < 20000:
		sim.step()
	return {"log": capture.lines, "checksum": sim.checksum(), "winner": sim.winner, "ticks": sim.tick}


func _initialize() -> void:
	var control := TerrainLua._evaluate('log(terrain_id .. "=" .. (2 + 3))', "probe", true)
	check("同じ実行環境で許可した計算とログが動く", control.problem == "" and control.lines == "probe=5")
	for source: String in [
		'io.open("unused-probe-file", "r")', "os.getenv()", 'require("unused_module")',
		'dofile("unused-probe-file")', 'loadfile("unused-probe-file")', 'load("return 1")',
		"debug.getinfo(1)", 'package.searchpath("unused", "")', "math.random()", "math.randomseed(1)",
		"os.time()", "os.clock()", "collectgarbage()", "getmetatable({})", "print(1)"
	]:
		var global_name := source.get_slice("(", 0).get_slice(".", 0)
		var result := TerrainLua._evaluate('log("before")\n' + source + '\nlog("after")', "probe", true)
		var reason := String(result.problem)
		check(source, result.lines == "before" and reason.begins_with("probe:2:") and
				reason.contains("nil value") and reason.contains("global '%s'" % global_name))

	var data := DataLoader.load_all()
	data.terrains.grass[TerrainLua.FIELD] = 'log(terrain_id .. "=" .. (2 * 3))'
	var first := seeded_battle(data)
	var second := seeded_battle(data)
	check("草地の開始ログは両戦闘とも同じ1行", first.log == PackedStringArray(["[地形Lua:grass] grass=6"]) and first.log == second.log)
	check("同じ種で決着・刻み・部隊の照合値が一致", first.winner >= 0 and first == second)
	print("種 %d　決着 %s　刻み %s　照合値 %s" % [BATTLE_SEED, first.winner, first.ticks, first.checksum])
	print("地形Luaの制限：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
