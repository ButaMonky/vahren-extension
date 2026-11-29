# 地形定義の戦闘開始欄。保存時は構文だけ、戦闘開始時に本文を地形ID順に一度ずつ実行する。
extends RefCounted

const FIELD := "battle_start_lua"

# 作者へ公開する関数は api に登録する。作者の戻り値やテーブルをゲームへ直接渡さない。
const DRIVER := r"""
local source, id, run = ...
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
local chunk, problem = load(source, "@" .. id, "t", api)
if chunk and run then
    debug.sethook(function() error("戦闘開始スクリプトの命令数が多すぎます", 2) end, "", 100000)
    local ok, reason = pcall(chunk)
    debug.sethook()
    if not ok then problem = reason end
end
return {problem = problem or "", lines = table.concat(messages, "\n")}
"""


static func _evaluate(source: String, id: String, run: bool) -> Dictionary:
	if source.strip_edges().is_empty(): return {"problem":"", "lines":""}
	if source.to_utf8_buffer().size() > 65536:
		return {"problem":"%s: Lua 本文の上限は64 KiBです" % id, "lines":""}
	var vm = ClassDB.instantiate("LuaAPI") if ClassDB.class_exists("LuaAPI") else null
	if vm == null: return {"problem":"%s: Lua を読み込めませんでした" % id, "lines":""}
	vm.memory_limit = 4 * 1024 * 1024
	vm.bind_libraries(["base","table","debug"])
	var result = vm.do_string(DRIVER,[source,id,run])
	if result is Dictionary: return result
	return {"problem":str(result.message) if result != null else "Lua の実行に失敗しました", "lines":""}


static func validate(source: String, id: String) -> String:
	return _evaluate(source,id,false).problem


static func battle_start(map) -> void:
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
	for id: String in ids:
		var result := _evaluate(scripts[id],id,true)
		for line in String(result.lines).split("\n",false):
			print("[地形Lua:%s] %s" % [id,line])
		if not String(result.problem).is_empty():
			push_warning("地形Lua「%s」: %s" % [map.terrain_defs[id].get("name",id),result.problem])
