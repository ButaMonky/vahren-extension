# 配布用と手元用は同じ入口。世界に置いた見本で読み込み・保存・再生を確かめる。
extends SceneTree

const Lua := preload("res://scripts/terrain_lua.gd")
const ROOT := "user://lua-113-test"
var world := "試験-" + Crypto.new().generate_random_bytes(8).hex_encode()
var passed := 0
var failed := 0

func check(label: String, valid: bool) -> void:
	if valid: passed += 1
	else: failed += 1
	print("OK " if valid else "NG ", label)

func put(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()

func test_auto_battle() -> void:
	const Battle := preload("res://scripts/strategy/strategy_battle.gd")
	const Maps := preload("res://scripts/battle_map.gd")
	const Logs := preload("res://tests/check_terrain_lua_limits.gd").TerrainLog
	var map := Maps.blank_dict(32, 24)
	map.world = world
	map.terrain_overrides = {"grass":{Lua.FIELD:'log(real_time().hour); log(math.random(10000))'}}
	var filename := world + ".json"
	put("res://data/" + filename, JSON.stringify(map))
	var stage := {"map":filename, "_seed":258, "_owners":["a","b"], "_attack_team":0,
		"squads":[{"team":0,"leader":"soldier","troops":[]},{"team":1,"leader":"soldier","troops":[]}]}
	var logs := Logs.new()
	OS.add_logger(logs)
	var first := Battle.run_auto(stage)
	var lines := logs.lines.duplicate()
	logs.lines.clear()
	var record_path := Lua.Context.SAVE_ROOT.path_join(world.sha256_text()).path_join("last_battle.json")
	var recorded: Variant = JSON.parse_string(FileAccess.get_file_as_string(record_path)) if FileAccess.file_exists(record_path) else null
	var replay := stage.duplicate(true)
	replay["_terrain_lua"] = recorded
	var second := Battle.run_auto(replay)
	check("おまかせの開始入力がディスクに残り、復元するとログ・戦闘結果が一致", recorded is Dictionary and stage.has("_terrain_lua") and lines.size() == 2 and lines == logs.lines and first == second)
	if recorded is Dictionary:
		logs.lines.clear()
		replay._terrain_lua.time.hour = 23
		Battle.run_auto(replay)
		check("再生は現在の時計でなく記録の23時を使用", logs.lines.has("[地形Lua:grass] 23"))
	OS.remove_logger(logs)
	DirAccess.remove_absolute("res://data/" + filename)
	DirAccess.remove_absolute(record_path)


func _initialize() -> void:
	var dir := ROOT.path_join(world)
	DirAccess.make_dir_recursive_absolute(dir.path_join("部品"))
	put(dir.path_join("部品/値.lua"), '\uFEFFlog("module"); return 7')
	put(dir.path_join("説明.txt"), "地形の説明")
	put(dir.path_join("部品/制限.lua"), 'return os.time()')
	var outside := ROOT.path_join(world + ".txt")
	put(outside, "世界の外の見本")
	var record := {"trusted":true}
	var ctx = Lua.start_context(world, 12345, record, ROOT)
	var source := 'log(read_text("説明.txt")); log(dofile("部品/値.lua")); log(loadfile("部品/値.lua")()); log(require("部品.値")); log(require("部品.値")); log(load("return 3 + 4")())'
	var result: Dictionary = Lua._evaluate(source, "grass", true, ctx)
	check("世界内の本文とコード、require は一度だけ、文字列を計算", result.problem == "" and result.lines == "地形の説明\nmodule\n7\nmodule\n7\nmodule\n7\n7\n7")
	for forbidden: String in [
		'read_text("../%s.txt")' % world, 'read_text("%s")' % ProjectSettings.globalize_path(outside).replace("\\\\", "/"),
		'read_text("../説明.txt")', 'read_text("C:/説明.txt")', 'loadfile("res://project.godot")',
		'dofile("../隣/値.lua")', 'require("../隣")', 'io.open("説明.txt","w")', 'os.remove("説明.txt")',
		'debug.getinfo(1)', 'package.loadlib("x","x")', 'os.time()', 'os.clock()', 'math.randomseed({})',
		'load("return os.clock()")()', 'dofile("部品/制限.lua")', 'load("return 1", "", "b", {})',
		'save_value("../file", {})'
	]:
		var denied: Dictionary = Lua._evaluate('log("前")\n' + forbidden + '\nlog("後")', "grass", true, ctx)
		check(forbidden, not String(denied.problem).is_empty() and denied.lines == "前")
	check("元のファイルを保持", FileAccess.get_file_as_string(dir.path_join("説明.txt")) == "地形の説明")
	var script := 'local n = load_value("周回") or 0; save_value("周回", n+1); log(n); local t=real_time(); log(t.year*100000000+t.month*1000000+t.day*10000+t.hour*100+t.minute); log(t.weekday); log(math.random()); log(math.random(1,100000)); math.randomseed(9); log(math.random(100000))'
	var first: Dictionary = Lua._evaluate(script, "grass", true, ctx)
	var same = Lua.start_context(world, 12345, JSON.parse_string(JSON.stringify(record)), ROOT)
	var repeat: Dictionary = Lua._evaluate(script, "grass", true, same)
	check("戦闘入力を保存・復元して開始時刻・乱数・周回数が一致", first.problem == "" and first.lines.begins_with("0\n") and first == repeat and record.has("_terrain_lua"))
	var reopened = Lua.start_context(world, 99, {}, ROOT)
	var stored: Dictionary = Lua._evaluate('log(load_value("周回")); log(math.random())', "grass", true, reopened)
	check("新しい戦闘で周回数を復元・別の種で別の乱数", stored.problem == "" and stored.lines.get_slice("\n",0) == "1" and stored.lines.get_slice("\n",1) != first.lines.get_slice("\n",3))
	var other = Lua.start_context(world + "-別", 12345, {}, ROOT)
	var isolated: Dictionary = Lua._evaluate('log(load_value("周回") or "空"); log(math.random())', "grass", true, other)
	check("別世界の値は独立・同じ種の最初の乱数が一致", isolated.problem == "" and isolated.lines == "空\n" + first.lines.get_slice("\n",3))
	var bridge = root.get_node("Bridge")
	var previous = bridge.core
	bridge.core = preload("res://scripts/strategy/core.gd").new()
	bridge.core.seed_value = 12345
	var strategy_result := Lua._evaluate("log(math.random())", "grass", true)
	bridge.core = previous
	check("戦闘外は進行中の戦略の種を使う", strategy_result.problem == "" and strategy_result.lines == first.lines.get_slice("\n",3))
	var scalars := Lua._evaluate('save_value("文字", "山道"); save_value("旗", false); save_value("率", 0.125)', "grass", true, reopened)
	var fresh = Lua.start_context(world, 2, {}, ROOT)
	var recovered := Lua._evaluate('if load_value("旗") == false then log(load_value("文字")); log(load_value("率")) end', "grass", true, fresh)
	check("文字・偽・小数を新しい戦闘で復元", scalars.problem == "" and recovered.problem == "" and recovered.lines == "山道\n0.125")
	test_auto_battle()
	DirAccess.remove_absolute(outside)
	var save_dir := Lua.Context.SAVE_ROOT.path_join(world.sha256_text())
	for key in ["周回","文字","旗","率"]:
		DirAccess.remove_absolute(save_dir.path_join(key.sha256_text() + ".json"))
	DirAccess.remove_absolute(save_dir)
	for path in ["部品/値.lua","部品/制限.lua","説明.txt","部品",""]:
		DirAccess.remove_absolute(dir.path_join(path))
	print("地形Luaの安全な関数：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
