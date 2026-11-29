# 地形定義の戦闘開始欄。保存時は構文だけ、戦闘開始時に本文を地形ID順に一度ずつ実行する。
extends RefCounted

const Context := preload("terrain_lua_context.gd")
const Library := preload("library.gd")
const FIELD := "battle_start_lua"

# 作者へ公開する関数は api に登録する。作者の戻り値やテーブルをゲームへ直接渡さない。
const DRIVER := r"""
local source, id, run, read, values, next_word, reset_rng, clock = ...
local messages = {}
local api = {terrain_id = id}
function api.log(message)
    if type(message) ~= "string" and type(message) ~= "number" then
        error("log には文字列か数値を指定してください", 2)
    end
    local line = tostring(message)
    if #messages >= 64 or #line > 4096 then error("ログの上限を超えました", 2) end
    messages[#messages + 1] = line
end
local function text(s, limit)
    if type(s) ~= "string" or #s > limit then error("文字列の型または長さが違います", 3) end
    return s
end
local function host_text(s, limit)
    text(s, limit)
    for _, code in utf8.codes(s) do
        if code == 0 then error("文字列にヌル文字は使えません", 3) end
    end
    return s
end
local function checked(result)
    if result.error then error(result.error, 3) end
    return result.value
end
local function compile(s, name)
    return load(text(s, 262144), name, "t", api)
end
function api.load(s, name, mode, env)
    if env ~= nil or (mode ~= nil and mode ~= "t") then error("本文専用の環境を使ってください", 2) end
    return compile(s, name and text(name, 256) or "=load")
end
function api.read_text(path) return checked(read(host_text(path, 512), false)) end
local function file_chunk(path, module)
    local s = checked(read(host_text(path, 512), module))
    local chunk, problem = compile(s, "@" .. path)
    if not chunk then error(problem, 3) end
    return chunk
end
function api.loadfile(path) return file_chunk(path, false) end
function api.dofile(path) return file_chunk(path, false)() end
local modules, loading = {}, {}
function api.require(name)
    name = text(name, 512)
    if modules[name] ~= nil then return modules[name] end
    if loading[name] then error("モジュールが循環しています", 2) end
    loading[name] = true
    local value = file_chunk(name, true)(name)
    if value == nil then value = true end
    modules[name], loading[name] = value, nil
    return value
end
local function integer(n)
    if type(n) ~= "number" or n % 1 ~= 0 or n < -2147483648 or n > 2147483647 then
        error("32ビットの整数を指定してください", 3)
    end
    return n
end
api.math = {}
function api.math.randomseed(n)
    reset_rng(n == nil and 0 or integer(n))
end
function api.math.random(lo, hi)
    if lo == nil then return next_word() / 4294967296 end
    if hi == nil then lo, hi = 1, lo end
    lo, hi = integer(lo), integer(hi)
    if hi < lo then error("乱数の範囲が逆です", 2) end
    local width = hi - lo + 1
    local limit = 4294967296 - (4294967296 % width)
    local n
    repeat n = next_word() until n < limit
    return lo + n % width
end
function api.real_time()
    return {year=clock.year, month=clock.month, day=clock.day, hour=clock.hour,
            minute=clock.minute, weekday=clock.weekday}
end
function api.save_value(key, value)
    local t = type(value)
    if t == "string" then host_text(value, 4096)
    elseif t ~= "boolean" and (t ~= "number" or value ~= value or value < -9007199254740991 or value > 9007199254740991) then
        error("保存する値は文字・数値・真偽値を指定してください", 2)
    end
    checked(values(host_text(key, 256), true, value))
end
function api.load_value(key) return checked(values(host_text(key, 256), false, false)) end
local chunk, problem = load(source, "@" .. id, "t", api)
if chunk and run then
    debug.sethook(function() error("戦闘開始スクリプトの命令数が多すぎます", 2) end, "", 100000)
    local ok, reason = pcall(chunk)
    debug.sethook()
    if not ok then problem = reason end
end
return {problem = problem or "", lines = table.concat(messages, "\n")}
"""


static func start_context(world: String, game_seed: int, record: Dictionary, root := Library.ROOT) -> Context:
	return Context.new(world, game_seed, record, root)


static func _evaluate(source: String, id: String, run: bool, ctx: Context = null) -> Dictionary:
	if source.strip_edges().is_empty(): return {"problem":"", "lines":""}
	if source.to_utf8_buffer().size() > 65536:
		return {"problem":"%s: Lua 本文の上限は64 KiBです" % id, "lines":""}
	var vm = ClassDB.instantiate("LuaAPI") if ClassDB.class_exists("LuaAPI") else null
	if vm == null: return {"problem":"%s: Lua を読み込めませんでした" % id, "lines":""}
	vm.memory_limit = 4 * 1024 * 1024
	vm.bind_libraries(["base","table","debug","utf8"])
	if not run:
		var syntax = vm.do_string("local s,id=...; local f,e=load(s,'@'..id,'t',{}); return e or ''",[source,id])
		return {"problem":syntax if syntax is String else "Lua 本文を検査できません", "lines":""}
	if ctx == null:
		var bridge := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Bridge")
		var strategy_seed := int(bridge.core.seed_value) if bridge != null and bridge.core != null else 0
		ctx = start_context("", strategy_seed, {})
	var result = vm.do_string(DRIVER,[source,id,run,ctx.read_text,ctx.value_access,ctx.rng.randi,ctx.reset_rng,ctx.input.time])
	if result is Dictionary: return result
	return {"problem":str(result.message) if result != null else "Lua の実行に失敗しました", "lines":""}


static func validate(source: String, id: String) -> String:
	return _evaluate(source,id,false).problem


static func battle_start(map, stage := {}, game_seed := 12345) -> void:
	var scripts := {}
	for id: String in map.terrain_defs:
		var source: String = map.terrain_defs[id].get(FIELD,"")
		if not source.strip_edges().is_empty(): scripts[id] = source
	if scripts.is_empty(): return
	var present := {}
	for i in map.terrain.size():
		if not map.void_cells.is_empty() and map.void_cells[i]: continue
		var ground: String = map.terrain[i]
		if scripts.has(ground): present[ground] = true
		var cover: String = map.cover.get(i,"")
		if scripts.has(cover): present[cover] = true
		if present.size() == scripts.size(): break
	var ids := present.keys()
	ids.sort()
	if ids.is_empty(): return
	var ctx := start_context(map.world, game_seed, stage, map.terrain_library_root)
	for id: String in ids:
		var result := _evaluate(scripts[id],id,true,ctx)
		for line in String(result.lines).split("\n",false):
			print("[地形Lua:%s] %s" % [id,line])
		if not String(result.problem).is_empty():
			push_warning("地形Lua「%s」: %s" % [map.terrain_defs[id].get("name",id),result.problem])
	ctx.finish_battle()
