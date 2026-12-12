# 配列の小関数の Lua ライブラリ（#1535 段階Q1。戦略・戦闘で共通）。
#   SOURCE は Lua の本文。`local api, sort_order, rand_index = ...` で受け取り、api に
#   pick_random・random_int・take・filter・sort_by・count・contains・union・except を足す。
#   どれも引数の配列を書き換えず、いつも新しい配列を返す。誤りは Lua のエラー。
#   rand_index(count)：0〜count-1 の整数を返す（呼び所ごとに渡す。無ければ乱数を使う呼び方だけ誤り）。
#   sort_order(keys, descending)：安定な並べ替えの順番（1 始まりの番号の配列）を返す。
#     Lua の table.sort は安定でなく、並べ替えの本体が Lua の命令数を使うので、GDScript 側でやる。
# 使い方は tests/check_lua_list_lib.gd を参照。
extends RefCounted

const LIST_LIMIT := 4096

const SOURCE := r"""
local api, sort_order, rand_index = ...
local type, next, error = type, next, error
local LIMIT = 4096
local NO_RANDOM = "ここでは乱数を使えません"

-- 1 番から隙間なく並んだ表（LIMIT 件まで）か確かめる。誤りは呼んだ関数の呼び出し元の位置で出す。
local function check(list)
    if type(list) ~= "table" then
        error("配列 {...} を渡してください（4096件まで）", 3)
    end
    local n = #list
    if n > LIMIT then
        error("配列 {...} を渡してください（4096件まで）", 3)
    end
    local seen = 0
    for _ in next, list do seen = seen + 1 end
    if seen ~= n then
        error("配列 {...} を渡してください（4096件まで）", 3)
    end
    return n
end

local function count_arg(n)
    if type(n) ~= "number" or n % 1 ~= 0 or n < 0 then
        error("個数は0以上の整数で指定してください", 3)
    end
    return n
end

local function function_arg(fn)
    if type(fn) ~= "function" then
        error("fn は関数で指定してください", 3)
    end
    return fn
end

-- 文字か整数だけ（union・except・contains の要素）。
local function plain_key(x)
    local t = type(x)
    if t == "string" then return x end
    if t == "number" and x % 1 == 0 then return x end
    error("要素は文字か整数にしてください", 3)
end

local function draw(count)
    if rand_index == nil then error(NO_RANDOM, 3) end
    local v = rand_index(count)
    if type(v) ~= "number" or v % 1 ~= 0 or v < 0 or v >= count then
        error("乱数の値が正しくありません", 3)
    end
    return v
end

function api.pick_random(list, n)
    local total = check(list)
    if n == nil then n = 1 end
    count_arg(n)
    local out = {}
    if n >= total then
        for i = 1, total do out[i] = list[i] end
        return out
    end
    if n == 0 then return out end
    if rand_index == nil then error(NO_RANDOM, 2) end
    local work = {}
    for i = 1, total do work[i] = list[i] end
    for i = 1, n do
        local j = i + draw(total - i + 1)
        work[i], work[j] = work[j], work[i]
        out[i] = work[i]
    end
    return out
end

function api.random_int(a, b)
    if type(a) ~= "number" or type(b) ~= "number" or a % 1 ~= 0 or b % 1 ~= 0 then
        error("random_int は整数 a, b で指定してください", 2)
    end
    if a > b then error("random_int は a <= b で指定してください", 2) end
    if b - a >= 2147483647 then error("random_int の範囲が広すぎます", 2) end
    return (a + draw(b - a + 1)) | 0
end

function api.take(list, n)
    local total = check(list)
    count_arg(n)
    local out = {}
    if n > total then n = total end
    for i = 1, n do out[i] = list[i] end
    return out
end

function api.filter(list, fn)
    local total = check(list)
    function_arg(fn)
    local out, m = {}, 0
    for i = 1, total do
        local v = list[i]
        if fn(v) then
            m = m + 1
            out[m] = v
        end
    end
    return out
end

function api.sort_by(list, fn, order)
    local total = check(list)
    function_arg(fn)
    local descending = false
    if order == "desc" then
        descending = true
    elseif order ~= nil and order ~= "asc" then
        error('order は "asc" か "desc" で指定してください', 2)
    end
    local out = {}
    if total == 0 then return out end
    local keys = {}
    for i = 1, total do
        keys[i] = fn(list[i])
    end
    -- nil を返した所は keys に穴があくので、順番の件数が合わなければ誤り（命令数を節約するためここで確かめる）。
    local ranks = sort_order(keys, descending)
    if type(ranks) ~= "table" then error(ranks, 2) end
    if ranks[total] == nil or ranks[total + 1] ~= nil then
        error("sort_by の fn は数か文字を返してください", 2)
    end
    for i = 1, total do out[i] = list[ranks[i]] end
    return out
end

function api.count(list, fn)
    local total = check(list)
    if fn == nil then return total end
    function_arg(fn)
    local m = 0
    for i = 1, total do
        if fn(list[i]) then m = m + 1 end
    end
    return m
end

function api.contains(list, x)
    local total = check(list)
    for i = 1, total do
        if list[i] == x then return true end
    end
    return false
end

function api.union(a, b)
    local na, nb = check(a), check(b)
    local seen, out, m = {}, {}, 0
    for i = 1, na do
        local v = a[i]
        if seen[plain_key(v)] == nil then
            seen[v] = true
            m = m + 1
            out[m] = v
        end
    end
    for i = 1, nb do
        local v = b[i]
        if seen[plain_key(v)] == nil then
            seen[v] = true
            m = m + 1
            out[m] = v
        end
    end
    return out
end

function api.except(a, b)
    local na, nb = check(a), check(b)
    local drop, out, m = {}, {}, 0
    for i = 1, nb do drop[plain_key(b[i])] = true end
    for i = 1, na do
        local v = a[i]
        if drop[plain_key(v)] == nil then
            m = m + 1
            out[m] = v
        end
    end
    return out
end
"""


# 並べ替えの順番だけを返す（安定。同じ値は元の順）。keys は Lua から来た値の配列（数だけ、または文字だけ）。
# 戻り値：1 始まりの番号の配列。誤り（空き・nil・数と文字の混在・NaN・数でも文字でもない値）なら String。
static func sort_order(keys: Variant, descending: bool) -> Variant:
	var list: Array = []
	if keys is Array:
		list = keys
	elif keys is Dictionary and (keys as Dictionary).is_empty():
		list = []
	else:
		return "sort_by の fn は数か文字を返してください"
	if list.size() > LIST_LIMIT:
		return "配列 {...} を渡してください（4096件まで）"
	var is_number := false
	var is_text := false
	for key in list:
		if key is float or key is int:
			if key is float and is_nan(key):
				return "sort_by の fn が NaN を返しました"
			is_number = true
		elif key is String:
			is_text = true
		else:
			return "sort_by の fn は数か文字を返してください"
	if is_number and is_text:
		return "sort_by の fn は数か文字のどちらかにそろえてください"
	var ranks: Array = []
	for i in list.size():
		ranks.append(i)
	# 同じ値は元の順（番号の小さい方が先）にする比べ方。sort_custom の安定さに頼らない。
	ranks.sort_custom(_before.bind(list, descending))
	var out: Array = []
	for r in ranks:
		out.append(int(r) + 1)
	return out


static func _before(a: int, b: int, keys: Array, descending: bool) -> bool:
	var ka: Variant = keys[a]
	var kb: Variant = keys[b]
	if ka == kb:
		return a < b
	if descending:
		return ka > kb
	return ka < kb
