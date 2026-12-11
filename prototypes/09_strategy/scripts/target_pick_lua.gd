# 補助の技の「Luaで選ぶ」（target の pick: "lua"、#1383 成長⑤d）。
#   戦闘の計算の途中（刻みの中）で呼ばれるので、戦場を読む関数（unit_*・select_units）は置かない。
#   候補の値の表だけを渡し、選んだユニット番号の配列を return してもらう。
#   本文の中で使える関数：select_caster()（使う人の番号）、select_candidates()（候補の表の配列）、
#   ipairs・pairs・next・type・tostring・tonumber。ファイル・OS・pcall は置かない。
#   誤り・上限越え（命令数、count を越える人数）・表以外を返したら、その回は誰も選ばない。
extends RefCounted

const SOURCE_LIMIT := 65536
const CANDIDATE_LIMIT := 256   # C++ が近い順に縮めてから渡す（TARGET_LUA_CANDIDATES_MAX）
const COUNT_LIMIT := 64        # 返せる人数の上限（TARGET_COUNT_MAX）

const DRIVER := r"""
local limit = debug.sethook
local set_environment = debug.setupvalue
local scripts = {}
local caster, candidates
local api = {}
for _, name in ipairs({"ipairs", "pairs", "next", "type", "tostring", "tonumber"}) do api[name] = _G[name] end
function api.select_caster() return caster end
function api.select_candidates() return candidates end

local environment = setmetatable({}, {
    __index = api,
    __newindex = function() error("Luaで選ぶ本文では大域変数を変更できません", 2) end,
    __metatable = false
})

function compile_target_pick(id, source)
    local chunk, problem = load(source, "@Luaで選ぶ", "t", environment)
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
end

function evaluate_target_pick(id, caster_unit, count, rows)
    local chunk = scripts[id]
    if not chunk then return {problem = "Luaで選ぶ本文が登録されていません"} end
    caster, candidates = caster_unit, rows or {}
    set_environment(chunk, 1, environment)
    limit(function() error("Luaで選ぶ本文の命令数が多すぎます") end, "", 10000)
    local ok, result = pcall(chunk)
    limit()
    caster, candidates = nil, nil
    if not ok then return {problem = tostring(result)} end
    if type(result) ~= "table" then
        return {problem = "選んだユニット番号の配列 {...} を return してください"}
    end
    local size = #result
    if size > count then
        return {problem = "選べるのは" .. count .. "人までです（" .. size .. "人を返しました）"}
    end
    local chosen = {}
    for i = 1, size do
        local u = result[i]
        if type(u) ~= "number" or u ~= u or u % 1 ~= 0 then
            return {problem = "返す配列にはユニット番号（整数）だけを入れてください"}
        end
        chosen[i] = u
    end
    return {problem = "", chosen = chosen}
end
"""

var _vm


# 本文を一度だけ組み立てる。空なら成功、それ以外は誤りの文。
func compile(id: String, source: String) -> String:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return "Lua 本文の上限は64 KiBです。"
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return "Lua を起動できません。"
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 4 * 1024 * 1024
		_vm.bind_libraries(["base", "debug"])
		var loaded = _vm.do_string(DRIVER)
		if not _vm.function_exists("compile_target_pick"):
			_vm = null
			return _problem(loaded)
	var result = _vm.call_function("compile_target_pick", [id, source])
	return result if result is String else _problem(result)


# 候補の表（1件＝{u, hp, max_hp, dist, leader, person, type}、番号の小さい順）を渡して選ばせる。
#   戻り値：{"chosen": PackedInt32Array（返した順）, "problem": 誤りの文（空なら成功）}。誤りなら chosen は空。
func evaluate(id: String, caster: int, count: int, candidates: Array) -> Dictionary:
	var chosen := PackedInt32Array()
	if _vm == null:
		return {"chosen": chosen, "problem": "Luaで選ぶ本文が登録されていません。"}
	if candidates.size() > CANDIDATE_LIMIT:
		candidates = candidates.slice(0, CANDIDATE_LIMIT)
	var result = _vm.call_function("evaluate_target_pick", [id, caster, clampi(count, 1, COUNT_LIMIT), candidates])
	if not result is Dictionary:
		return {"chosen": chosen, "problem": _problem(result)}
	var problem := String(result.get("problem", ""))
	if not problem.is_empty():
		return {"chosen": chosen, "problem": problem}
	var list: Variant = result.get("chosen", [])
	var items: Array = []
	if list is Array:
		items = list
	elif list is Dictionary:
		for i in range(1, list.size() + 1):
			items.append(list.get(i, list.get(float(i))))
	for item: Variant in items:
		if not (item is int or item is float):
			return {"chosen": PackedInt32Array(), "problem": "返す配列にはユニット番号（整数）だけを入れてください"}
		chosen.append(int(item))
	return {"chosen": chosen, "problem": ""}


func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "Luaで選ぶ本文を実行できませんでした。"
