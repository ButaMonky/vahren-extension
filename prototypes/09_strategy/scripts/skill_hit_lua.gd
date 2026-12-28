# 戦闘の命中から呼ぶLua。作者には値の読み取りと、一回分の状態の要求だけを公開する。
#   成長④（#1362）：経験値の読み取りと要求。要求は Lua の中では貯めるだけで、Lua が正常に終わったあと
#   戦闘側（battle_sim）が書いた順に適用する。1回の命中で出せる要求は EXP_REQUEST_LIMIT まで。
#   成長⑤d（#1383）：select_units{...}（対象選び）・unit_*（ユニットを読む）・status_apply/remove（状態の要求）。
#   どれも刻みの外（命中時・補助の技のかけたとき）だけで動く。状態の要求は1回の実行で STATUS_REQUEST_LIMIT まで。
#   巻き戻し（#1447）：rewind_save()（使い手＝hit_attacker の保存の要求。この刻みの最後に写す）・rewind_saved()（読むだけ）。
#   持ち主と使い手（#1468 段階C）：rewind_save(u)（持ち主 u・使い手 hit_attacker）・rewind_holder()。戻る直前の Lua
#   （技の rewind_lua）の中だけ rewind_caster・rewind_fallen_tick・rewind_to_tick。select_units の base = "unit"（base_unit）。
#   時限の印（#1468 段階B）：timer_set・timer_set_after・timer_clear（要求。巻き戻しでも消えない）・timer_left・timer_now、
#   印の Lua（技の timer_lua）の中だけ timer_unit・timer_source・timer_name。1回の実行で出せる印の要求は TIMER_REQUEST_LIMIT まで。
#   技の封印と Lua の体力（#1468 段階D）：skill_seal・skill_unseal（要求。巻き戻しでも消えない）・skill_sealed（読むだけ）、
#   unit_damage・unit_heal（要求。巻き戻しで消える側）。1回の実行で出せる要求は SEAL_REQUEST_LIMIT・HP_REQUEST_LIMIT まで。
#   能力（#1582）：unit_stat(u, "magic") など（読むだけ。consti・custom は unit_stat(u, "consti", "火") の形）。
#   合図（#1539 段階 H1）：watch・unwatch（要求。巻き戻しでも消えない）、合図の Lua（場所 "hook"）の中だけ
#   hook_unit・hook_on・hook_other・hook_amount・hook_detail・hook_name・hook_watcher。要求は WATCH_REQUEST_LIMIT 件まで。
#   戦闘のイベントの入口（段階 H4）：battle_event("名前")（合図の Lua の中だけ。1回の実行で1件。要求）。
#   原作式の技（#1496）：shot{...}（部品を作る）・部品:next{...}（つなぎ）・skill_part("技ID#部品名")（保存済みの部品）・
#   fire(部品, {at = 番号, target = 番号})（撃つ要求。持ち主は hit_attacker）。要求は1回の実行で FIRE_REQUEST_LIMIT 件まで。
#   作った部品は戦闘の部品の表に足し、途中保存（版34）にも残る。戻る直前の Lua では撃てない（巻き戻しで消えるため）。
#   人材（#1721 段階Q4）：find_persons{...}・person_get(id, 欄)（"state" も）・person_units(id)・unit_distance_to(u, x, y)・
#   battle_time_left()・配列の小関数（lua_list_lib。pick_random・random_int は戦闘の乱数）。どれも読むだけ。
#   発動条件・周期・Luaで選ぶ・ギミックの開始条件の Lua には置かない。
#   召喚（BATTLE-SUMMON-SKILLS §6、段階 S2）：summon_unit{...}。要求ではなくその場で出し、出た番号の配列を返す
#   （同じ Lua の続きで watch などに渡せる）。後で Lua が誤りで止まっても出た召喚物は残る。1回の実行で4回・24体まで。
#   戻る直前の Lua では使えない（戻るとユニットが消えるため）。
#   置いた物（#3120）：set_object_state(名前, 欄, 値)・break_object(名前)（要求。巻き戻しで消える側）・
#   object_unit(名前)・object_state(名前)（読むだけ）。名前は地図で付けたイベント用の名前。1回の実行で OBJECT_REQUEST_LIMIT 件まで。
#   ファイル・OS の関数は置かない。置くのは値だけを扱う基本の関数（ipairs など）だけ。
extends RefCounted

const ListLib := preload("res://scripts/lua_list_lib.gd")
const PersonQuery := preload("res://scripts/person_query.gd")

const SOURCE_LIMIT := 65536
const EXP_REQUEST_LIMIT := 16
const STATUS_REQUEST_LIMIT := 64
const TIMER_REQUEST_LIMIT := 64
const TIMER_MAX_SECONDS := 3600
const SEAL_REQUEST_LIMIT := 64
const HP_REQUEST_LIMIT := 64
const HP_AMOUNT_MAX := 99999
const WATCH_REQUEST_LIMIT := 64
const WATCH_TARGET_LIMIT := 64
const WATCH_TIMES_MAX := 9999
const WATCH_SECONDS_MAX := 3600
const SHOT_LIMIT := 64
const FIRE_REQUEST_LIMIT := 16
const FIRE_PART_LIMIT := 64
const OBJECT_REQUEST_LIMIT := 32   # 置いた物の要求（#3120。Lua の同じ名前の値と同じ）

const DRIVER := r"""
local limit = debug.sethook
local math_huge = 1 / 0
local EXP_REQUEST_LIMIT, STATUS_REQUEST_LIMIT, TIMER_REQUEST_LIMIT, TIMER_MAX_SECONDS,
    SEAL_REQUEST_LIMIT, HP_REQUEST_LIMIT, HP_AMOUNT_MAX, WATCH_REQUEST_LIMIT, WATCH_TARGET_LIMIT,
    WATCH_TIMES_MAX, WATCH_SECONDS_MAX, SHOT_LIMIT, FIRE_REQUEST_LIMIT, FIRE_PART_LIMIT,
    LIB_SOURCE, SORT_ORDER, FIND_SOURCE = ...
local set_environment = debug.setupvalue
local scripts = {}
-- rewind_holder_req：rewind_save で受け付けた持ち主の番号（受け付けていなければ false）。
local damage, tick, requested, removing, rewind_holder_req
local attacker, target, read, exp_requests, status_requests
-- 場所（"hit"・"buff"・"timer"・"rewind"）・C++ の刻み・1秒の刻み数・印の下限・動いている印・印の要求・
-- 戻る直前の値 {持ち主, 使い手, 倒れた刻み, 戻り先の刻み}（#1468）。
local place, now, rate, floor_tick, timer_info, timer_requests, rewind_info
-- 封印の要求 {"seal"/"unseal", 番号}・体力の要求 {"damage"/"heal", 番号, 量}（#1468 段階D。書いた順）。
local seal_requests, hp_requests
-- 合図（#1539）：watch・unwatch の要求・合図の Lua の値 {誰に, 何が, 誰から, どれだけ, 詳細, 名前, 見張る人}・
-- この技の合図の名前の集合・この技の型 ID。
local watch_requests, hook_info, hook_name_set, hook_skill
-- 戦闘のイベントの要求（#1603。合図の Lua の中の battle_event の名前。無ければ nil）。
local event_request
-- 原作式の技（#1496）：この実行で作った部品の数・撃つ要求 {"fire", 部品の組か "技ID#部品名", at, target}。
local shot_count, fire_requests
-- 召喚（段階 S2）：この実行で summon_unit を呼んだ回数と出た体数・この Lua の技の型・上限の足し引きの要求。
local summon_calls, summon_total, summon_skill_type, summon_limit_requests
-- 技の持ち方（段階 S5）：skill_grant・skill_remove・skill_copy・transform の要求（書いた順）。
local skill_change_requests
-- 置いた物（#3120）：set_object_state・break_object の要求 {"set", 名前, 欄, 値} か {"break", 名前}（書いた順）。
local object_requests
local api = {}
-- 値だけを扱う基本の関数（ファイル・OS・pcall は置かない）。
for _, name in ipairs({"ipairs", "pairs", "next", "type", "tostring", "tonumber"}) do api[name] = _G[name] end

function api.hit_damage() return damage end
-- 物語の時計（巻き戻しても戻らない）。発動条件の Lua の battle_tick() は C++ の刻み（戻る）。
function api.battle_tick() return tick end
function api.hit_attacker() return attacker end
function api.hit_target() return target end

local function unit_number(u)
    if type(u) ~= "number" or u % 1 ~= 0 or u < 0 then
        error("ユニット番号は0以上の整数で指定してください", 3)
    end
    return u
end
local function finite(n, what)
    if type(n) ~= "number" or n ~= n or n == math_huge or n == -math_huge then
        error(what .. "は数で指定してください", 3)
    end
    return n
end
local function rate_name(name)
    if type(name) ~= "string" or #name == 0 or #name > 64 then
        error("倍率の名前は1〜64バイトの文字で指定してください", 3)
    end
    return name
end
local function reader(what)
    return function(u)
        u = unit_number(u)
        if read == nil then return nil end
        return read(what, u, "")
    end
end
for _, what in ipairs({"exp_get", "exp_total", "exp_next", "exp_need", "exp_earned", "level_get",
        "level_start", "level_max", "exp_rate_get", "is_alive", "summon_root", "exp_start", "can_change",
        "summon_parent", "summon_children"}) do
    api[what] = reader(what)
end
function api.exp_earned_by(u, kind)
    u = unit_number(u)
    if type(kind) ~= "string" then error("場面は文字で指定してください", 2) end
    if read == nil then return nil end
    return read("exp_earned", u, kind)
end
function api.same_side(u1, u2)
    u1, u2 = unit_number(u1), unit_number(u2)
    if read == nil then return false end
    return read("same_side", u1, u2)
end
local function request(...)
    if #exp_requests >= EXP_REQUEST_LIMIT then
        error("一度の命中で出せる経験値の要求は" .. EXP_REQUEST_LIMIT .. "までです", 3)
    end
    exp_requests[#exp_requests + 1] = {...}
end
function api.exp_add(u, n) request("add", unit_number(u), finite(n, "経験値の量")) end
function api.exp_scale(u, rate) request("scale", unit_number(u), finite(rate, "倍率")) end
function api.exp_set(u, n)
    n = finite(n, "経験値の量")
    if n < 0 then error("経験値の量は0以上で指定してください", 2) end
    request("set", unit_number(u), n)
end
function api.level_up(u, steps)
    if steps == nil then steps = 1 end
    if type(steps) ~= "number" or steps ~= steps or steps % 1 ~= 0 or steps < 1 or steps > 100 then
        error("上げる段は1〜100の整数で指定してください", 2)
    end
    request("level_up", unit_number(u), steps)
end
function api.exp_take(from, to, n) request("take", unit_number(from), unit_number(to), finite(n, "経験値の量")) end
function api.exp_rate_set(u, name, rate, seconds)
    request("rate_set", unit_number(u), rate_name(name), finite(rate, "倍率"), finite(seconds, "秒"))
end
function api.exp_rate_clear(u, name) request("rate_clear", unit_number(u), rate_name(name)) end
local function request_status(id, remove)
    if type(id) ~= "string" or #id == 0 then
        error("効果のIDを文字で指定してください", 2)
    end
    if requested ~= nil then
        error("一度の命中で指定できる状態は一つです", 2)
    end
    requested, removing = id, remove
end
function api.apply_status(id) request_status(id, false) end

-- 巻き戻し（#1447・#1468 段階C）。使い手（hit_attacker）の保存を要求する。持ち主は u（省略なら使い手）。
-- 保存できるときだけ true を返し、要求は Lua が正常に終わったあと戦闘側へ渡す（写すのはその刻みの最後）。
-- 戻る直前の Lua の中では必ず false（巻き戻しの途中で新しく保存しても意味がないため）。
function api.rewind_save(u)
    if u ~= nil then u = unit_number(u) end
    if place == "rewind" or read == nil or attacker == nil then return false end
    -- 戦闘側に「使い手 attacker が持ち主 u で保存できるか」を聞く。u を省略したときは "" を渡し、
    -- 戦闘側は持ち主を使い手とみなす（陣営・建物の検査は持ち主を書いたときだけ）。
    if read("rewind_can_save", attacker, u == nil and "" or u) ~= true then return false end
    rewind_holder_req = u == nil and attacker or u
    return true
end
function api.rewind_saved()
    if read == nil or attacker == nil then return false end
    return read("rewind_saved", attacker, "") == true or rewind_holder_req ~= false
end
-- 使い手の保存の持ち主の番号。戻る直前の Lua では倒れた持ち主。保存が無ければ nil。
function api.rewind_holder()
    if place == "rewind" then return rewind_info[1] end
    if rewind_holder_req ~= false then return rewind_holder_req end
    if read == nil or attacker == nil then return nil end
    return read("rewind_holder", attacker, "")
end
-- 戻る直前の Lua だけの値（ほかの場所では nil）。刻みは C++ の刻み。
function api.rewind_caster() if place == "rewind" then return rewind_info[2] end return nil end
function api.rewind_fallen_tick() if place == "rewind" then return rewind_info[3] end return nil end
function api.rewind_to_tick() if place == "rewind" then return rewind_info[4] end return nil end
function api.remove_status(id) request_status(id, true) end

-- ユニットを読む（#1383 ⑤d）。範囲外の番号・倒れた人は nil（真偽の関数は false）。
local function unit_value(what, empty)
    return function(u)
        u = unit_number(u)
        if read == nil then return empty end
        local value = read(what, u, "")
        if value == nil then return empty end
        return value
    end
end
for _, what in ipairs({"unit_hp", "unit_max_hp", "unit_side", "unit_person", "unit_type", "unit_origin"}) do
    api[what] = unit_value(what, nil)
end
for _, what in ipairs({"unit_alive", "unit_is_leader", "unit_is_building", "unit_is_copy"}) do
    api[what] = unit_value(what, false)
end
function api.unit_pos(u)
    u = unit_number(u)
    if read == nil then return nil end
    local p = read("unit_pos", u, "")
    if type(p) ~= "table" then return nil end
    return p[1], p[2]
end
function api.unit_distance(a, b)
    a, b = unit_number(a), unit_number(b)
    if read == nil then return nil end
    return read("unit_distance", a, b)
end
function api.unit_has_status(u, id)
    u = unit_number(u)
    if type(id) ~= "string" or #id == 0 then error("状態のIDを文字で指定してください", 2) end
    if read == nil then return false end
    return read("unit_has_status", u, id) == true
end
-- 能力を読む（#1582）。name は原作と同じ名前（attack・defense・magic・magdef・dext・speed・move・hp・mp・
-- hprec・mprec・brave・summon_max）。consti と custom は key（属性・自作の能力の名前）も要る。読むだけ。
-- 知らない名前・倒れた人は nil。
function api.unit_stat(u, name, key)
    u = unit_number(u)
    if type(name) ~= "string" or #name == 0 then error("能力の名前を文字で指定してください", 2) end
    if name == "consti" or name == "custom" then
        if type(key) ~= "string" or #key == 0 then
            error(name .. " は2つ目に名前（" .. (name == "consti" and "属性" or "自作の能力") .. "）を文字で指定してください", 2)
        end
        if read == nil then return nil end
        return read("unit_stat_" .. name, u, key)
    end
    if read == nil then return nil end
    return read("unit_stat", u, name)
end

-- 状態の要求（#1383 ⑤d）。Lua の後に、書いた順に戦闘へかける・外す。
local function request_unit_status(kind, u, id, stacks)
    if type(id) ~= "string" or #id == 0 then error("状態のIDを文字で指定してください", 3) end
    if #status_requests >= STATUS_REQUEST_LIMIT then
        error("一度に出せる状態の要求は" .. STATUS_REQUEST_LIMIT .. "件までです", 3)
    end
    status_requests[#status_requests + 1] = {kind, u, id, stacks}
end
function api.status_apply(u, id, stacks)
    u = unit_number(u)
    if stacks == nil then stacks = 1 end
    if type(stacks) ~= "number" or stacks ~= stacks or stacks % 1 ~= 0 or stacks < 1 or stacks > 16 then
        error("重ね数は1〜16の整数で指定してください", 2)
    end
    request_unit_status("apply", u, id, stacks)
end
function api.status_remove(u, id) request_unit_status("remove", unit_number(u), id, 0) end

-- 対象を選ぶ（#1383 ⑤d）。欄は技の target と同じ。基準 self は hit_attacker()。返り値はユニット番号の配列。
local SELECT_KEYS = {base = "string", base_person = "string", base_mark = "string", shape = "string",
    area = "string", side = "string", in_area = "string", with_status = "string", without_status = "string",
    pick = "string", radius = "number", angle = "number", length = "number", width = "number",
    hp_below = "number", count = "number", include_self = "boolean", skip_affected = "boolean",
    roles = "list", persons = "list", unit_types = "list", base_unit = "number",
    origins = "list", same_origin = "number"}
local function select_spec(spec)
    if type(spec) ~= "table" then error("select_units には表 {...} を渡してください", 3) end
    if spec.pick == "lua" then error("select_units では pick = \"lua\" は使えません", 3) end
    local out = {}
    for key, value in pairs(spec) do
        local kind = SELECT_KEYS[key]
        if kind == nil then error("select_units に知らない欄 " .. tostring(key) .. " があります", 3) end
        if kind == "list" then
            if type(value) ~= "table" or #value > 256 then
                error(key .. " は名前の配列 {\"...\"} で書いてください", 3)
            end
            local list = {}
            for i = 1, #value do
                if type(value[i]) ~= "string" then error(key .. " は名前の配列です", 3) end
                list[i] = value[i]
            end
            out[key] = list
        elseif type(value) ~= kind then
            error("select_units の " .. key .. " の値の種類が違います", 3)
        else
            out[key] = value
        end
    end
    -- 基準「指定のユニット」（#1468 段階C）：base = "unit" のときだけ base_unit（0以上の整数）を書く。
    if out.base == "unit" then
        if out.base_unit == nil then
            error("select_units の base = \"unit\" には base_unit（ユニット番号）が要ります", 3)
        end
        if out.base_unit ~= out.base_unit or out.base_unit % 1 ~= 0 or out.base_unit < 0 then
            error("ユニット番号は0以上の整数で指定してください", 3)
        end
    elseif out.base_unit ~= nil then
        error("select_units の base_unit は base = \"unit\" のときだけ書けます", 3)
    end
    return out
end
function api.select_units(spec)
    spec = select_spec(spec)
    if read == nil or attacker == nil then return {} end
    local result = read("select_units", attacker, spec)
    if type(result) == "string" then error(result, 2) end
    if type(result) ~= "table" then return {} end
    return result
end

-- 人材を探す・読む（#1721 段階Q4）。人材は戦闘へ渡した写し（戦略の戦闘は全人材、ほかは出撃枠の人材）。読むだけ。
--   戦闘につながっていないとき（read が nil。エディターの下見）は find_persons は空、person_get は nil。
local function query_filter(spec)
    if read == nil then return {} end
    return read("person_filter", 0, spec)
end
local function query_sort(ids, key)
    if read == nil then return ids end
    return read("person_sort", 0, {ids = ids, key = key})
end
local function query_get(id, key)
    if read == nil then return {"ok", nil} end
    return read("person_get", 0, {id = id, key = key})
end
local function query_warn(message)
    if read ~= nil then read("person_warn", 0, message) end
end
-- 配列の小関数（lua_list_lib）の乱数は戦闘の乱数（C++ の rng_index）。乱数を使う呼び方のときだけ進む。
local function battle_rand(count)
    if read == nil then error("ここでは乱数を使えません", 4) end
    local value = read("rand_index", 0, count)
    if value == nil then error("戦闘ライブラリが古いため乱数を使えません", 4) end
    return value
end
do
    local lib_chunk, lib_problem = load(LIB_SOURCE, "@lua_list_lib", "t")
    if not lib_chunk then error(lib_problem) end
    lib_chunk(api, SORT_ORDER, battle_rand)
    local find_chunk, find_problem = load(FIND_SOURCE, "@person_query", "t")
    if not find_chunk then error(find_problem) end
    find_chunk(api, query_filter, query_sort, query_get, SORT_ORDER, query_warn)
end
-- その人材の本人の隊長の生きているユニット番号（番号順。ふつう 0 か 1 件）。unit_person の逆。
function api.person_units(id)
    if type(id) ~= "string" then error("person_units の id は人材 ID（文字）で指定してください", 2) end
    if read == nil then return {} end
    local result = read("person_units", 0, id)
    if type(result) ~= "table" then return {} end
    return result
end
-- ユニットの中心と地点（マス）の距離（unit_distance と同じ測り方）。倒れた人は nil。
function api.unit_distance_to(u, x, y)
    u = unit_number(u)
    x, y = finite(x, "x"), finite(y, "y")
    if read == nil then return nil end
    return read("unit_distance_to", u, {x, y})
end
-- 残り秒。制限が無ければ nil。
function api.battle_time_left()
    if read == nil then return nil end
    return read("battle_time_left", 0, "")
end

-- 召喚（BATTLE-SUMMON-SKILLS §6、段階 S2）。欄の形をここで確かめ、値の範囲は戦闘側が確かめる。
local SUMMON_UNIT_KEYS = {unit = true, count = true, squad = true, place = true, x = true, y = true, near = true,
    follow = true, seconds = true, vanish_with_caster = true, level = true, side = true, grant = true}
local function summon_copy(value, key)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do
        if type(v) == "table" then error("summon_unit の " .. key .. " の中に表は書けません", 4) end
        out[k] = v
    end
    return out
end
-- 人材を呼ぶ（写し。段階 S3）：person は人材IDか配列。unit・count・level は無い。
local SUMMON_PERSON_KEYS = {person = true, squad = true, place = true, x = true, y = true, near = true,
    follow = true, seconds = true, vanish_with_caster = true, side = true, grant = true}
local function summon_call(name, keys, spec)
    if type(spec) ~= "table" then error(name .. " には欄の表 {...} を渡してください", 3) end
    if place == "rewind" then error("戻る直前の Lua では召喚できません", 3) end
    local out = {}
    for key, value in pairs(spec) do
        if type(key) ~= "string" or not keys[key] then
            error(name .. " に知らない欄 " .. tostring(key) .. " があります", 3)
        end
        out[key] = summon_copy(value, key)
    end
    if summon_calls >= 4 then error("1回の実行で召喚（summon_unit・summon_person）を呼べるのは合わせて4回までです", 3) end
    summon_calls = summon_calls + 1
    if read == nil or attacker == nil then return {} end
    out.room = 24 - summon_total
    out.skill_type = summon_skill_type
    local result = read(name, attacker, out)
    if type(result) == "string" then error(result, 3) end
    if type(result) ~= "table" then return {} end
    local copy = {}
    for i = 1, #result do copy[i] = result[i] end
    summon_total = summon_total + #copy
    return copy
end
function api.summon_unit(spec) return summon_call("summon_unit", SUMMON_UNIT_KEYS, spec) end
function api.summon_person(spec) return summon_call("summon_person", SUMMON_PERSON_KEYS, spec) end

-- ⑨ 限度数（段階 S2b）。summon_count は読むだけ（整数）。summon_limit_add は要求（Lua の後に適用、巻き戻しで戻らない）。
local SUMMON_COUNT_KEYS = {what = true, by = true, span = true, unit = true, skill = true}
function api.summon_count(spec)
    if type(spec) ~= "table" then error("summon_count には欄の表 {...} を渡してください", 2) end
    local out = {}
    for key, value in pairs(spec) do
        if type(key) ~= "string" or not SUMMON_COUNT_KEYS[key] then
            error("summon_count に知らない欄 " .. tostring(key) .. " があります", 2)
        end
        if type(value) == "table" then error("summon_count の欄に表は書けません", 2) end
        out[key] = value
    end
    if read == nil or attacker == nil then return 0 end
    out.skill_type = summon_skill_type
    local result = read("summon_count", attacker, out)
    if type(result) == "string" then error(result, 2) end
    return type(result) == "number" and result or 0
end
function api.summon_limit_add(u, n, opts)
    u = unit_number(u)
    if type(n) ~= "number" or n % 1 ~= 0 or n < -99 or n > 99 then
        error("summon_limit_add の n は -99〜99 の整数です", 2)
    end
    local what, skill = "", ""
    if opts ~= nil then
        if type(opts) ~= "table" then error("summon_limit_add の3つ目は {what = ..., skill = ...} です", 2) end
        for key, value in pairs(opts) do
            if key ~= "what" and key ~= "skill" then
                error("summon_limit_add に知らない欄 " .. tostring(key) .. " があります", 2)
            end
        end
        if opts.what ~= nil then
            if opts.what ~= "uses" and opts.what ~= "spawned" and opts.what ~= "alive" then
                error("summon_limit_add の what は uses・spawned・alive のどれかです", 2)
            end
            what = opts.what
        end
        if opts.skill ~= nil then
            if type(opts.skill) ~= "string" or #opts.skill == 0 or #opts.skill > 128 then
                error("summon_limit_add の skill は技IDです", 2)
            end
            skill = opts.skill
        end
    end
    if #summon_limit_requests >= 64 then error("1回の実行で summon_limit_add は64件までです", 2) end
    if now ~= nil then summon_limit_requests[#summon_limit_requests + 1] = {u, n, what, skill} end
    return now ~= nil
end

-- 技の持ち方（段階 S5 §4・§5.2）。unit_skills は読むだけ。ほかは要求（Lua の後に書いた順に適用）で、戻り値は「受け付けた」。
--   範囲は "battle"（省略）か "permanent"（日本語の "戦闘中"・"ずっと" も読む）。戦闘につながっていないときは false。
local SKILL_SCOPES = {battle = "battle", permanent = "permanent", ["戦闘中"] = "battle", ["ずっと"] = "permanent"}
local SKILL_REQUEST_LIMIT = 16
local function skill_scope(scope, fname)
    if scope == nil then return "battle" end
    local name = SKILL_SCOPES[scope]
    if name == nil then error(fname .. " の範囲は \"battle\" か \"permanent\" です", 3) end
    return name
end
local function skill_id(id, fname)
    if type(id) ~= "string" or #id == 0 or #id > 128 then error(fname .. " の技IDは1〜128バイトの文字です", 3) end
    return id
end
local function skill_request(row)
    if #skill_change_requests >= SKILL_REQUEST_LIMIT then
        error("1回の実行で出せる技の要求は" .. SKILL_REQUEST_LIMIT .. "件までです", 3)
    end
    skill_change_requests[#skill_change_requests + 1] = row
end
local function skill_accept(u, spec)
    if read == nil or now == nil then return false end
    return read("skill_accept", u, spec) == true
end
local function held_skills(u)
    if read == nil then return nil end
    local held = read("unit_skills", u, "")
    if type(held) ~= "table" then return nil end
    local passives = {}
    if type(held[2]) == "table" then
        for i, id in ipairs(held[2]) do passives[i] = id end
    end
    local attack = held[1]
    if attack == "" then attack = nil end
    return {attack = attack, passives = passives}
end
function api.unit_skills(u)
    u = unit_number(u)
    return held_skills(u) or {passives = {}}
end
function api.skill_grant(u, id, scope)
    u, id, scope = unit_number(u), skill_id(id, "skill_grant"), skill_scope(scope, "skill_grant")
    if not skill_accept(u, {op = "grant", skill = id, scope = scope}) then return false end
    skill_request({"grant", u, id, scope})
    return true
end
function api.skill_remove(u, id, scope)
    u, id, scope = unit_number(u), skill_id(id, "skill_remove"), skill_scope(scope, "skill_remove")
    if not skill_accept(u, {op = "remove", skill = id, scope = scope}) then return false end
    skill_request({"remove", u, id, scope})
    return true
end
function api.skill_copy(from, to, scope, id)
    from, to, scope = unit_number(from), unit_number(to), skill_scope(scope, "skill_copy")
    if id ~= nil then id = skill_id(id, "skill_copy") end
    local held = held_skills(from)
    if held == nil or now == nil then return false end
    if id == nil then id = held.attack end
    if id == nil then return false end
    local has = held.attack == id
    if not has and type(held.passives) == "table" then
        for _, other in ipairs(held.passives) do
            if other == id then has = true end
        end
    end
    if not has or not skill_accept(to, {op = "grant", skill = id, scope = scope}) then return false end
    skill_request({"grant", to, id, scope})
    return true
end
local TRANSFORM_KEYS = {unit = true, skill = true, scope = true}
function api.transform(u, opts)
    u = unit_number(u)
    if opts == nil then opts = {} end
    if type(opts) ~= "table" then error("transform の2つ目は {unit = ..., skill = ..., scope = ...} です", 2) end
    for key in pairs(opts) do
        if not TRANSFORM_KEYS[key] then error("transform に知らない欄 " .. tostring(key) .. " があります", 2) end
    end
    local base = ""
    if opts.unit ~= nil then
        if type(opts.unit) ~= "string" or #opts.unit == 0 or #opts.unit > 128 then
            error("transform の unit は兵種IDです", 2)
        end
        base = opts.unit
    end
    local keep, attack = 1, ""
    if opts.skill ~= nil then
        if type(opts.skill) ~= "string" or #opts.skill > 128 then error("transform の skill は技ID（\"\" は技なし）です", 2) end
        keep, attack = 0, opts.skill
    end
    local scope = skill_scope(opts.scope, "transform")
    if not skill_accept(u, {op = "transform", unit = base, skill = attack, keep = keep == 1, scope = scope}) then return false end
    skill_request({"transform", u, base, attack, scope, keep})
    return true
end

-- 時限の印（#1468 段階B）。時刻は C++ の刻み（巻き戻しで戻る時計）。要求は Lua の後に書いた順に適用する。
--   戦闘につながっていないとき（now が nil。エディターの下見）は引数だけ確かめ、要求は出さない。
local function timer_label(name)
    if type(name) ~= "string" or #name == 0 or #name > 64 then
        error("印の名前は1〜64バイトの文字で指定してください", 3)
    end
    return name
end
local function request_timer(row)
    if #timer_requests >= TIMER_REQUEST_LIMIT then
        error("一度に出せる印の要求は" .. TIMER_REQUEST_LIMIT .. "件までです", 3)
    end
    if now ~= nil then timer_requests[#timer_requests + 1] = row end
end
function api.timer_set(u, name, at_tick)
    u, name = unit_number(u), timer_label(name)
    if type(at_tick) ~= "number" or at_tick ~= at_tick or at_tick == math_huge or at_tick == -math_huge
            or at_tick % 1 ~= 0 then
        error("印の刻みは整数で指定してください", 2)
    end
    if now ~= nil and (at_tick <= floor_tick or at_tick > now + TIMER_MAX_SECONDS * rate) then
        error("印の刻みは今より後、1時間以内で指定してください", 2)
    end
    request_timer({"set", u, name, at_tick})
end
function api.timer_set_after(u, name, seconds)
    u, name = unit_number(u), timer_label(name)
    if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 or seconds > TIMER_MAX_SECONDS then
        error("印の秒は0より大きく" .. TIMER_MAX_SECONDS .. "以下の数で指定してください", 2)
    end
    local ticks = 1
    if now ~= nil then
        -- 切り上げで刻みに直す（小数の誤差で1刻み延びないよう、ごく小さな端は切り捨てる）。最低1刻み。
        local raw = seconds * rate
        local whole = raw - raw % 1
        if raw - whole > 1e-9 then whole = whole + 1 end
        if whole > ticks then ticks = whole end
        request_timer({"set", u, name, now + ticks})
    else
        -- now==nil は下見（まだ刻みが無い）。値の検査だけなので ticks=1 の仮の印を返す。
        request_timer({"set", u, name, ticks})
    end
end
function api.timer_clear(u, name)
    u, name = unit_number(u), timer_label(name)
    request_timer({"clear", u, name})
end
function api.timer_left(u, name)
    u, name = unit_number(u), timer_label(name)
    if read == nil then return nil end
    return read("timer_left", u, name)
end
function api.timer_now() return now end
function api.timer_unit() if place == "timer" then return timer_info[1] end return nil end
function api.timer_source() if place == "timer" then return timer_info[2] end return nil end
function api.timer_name() if place == "timer" then return timer_info[3] end return nil end

-- 技の封印（#1468 段階D §1.4）。要求は Lua の後に書いた順に適用する（巻き戻しでも消えない）。
local function request_seal(kind, u)
    if #seal_requests >= SEAL_REQUEST_LIMIT then
        error("一度に出せる封印の要求は" .. SEAL_REQUEST_LIMIT .. "件までです", 3)
    end
    seal_requests[#seal_requests + 1] = {kind, u}
end
function api.skill_seal(u) request_seal("seal", unit_number(u)) end
function api.skill_unseal(u) request_seal("unseal", unit_number(u)) end
-- 封じられていれば true（範囲外・戦闘につながっていないときは false）。同じ Lua の中の要求はまだ入らない。
function api.skill_sealed(u)
    u = unit_number(u)
    if read == nil then return false end
    return read("skill_sealed", u, "") == true
end

-- Lua の体力（#1468 段階D §1.5）。固定の量（守り・耐性・高さを無視）。要求は Lua の後に書いた順に適用する。
local function request_hp(kind, u, amount)
    if type(amount) ~= "number" or amount ~= amount or amount < 0 or amount > HP_AMOUNT_MAX then
        error("体力の量は0から" .. HP_AMOUNT_MAX .. "までの数にしてください", 3)
    end
    if #hp_requests >= HP_REQUEST_LIMIT then
        error("一度に出せる体力の要求は" .. HP_REQUEST_LIMIT .. "件までです", 3)
    end
    hp_requests[#hp_requests + 1] = {kind, u, amount}
end
function api.unit_damage(u, amount) request_hp("damage", unit_number(u), amount) end
function api.unit_heal(u, amount) request_hp("heal", unit_number(u), amount) end

-- 置いた物（#3120）。名前は地図で物に付けたイベント用の名前（event_name）。要求は Lua の後に書いた順に適用する。
--   1回の実行で OBJECT_REQUEST_LIMIT 件まで（GDScript の同じ名前の定数と同じ値）。
local OBJECT_REQUEST_LIMIT = 32
local function object_label(name)
    if type(name) ~= "string" or #name == 0 or #name > 64 then
        error("物の名前は1〜64バイトの文字で指定してください", 3)
    end
    return name
end
local function request_object(row)
    if #object_requests >= OBJECT_REQUEST_LIMIT then
        error("一度に出せる物の要求は" .. OBJECT_REQUEST_LIMIT .. "件までです", 3)
    end
    object_requests[#object_requests + 1] = row
end
-- 欄：stopped（止める）・hide_children（子の物を出さない）は true / false、state は状態の名前（"normal" で戻す）。
function api.set_object_state(name, key, value)
    name = object_label(name)
    if key == "stopped" or key == "hide_children" then
        if type(value) ~= "boolean" then error(key .. " は true か false で指定してください", 2) end
    elseif key == "state" then
        if type(value) ~= "string" or #value == 0 or #value > 32 then
            error("状態の名前は1〜32バイトの文字で指定してください", 2)
        end
    else
        error("知らない欄「" .. tostring(key) .. "」です（stopped・hide_children・state のどれか）", 2)
    end
    request_object({"set", name, key, value})
end
function api.break_object(name) request_object({"break", object_label(name)}) end
-- 体力のある物のユニット番号（watch で「倒れた」を見張れる）。無ければ nil。
function api.object_unit(name)
    name = object_label(name)
    if read == nil then return nil end
    return read("object_unit", -1, name)
end
-- 物の今の状態の名前（normal・damaged・burning・broken・burnt・足せる状態）。無ければ nil。
function api.object_state(name)
    name = object_label(name)
    if read == nil then return nil end
    return read("object_state", -1, name)
end

-- 合図（#1539 段階 H1）。要求は Lua の後に書いた順に適用する（巻き戻しでも消えない）。
local HOOK_IDS = {
    fallen = "fallen", kill = "kill", attacked = "attacked", hit = "hit", summoned = "summoned", level_up = "level_up",
    ["倒れた"] = "fallen", ["敵を倒した"] = "kill", ["攻撃を受けた"] = "attacked", ["攻撃を当てた"] = "hit",
    ["召喚した"] = "summoned", ["レベルが上がった"] = "level_up",
    hp_below = "hp_below", status_added = "status_added", status_removed = "status_removed",
    area_enter = "area_enter", area_exit = "area_exit", touch = "touch",
    ["体力が○％を切った"] = "hp_below", ["状態が付いた"] = "status_added", ["状態が外れた"] = "status_removed",
    ["区域に入った"] = "area_enter", ["区域を出た"] = "area_exit", ["触れた"] = "touch",
    cast = "cast", endured = "endured", ["技を使った"] = "cast", ["踏みとどまった"] = "endured",
    event_done = "event_done", ["イベントが終わった"] = "event_done",
}
-- 様子の合図（段階 H2）の条件の欄。watch の4つ目の表に書ける（合図ごとに使えるものだけ）。
local HOOK_PARAMS = {
    hp_below = {percent = true}, status_added = {status = true}, status_removed = {status = true},
    area_enter = {area = true}, area_exit = {area = true},
    touch = {distance = true, to = true, origin = true, same_origin = true, side = true},
    cast = {skill = true},
    event_done = {event = true},
}
local HOOK_PARAM_ORDER = {"percent", "status", "area", "distance", "to", "origin", "same_origin", "side", "skill", "event"}
local function whole(value, low, high)
    return type(value) == "number" and value == value and value % 1 == 0 and value >= low and value <= high
end
local function label_ok(value)
    return type(value) == "string" and #value >= 1 and #value <= 64
end
local function check_params(id, params)
    local allowed = HOOK_PARAMS[id] or {}
    if id == "hp_below" and not whole(params.percent, 1, 99) then
        error("体力の合図には percent（1〜99の整数）が要ります", 3)
    end
    if params.status ~= nil and not label_ok(params.status) then error("status は1〜64バイトの文字で指定してください", 3) end
    if params.event ~= nil and not label_ok(params.event) then error("event は1〜64バイトの文字で指定してください", 3) end
    if params.skill ~= nil and not label_ok(params.skill) then error("skill は1〜64バイトの技の ID で指定してください", 3) end
    if id == "area_enter" or id == "area_exit" then
        if not label_ok(params.area) then error("区域の合図には area（区域の名前）が要ります", 3) end
    end
    if params.distance ~= nil and not (type(params.distance) == "number" and params.distance == params.distance
            and params.distance >= 0 and params.distance <= 20) then
        error("distance は0〜20の数で指定してください", 3)
    end
    if params.to ~= nil and not whole(params.to, 0, 2000000000) then error("to はユニット番号で指定してください", 3) end
    if params.origin ~= nil and not label_ok(params.origin) then error("origin は人材のIDで指定してください", 3) end
    if params.same_origin ~= nil and type(params.same_origin) ~= "boolean" then
        error("same_origin は true か false で指定してください", 3)
    end
    if params.side ~= nil and params.side ~= "ally" and params.side ~= "enemy" and params.side ~= "both" then
        error("side は \"ally\"・\"enemy\"・\"both\" のどれかで指定してください", 3)
    end
    local picks = (params.to ~= nil and 1 or 0) + (params.origin ~= nil and 1 or 0) + (params.same_origin and 1 or 0)
    if picks > 1 then error("触れた相手の指定は to・origin・same_origin のどれか1つまでです", 3) end
    if params.to ~= nil and params.side ~= nil then error("to と side は一緒に指定できません", 3) end
end
local function hook_id(on)
    if type(on) ~= "string" then error("合図は文字で指定してください", 3) end
    local id = HOOK_IDS[on]
    if id == nil then error("知らない合図「" .. on .. "」です", 3) end
    return id
end
local function hook_label(name)
    if type(name) ~= "string" or #name == 0 or #name > 64 then
        error("合図の名前は1〜64バイトの文字で指定してください", 3)
    end
    return name
end
local function unit_list(targets)
    if type(targets) == "number" then return {unit_number(targets)} end
    if type(targets) ~= "table" then error("相手はユニット番号か番号の配列で指定してください", 3) end
    if #targets > WATCH_TARGET_LIMIT then
        error("一度に指定できる相手は" .. WATCH_TARGET_LIMIT .. "件までです", 3)
    end
    local list = {}
    for i = 1, #targets do list[i] = unit_number(targets[i]) end
    return list
end
local function request_watch(row)
    if #watch_requests >= WATCH_REQUEST_LIMIT then
        error("一度に出せる合図の要求は" .. WATCH_REQUEST_LIMIT .. "件までです", 3)
    end
    if now ~= nil then watch_requests[#watch_requests + 1] = row end
end
function api.watch(targets, on, name, options)
    local list = unit_list(targets)
    local id = hook_id(on)
    name = hook_label(name)
    if now ~= nil and not hook_name_set[name] then
        error("この技の合図の一覧に「" .. name .. "」がありません", 2)
    end
    local times, seconds = 1, 0
    local params = {}
    if options ~= nil then
        if type(options) ~= "table" then error("watch の4つ目は表 {times = 1, seconds = 30} で指定してください", 2) end
        for key, value in pairs(options) do
            if key == "times" or key == "回数" then
                times = value
            elseif key == "seconds" or key == "秒数" then
                seconds = value
            elseif HOOK_PARAMS[id] ~= nil and HOOK_PARAMS[id][key] then
                params[key] = value
            else
                error("watch の4つ目の表に知らない欄 " .. tostring(key) .. " があります", 2)
            end
        end
    end
    -- 条件の欄が無い合図（H1 の合図など）は何も調べない（1回の実行の命令数の上限に響かないように）。
    local flat = nil
    if next(params) ~= nil or id == "hp_below" or id == "area_enter" or id == "area_exit" then
        check_params(id, params)
        flat = {}
        for _, key in ipairs(HOOK_PARAM_ORDER) do
            if params[key] ~= nil then
                flat[#flat + 1] = key
                flat[#flat + 1] = params[key]
            end
        end
    end
    if type(times) ~= "number" or times ~= times or times % 1 ~= 0 or times < 0 or times > WATCH_TIMES_MAX then
        error("合図の回数は0〜" .. WATCH_TIMES_MAX .. "の整数で指定してください", 2)
    end
    if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 or seconds > WATCH_SECONDS_MAX then
        error("合図の秒は0〜" .. WATCH_SECONDS_MAX .. "の数で指定してください", 2)
    end
    local accepted = 0
    for i = 1, #list do
        local u = list[i]
        request_watch({"watch", u, id, name, times, seconds, flat})  -- 条件の欄が無いときは6つ組
        if read == nil then
            accepted = accepted + 1
        elseif read("is_alive", u, "") == true then
            accepted = accepted + 1
        end
    end
    return accepted
end
function api.unwatch(targets, name)
    local list = unit_list(targets)
    name = hook_label(name)
    local removed = 0
    for i = 1, #list do
        local u = list[i]
        request_watch({"unwatch", u, name})
        if read ~= nil and hook_skill ~= nil and read("hook_has", u, hook_skill .. "\n" .. name) == true then
            removed = removed + 1
        end
    end
    return removed
end
-- 合図の Lua だけの値（ほかの場所では nil）。
local function hook_value(k)
    return function() if place == "hook" then return hook_info[k] end return nil end
end
api.hook_unit = hook_value(1)
api.hook_on = hook_value(2)
api.hook_other = hook_value(3)
api.hook_amount = hook_value(4)
api.hook_detail = hook_value(5)
function api.hook_name() if place == "hook" then return hook_info[6] or "" end return nil end
api.hook_watcher = hook_value(7)
-- 戦闘のイベントの要求（#1603 §4）。合図の Lua の中だけ。戦闘側が Lua の後に受け付け、戦闘を止めて外へ知らせる。
function api.battle_event(name)
    if place ~= "hook" then error("battle_event は合図の Lua の中だけで使えます", 2) end
    if type(name) ~= "string" or #name == 0 or #name > 64 then
        error("イベントの名前は1〜64バイトの文字で指定してください", 2)
    end
    if event_request ~= nil then error("battle_event は1回の実行で1件までです", 2) end
    if now ~= nil then event_request = name end
end


-- 原作式の技の部品（#1496、仕様 CLASSIC-SKILL.md §4）。部品は中身の見えない表で、中身は shot_data に置く。
-- 欄の値の細かい確かめは戦闘側（classic_skill.gd の部品の検査）が行う。ここでは形だけを見る。
local NEXT_LISTS = {"next", "next2", "next3", "next4", "pair_next", "just_next"}
local NEXT_SET = {}
for _, list_name in ipairs(NEXT_LISTS) do NEXT_SET[list_name] = true end
local shot_data = setmetatable({}, {__mode = "k"})
local shot_methods = {}
local shot_meta = {
    __index = shot_methods,
    __newindex = function() error("部品の欄は shot{...} の中で書いてください", 2) end,
    __metatable = false
}
local function shot_of(p, what)
    local data = type(p) == "table" and shot_data[p] or nil
    if data == nil then error(what .. "は shot{...} か skill_part(...) で作った部品にしてください", 3) end
    return data
end
local function copy_value(key, value)
    local kind = type(value)
    if kind == "number" then
        if value ~= value or value == math_huge or value == -math_huge then
            error("欄 " .. key .. " の数を確かめてください", 4)
        end
        return value
    end
    if kind == "boolean" or kind == "string" then return value end
    if kind == "table" and key == "str" then
        local out = {}
        for k, v in pairs(value) do
            if (k ~= "type" and k ~= "pct") or (type(v) ~= "string" and type(v) ~= "number") then
                error("str は {type = \"attack\", pct = 100} の形にしてください", 4)
            end
            out[k] = v
        end
        return out
    end
    error("欄 " .. key .. " には数・真偽・文字を書いてください", 4)
end
function api.shot(fields)
    if fields ~= nil and type(fields) ~= "table" then error("shot には欄の表 {...} を渡してください", 2) end
    if shot_count >= SHOT_LIMIT then error("1回の実行で作れる部品は" .. SHOT_LIMIT .. "個までです", 2) end
    shot_count = shot_count + 1
    local copy = {}
    for key, value in pairs(fields or {}) do
        if type(key) ~= "string" then error("shot の欄の名前は文字にしてください", 2) end
        if NEXT_SET[key] then error("つなぎは 部品:" .. key .. "{...} で書いてください", 2) end
        copy[key] = copy_value(key, value)
    end
    local p = setmetatable({}, shot_meta)
    shot_data[p] = {fields = copy, links = {}}
    return p
end
function api.skill_part(ref)
    -- 「#」の位置と、指した部品があるかは戦闘側が確かめる（この Lua には文字の関数を置かないため）。
    if type(ref) ~= "string" or #ref < 3 or #ref > 160 then
        error("skill_part には「技ID#部品名」の文字を渡してください", 2)
    end
    local p = setmetatable({}, shot_meta)
    shot_data[p] = {ref = ref}
    return p
end
for list_index, list_name in ipairs(NEXT_LISTS) do
    shot_methods[list_name] = function(self, targets)
        local data = shot_of(self, "つなぎの元")
        if data.ref ~= nil then error("保存された部品（skill_part）にはつなぎを足せません", 2) end
        if type(targets) ~= "table" then error(list_name .. " には部品の表 {...} を渡してください", 2) end
        local list = {}
        for i = 1, #targets do
            shot_of(targets[i], list_name .. " の行き先")
            list[i] = targets[i]
        end
        data.links[list_index] = list
        return self
    end
end
-- 部品の組を、入口から辿った順の番号つきの表に直す（同じ部品は同じ番号。輪も通る）。
local function flatten(root)
    local parts, links, number, order = {}, {}, {}, {root}
    number[root] = 1
    local cursor = 1
    while cursor <= #order do
        local data = shot_data[order[cursor]]
        parts[cursor] = data.fields
        for list_index = 1, #NEXT_LISTS do
            local list = data.links[list_index]
            if list ~= nil and #list > 0 then
                local row = {cursor, list_index}
                for i = 1, #list do
                    local target = list[i]
                    local target_data = shot_data[target]
                    if target_data.ref ~= nil then
                        row[#row + 1] = target_data.ref
                    else
                        if number[target] == nil then
                            if #order >= FIRE_PART_LIMIT then
                                error("1回に撃てる部品の組は" .. FIRE_PART_LIMIT .. "個までです", 3)
                            end
                            order[#order + 1] = target
                            number[target] = #order
                        end
                        row[#row + 1] = number[target]
                    end
                end
                links[#links + 1] = row
            end
        end
        cursor = cursor + 1
    end
    return {parts = parts, links = links}
end
function api.fire(p, options)
    local data = shot_of(p, "fire の部品")
    if place == "rewind" then error("戻る直前の Lua では fire を使えません（巻き戻しで消えるため）", 2) end
    if attacker == nil then error("fire は撃つ人（hit_attacker）のいる Lua で使えます", 2) end
    local at, aim = -1, target
    if options ~= nil then
        if type(options) ~= "table" then error("fire の2つ目は表 {at = 番号, target = 番号} にしてください", 2) end
        for key, value in pairs(options) do
            if key == "at" then
                at = unit_number(value)
            elseif key == "target" then
                aim = unit_number(value)
            else
                error("fire の2つ目の表に知らない欄 " .. tostring(key) .. " があります", 2)
            end
        end
    end
    if #fire_requests >= FIRE_REQUEST_LIMIT then
        error("1回の実行で出せる fire の要求は" .. FIRE_REQUEST_LIMIT .. "件までです", 2)
    end
    local what = data.ref or flatten(p)
    fire_requests[#fire_requests + 1] = {"fire", what, at, aim or -1}
end

local environment = setmetatable({}, {
    __index = api,
    __newindex = function() error("命中時のLuaでは大域変数を変更できません", 2) end,
    __metatable = false
})

function compile_skill_hit(id, source, label)
    local chunk, problem = load(source, "@" .. (label or "命中時のLua"), "t", environment)
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
end

local function status_list()
    local rows = {}
    for i, row in ipairs(status_requests) do rows[i] = {row[1], row[2], row[3], row[4]} end
    return rows
end

local function request_list()
    local rows = {}
    for i, row in ipairs(exp_requests) do
        local values = {}
        for k = 1, 5 do values[k] = row[k] == nil and "" or row[k] end
        rows[i] = values
    end
    return rows
end

local function timer_list()
    local rows = {}
    for i, row in ipairs(timer_requests) do rows[i] = {row[1], row[2], row[3], row[4] == nil and "" or row[4]} end
    return rows
end

local function seal_list()
    local rows = {}
    for i, row in ipairs(seal_requests) do rows[i] = {row[1], row[2]} end
    return rows
end

local function hp_list()
    local rows = {}
    for i, row in ipairs(hp_requests) do rows[i] = {row[1], row[2], row[3]} end
    return rows
end

local function fire_list()
    local rows = {}
    for i, row in ipairs(fire_requests) do rows[i] = {row[1], row[2], row[3], row[4]} end
    return rows
end

local function watch_list()
    local rows = {}
    for i, row in ipairs(watch_requests) do
        if row[1] == "watch" then
            rows[i] = {row[1], row[2], row[3], row[4], row[5], row[6], row[7]}   -- row[7] が nil なら6つ組
        else
            rows[i] = {row[1], row[2], row[3]}
        end
    end
    return rows
end

-- context（省略可）：{place = "hit"/"buff"/"timer"/"rewind", now = C++ の刻み, rate = 1秒の刻み数, floor = 印の下限,
--   timer_unit, timer_source, timer_name, rewind_holder, rewind_caster, rewind_fallen_tick, rewind_to_tick}。
--   省略したときは今までと同じ動き（印の要求は出ない）。
-- 1回の実行の始め：要求の入れ物を空にし、読み取りの係（lookup）と場所（context）を入れる。
--   技の Lua（evaluate_skill_hit）と、拡張（戦闘の AI の台本、load_driver_extension）が共用する。
local function begin_run(hit_damage, battle_tick, hit_attacker, hit_target, lookup, context)
    damage, tick, requested, removing, rewind_holder_req = hit_damage, battle_tick, nil, false, false
    event_request = nil
    shot_count, fire_requests = 0, {}
    summon_calls, summon_total, summon_limit_requests = 0, 0, {}
    skill_change_requests = {}
    object_requests = {}
    seal_requests, hp_requests, watch_requests = {}, {}, {}
    attacker, target, read, exp_requests, status_requests = hit_attacker, hit_target, lookup, {}, {}
    context = type(context) == "table" and context or {}
    place, now, rate = context.place or "hit", context.now, context.rate or 30
    summon_skill_type = context.skill_type
    floor_tick = context.floor or now
    timer_info, timer_requests = {context.timer_unit, context.timer_source, context.timer_name}, {}
    hook_info = {context.hook_unit, context.hook_on, context.hook_other, context.hook_amount, context.hook_detail,
        context.hook_name, context.hook_watcher}
    hook_skill, hook_name_set = context.hook_skill, {}
    if type(context.hook_names) == "table" then
        for _, hook_label_name in pairs(context.hook_names) do hook_name_set[hook_label_name] = true end
    end
    rewind_info = {context.rewind_holder, context.rewind_caster, context.rewind_fallen_tick, context.rewind_to_tick}
end

-- 1回の実行の終わり（正常に終わったときだけ）：集めた要求を戦闘側へ渡す表にする。
local function finish_run()
    local rewind = nil
    if rewind_holder_req ~= false then
        rewind = {save = true}
        if rewind_holder_req ~= attacker then rewind.holder = rewind_holder_req end
    end
    if removing then
        return {effect = "", remove = requested, problem = "", exp = request_list(), status = status_list(), rewind = rewind,
            timers = timer_list(), seals = seal_list(), hp = hp_list(), watches = watch_list(), battle_event = event_request,
            fires = fire_list(), summon_limits = summon_limit_requests, skill_changes = skill_change_requests,
            objects = object_requests}
    end
    return {effect = requested or "", problem = "", exp = request_list(), status = status_list(), rewind = rewind,
        timers = timer_list(), seals = seal_list(), hp = hp_list(), watches = watch_list(), battle_event = event_request,
            fires = fire_list(), summon_limits = summon_limit_requests, skill_changes = skill_change_requests,
            objects = object_requests}
end

function evaluate_skill_hit(id, hit_damage, battle_tick, hit_attacker, hit_target, lookup, context)
    local chunk = scripts[id]
    if not chunk then return {effect = "", problem = "命中時のLuaが登録されていません"} end
    begin_run(hit_damage, battle_tick, hit_attacker, hit_target, lookup, context)
    set_environment(chunk, 1, environment)
    limit(function() error("命中時のLuaの命令数が多すぎます") end, "", 10000)
    local ok, reason = pcall(chunk)
    limit()
    read = nil
    if not ok then return {effect = "", problem = tostring(reason)} end
    return finish_run()
end

-- 拡張の入口（戦闘の AI の台本 battle_ai_script.gd、BATTLE-AI-SCRIPT.md）。拡張の本文 source を読み込み、
--   技の Lua と同じ部品（api）・select_units の形の検査・1回の実行の始めと終わりを渡す。
--   拡張は自分で台本の環境を作る（技の Lua の環境 environment とは別。部品は同じものを使い、作り直さない）。
--   query(名前, 番号, 補足) は実行中の読み取りの係を呼ぶ（実行の外では nil）。stop() は実行の終わりに読み取りの係を外す。
function load_driver_extension(source, name, ...)
    local chunk, problem = load(source, "@" .. name, "t")
    if not chunk then return tostring(problem) end
    local parts = {
        api = api, select_spec = select_spec, begin = begin_run, finish = finish_run, sethook = limit,
        query = function(what, u, extra)
            if read == nil then return nil end
            return read(what, u, extra)
        end,
        stop = function() read = nil end,
    }
    local ok, reason = pcall(chunk, parts, ...)
    if not ok then return tostring(reason) end
    return ""
end
"""

var _vm


# 作者の本文を一度だけ組み立て、以後の命中で関数を呼び直す。label は誤りの文の頭（補助の技は「かけたときのLua」）。
func compile(id: String, source: String, label := "命中時のLua") -> String:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return "Lua 本文の上限は64 KiBです。"
	if _vm == null:
		var problem := _start_vm(["base", "debug"], 4 * 1024 * 1024)
		if not problem.is_empty():
			return problem
	var result = _vm.call_function("compile_skill_hit", [id, source, label])
	return result if result is String else _problem(result)


# Lua の VM を作り、部品（DRIVER）を読み込む。libraries は Lua の標準の部品の名前（技の Lua は base と debug だけ）。
#   debug は命令数の上限をかけるために部品の中だけで使い、作者の環境には出さない。
func _start_vm(libraries: Array, memory: int) -> String:
	if not ClassDB.class_exists("LuaAPI"):
		return "Lua を起動できません。"
	_vm = ClassDB.instantiate("LuaAPI")
	_vm.memory_limit = memory
	_vm.bind_libraries(libraries)
	var loaded = _vm.do_string(DRIVER, [EXP_REQUEST_LIMIT, STATUS_REQUEST_LIMIT, TIMER_REQUEST_LIMIT, TIMER_MAX_SECONDS,
		SEAL_REQUEST_LIMIT, HP_REQUEST_LIMIT, HP_AMOUNT_MAX, WATCH_REQUEST_LIMIT, WATCH_TARGET_LIMIT,
		WATCH_TIMES_MAX, WATCH_SECONDS_MAX, SHOT_LIMIT, FIRE_REQUEST_LIMIT, FIRE_PART_LIMIT,
		ListLib.SOURCE, Callable(ListLib, "sort_order"), PersonQuery.FIND_SOURCE])
	if not _vm.function_exists("compile_skill_hit"):
		_vm = null
		return _problem(loaded)
	return ""


# 拡張（戦闘の AI の台本など）用の VM を作り、拡張の本文 source を部品の上に読み込む（技の Lua の VM とは別に作る）。
#   args は拡張の本文へ渡す値（上限の数など）。拡張は技の Lua と同じ部品を使い、自分の関数を大域に置く。
#   失敗したら誤りの文、うまく行けば ""。
func start_extension(source: String, label: String, args: Array, libraries: Array, memory: int) -> String:
	var problem := _start_vm(libraries, memory)
	if not problem.is_empty():
		return problem
	var result = _vm.call_function("load_driver_extension", [source, label] + args)
	if not result is String:
		_vm = null
		return _problem(result)
	if not String(result).is_empty():
		_vm = null
	return result


# 拡張が大域に置いた関数 name を呼ぶ（start_extension の後だけ）。戻り値は Lua の値を Godot の値に直したもの。
func call_extension(name: String, args: Array) -> Variant:
	if _vm == null or not _vm.function_exists(name):
		return null
	return _vm.call_function(name, args)


# Luaを正常に終え、有効な効果を一つ要求したときだけ、戦闘側に渡す。
#   attacker・target：命中したユニット番号。lookup(名前, 番号, 文字) は読み取りの係（無ければ nil を返す）。
#   戻り値の exp：経験値の要求の一覧 [[種類, 値...], ...]（書いた順）。
#   戻り値の status：状態の要求の一覧 [["apply" か "remove", 番号, 状態ID, 重ね数], ...]（書いた順。無ければ欄なし）。
#   戻り値の rewind：rewind_save() の要求 {"save": true}（受け付けたときだけ。無ければ欄なし）。
#     rewind_save(u) で持ち主が使い手と別の人のときは {"save": true, "holder": u}（#1468 段階C）。
#   context（#1468）：{"place": "hit"/"buff"/"timer"/"rewind", "now": C++ の刻み, "rate": 1秒の刻み数,
#     "floor": 印の下限（省略で now。戻る直前の Lua は戻り先の刻み）, "timer_unit", "timer_source", "timer_name"（印の Lua だけ）,
#     "rewind_holder", "rewind_caster", "rewind_fallen_tick", "rewind_to_tick"（戻る直前の Lua だけ）}。
#     空なら今までと同じ（印の要求は出ない）。
#   戻り値の timers：印の要求 [["set", 番号, 名前, 刻み] か ["clear", 番号, 名前], ...]（書いた順。無ければ欄なし）。
#   戻り値の seals：封印の要求 [["seal" か "unseal", 番号], ...]（#1468 段階D。書いた順。無ければ欄なし）。
#   戻り値の watches：合図の要求 [["watch", 番号, 合図ID, 名前, 回数, 秒, 条件の表] か ["unwatch", 番号, 名前], ...]（#1539。無ければ欄なし）。
#     context に hook_unit・hook_on・hook_other・hook_amount・hook_detail・hook_name・hook_watcher（合図の Lua だけ）、
#     hook_names（この技の合図の名前の一覧）・hook_skill（この技の型 ID）を入れる。
#   戻り値の battle_event：battle_event("名前") の名前（合図の Lua だけ。#1603 H4。無ければ欄なし）。
#   戻り値の fires：撃つ要求 [["fire", 部品の組 か "技ID#部品名", at, target], ...]（#1496。書いた順。無ければ欄なし）。
#     部品の組は {"parts": [欄の辞書, ...], "links": [[部品, 一覧の番号 0〜5, 行き先...], ...]}。部品・行き先の番号は 0 から、
#     行き先の文字は「技ID#部品名」。at・target は番号（無ければ −1）。
#   戻り値の hp：体力の要求 [["damage" か "heal", 番号, 量], ...]（#1468 段階D。書いた順。無ければ欄なし）。
#   戻り値の objects：置いた物の要求 [["set", 名前, 欄, 値] か ["break", 名前], ...]（#3120。書いた順。無ければ欄なし）。
func evaluate(id: String, damage: float, tick: int, effects: Array, attacker := -1, target := -1,
		lookup := Callable(), context := {}) -> Dictionary:
	if _vm == null:
		return {"effect": "", "problem": "命中時のLuaが登録されていません。"}
	var result = _vm.call_function("evaluate_skill_hit", [id, damage, tick,
		attacker if attacker >= 0 else null, target if target >= 0 else null, lookup if lookup.is_valid() else null,
		context if not context.is_empty() else null])
	if not result is Dictionary:
		return {"effect": "", "problem": _problem(result)}
	return tidy(result, effects)


# Lua から戻った要求の表（finish_run の形）を、戦闘側が適用できる形にそろえる（形の崩れた行は捨てる）。
#   effects は状態として要求できる効果の ID の一覧。知らない効果を要求していれば problem にする。
#   技の Lua（evaluate）と拡張（戦闘の AI の台本）が共用する。
static func tidy(result: Dictionary, effects: Array) -> Dictionary:
	# 経験値の要求が無いときは欄を付けない（従来の戻り値と同じ形）。
	var requests := _requests(result.get("exp"))
	result.erase("exp")
	if not requests.is_empty():
		result["exp"] = requests
	var statuses := _status_rows(result.get("status"))
	result.erase("status")
	if not statuses.is_empty():
		result["status"] = statuses
	var rewind: Variant = result.get("rewind")
	result.erase("rewind")
	if rewind is Dictionary and rewind.get("save") == true:
		result["rewind"] = {"save": true}
		var holder: Variant = rewind.get("holder")
		if (holder is int or holder is float) and float(holder) >= 0.0 and float(holder) == floorf(float(holder)):
			result["rewind"]["holder"] = int(holder)
	var timers := _timer_rows(result.get("timers"))
	result.erase("timers")
	if not timers.is_empty():
		result["timers"] = timers
	var seals := _seal_rows(result.get("seals"))
	result.erase("seals")
	if not seals.is_empty():
		result["seals"] = seals
	var hp_rows := _hp_rows(result.get("hp"))
	result.erase("hp")
	if not hp_rows.is_empty():
		result["hp"] = hp_rows
	var watch_rows := _watch_rows(result.get("watches"))
	result.erase("watches")
	if not watch_rows.is_empty():
		result["watches"] = watch_rows
	var fire_rows := _fire_rows(result.get("fires"))
	result.erase("fires")
	if not fire_rows.is_empty():
		result["fires"] = fire_rows
	var limit_rows := _summon_limit_rows(result.get("summon_limits"))
	result.erase("summon_limits")
	if not limit_rows.is_empty():
		result["summon_limits"] = limit_rows
	var skill_rows := _skill_change_rows(result.get("skill_changes"))
	result.erase("skill_changes")
	if not skill_rows.is_empty():
		result["skill_changes"] = skill_rows
	var object_rows := _object_rows(result.get("objects"))
	result.erase("objects")
	if not object_rows.is_empty():
		result["objects"] = object_rows
	var event_name: Variant = result.get("battle_event")
	result.erase("battle_event")
	if event_name is String and not event_name.is_empty():
		result["battle_event"] = event_name
	var effect: String = result.get("remove", result.get("effect", ""))
	if not effect.is_empty() and effect not in effects:
		return {"effect": "", "problem": "続く時間のある効果「%s」が見つかりません。" % effect.left(120)}
	for row: Array in statuses:
		if not row[2] in effects:
			return {"effect": "", "problem": "続く時間のある効果「%s」が見つかりません。" % String(row[2]).left(120)}
	return result


# summon_limit_add の要求を [unit, n, what, skill] の配列に直す（形の崩れた行は捨てる）。
# 技の要求（段階 S5）を ["grant"/"remove", 番号, 技ID, 範囲] か ["transform", 番号, 兵種ID, 技ID, 範囲, 技を保つか] に直す。
static func _skill_change_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Variant in _lua_list(value):
		var items := _lua_list(row)
		if items.size() == 4 and items[0] in ["grant", "remove"] and _whole(items[1]) is int and items[2] is String and items[3] is String:
			rows.append([String(items[0]), int(_whole(items[1])), String(items[2]), String(items[3])])
		elif items.size() == 6 and items[0] == "transform" and _whole(items[1]) is int and items[2] is String and items[3] is String \
				and items[4] is String and _whole(items[5]) is int:
			rows.append(["transform", int(_whole(items[1])), String(items[2]), String(items[3]), String(items[4]), int(_whole(items[5]))])
	return rows


static func _summon_limit_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Variant in _lua_list(value):
		var items := _lua_list(row)
		if items.size() == 4 and _whole(items[0]) is int and _whole(items[1]) is int and items[2] is String and items[3] is String:
			rows.append([int(_whole(items[0])), int(_whole(items[1])), String(items[2]), String(items[3])])
	return rows


# 状態の要求を [種類, 番号, 状態ID, 重ね数] の配列に直す（形の崩れた行は捨てる）。
static func _status_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if row.size() == 4 and row[0] in ["apply", "remove"] and (row[1] is int or row[1] is float) \
				and row[2] is String and (row[3] is int or row[3] is float):
			rows.append([row[0], int(row[1]), row[2], int(row[3])])
	return rows


# 印の要求を ["set", 番号, 名前, 刻み] か ["clear", 番号, 名前] の配列に直す（形の崩れた行は捨てる）。
static func _timer_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if row.size() < 3 or not row[0] is String or not (row[1] is int or row[1] is float) or not row[2] is String:
			continue
		if row[0] == "set" and row.size() == 4 and (row[3] is int or row[3] is float):
			rows.append(["set", int(row[1]), row[2], int(row[3])])
		elif row[0] == "clear" and row.size() == 3:
			rows.append(["clear", int(row[1]), row[2]])
	return rows


# 封印の要求を ["seal" か "unseal", 番号] の配列に直す（形の崩れた行は捨てる）。
static func _seal_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if row.size() == 2 and row[0] in ["seal", "unseal"] and (row[1] is int or row[1] is float):
			rows.append([row[0], int(row[1])])
	return rows


# 体力の要求を ["damage" か "heal", 番号, 量] の配列に直す（形の崩れた行は捨てる）。
static func _hp_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if row.size() == 3 and row[0] in ["damage", "heal"] and (row[1] is int or row[1] is float) \
				and (row[2] is int or row[2] is float):
			rows.append([row[0], int(row[1]), float(row[2])])
	return rows


# 置いた物の要求（#3120）を ["set", 名前, 欄, 値] か ["break", 名前] の配列に直す（形の崩れた行は捨てる）。
static func _object_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if rows.size() >= OBJECT_REQUEST_LIMIT:
			break
		if row.size() == 2 and row[0] == "break" and row[1] is String:
			rows.append(["break", String(row[1])])
		elif row.size() == 4 and row[0] == "set" and row[1] is String and row[2] in ["stopped", "hide_children"] and row[3] is bool:
			rows.append(["set", String(row[1]), String(row[2]), bool(row[3])])
		elif row.size() == 4 and row[0] == "set" and row[1] is String and row[2] == "state" and row[3] is String:
			rows.append(["set", String(row[1]), "state", String(row[3])])
	return rows


# 合図の要求を ["watch", 番号, 合図ID, 名前, 回数, 秒, 条件の表] か ["unwatch", 番号, 名前] の配列に直す（形の崩れた行は捨てる）。
#   条件の表は Lua から [キー, 値, キー, 値, …] の並びで来るので、Dictionary に直す（段階 H2）。
static func _watch_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if (row.size() == 7 or row.size() == 6) and row[0] == "watch" and (row[1] is int or row[1] is float) and row[2] is String \
				and row[3] is String and (row[4] is int or row[4] is float) and (row[5] is int or row[5] is float):
			var params := {}
			var flat: Variant = row[6] if row.size() == 7 else []
			var cells: Array = []
			if flat is Array:
				cells = flat
			elif flat is Dictionary:
				for k in range(1, flat.size() + 1):
					cells.append(flat.get(k, flat.get(float(k))))
			if cells.size() % 2 == 0:
				for i in range(0, cells.size(), 2):
					if cells[i] is String:
						params[cells[i]] = cells[i + 1]
			if params.is_empty():
				rows.append(["watch", int(row[1]), row[2], row[3], int(row[4]), float(row[5])])
			else:
				rows.append(["watch", int(row[1]), row[2], row[3], int(row[4]), float(row[5]), params])
		elif row.size() == 3 and row[0] == "unwatch" and (row[1] is int or row[1] is float) and row[2] is String:
			rows.append(["unwatch", int(row[1]), row[2]])
	return rows


# 撃つ要求を ["fire", 部品の組 か 文字, at, target] の配列に直す（形の崩れた行は捨てる）。
#   Lua の番号（1 から）を 0 からに直す。欄の値は戦闘側が classic_skill.gd の検査で確かめる。
static func _fire_rows(value: Variant) -> Array:
	var rows: Array = []
	for row: Array in _requests(value):
		if row.size() != 4 or row[0] != "fire" or not (row[2] is int or row[2] is float) \
				or not (row[3] is int or row[3] is float):
			continue
		var what: Variant = row[1]
		if what is Dictionary:
			what = _fire_graph(what)
			if what.is_empty():
				continue
		elif not what is String:
			continue
		rows.append(["fire", what, int(row[2]), int(row[3])])
	return rows


static func _fire_graph(graph: Dictionary) -> Dictionary:
	var parts: Array = []
	for fields: Variant in _lua_list(graph.get("parts")):
		if fields is Dictionary:
			var copy := {}
			for key: Variant in fields:
				if not key is String:
					return {}
				var cell: Variant = _whole(fields[key])
				if cell is Dictionary:
					var inner := {}
					for k: Variant in cell:
						inner[k] = _whole(cell[k])
					cell = inner
				copy[key] = cell
			parts.append(copy)
		elif fields is Array and fields.is_empty():
			parts.append({})
		else:
			return {}
	if parts.is_empty():
		return {}
	var links: Array = []
	for link: Variant in _lua_list(graph.get("links")):
		var cells := _lua_list(link)
		if cells.size() < 3 or not (cells[0] is int or cells[0] is float) or not (cells[1] is int or cells[1] is float):
			return {}
		var out: Array = [int(cells[0]) - 1, int(cells[1]) - 1]
		for k in range(2, cells.size()):
			var to: Variant = cells[k]
			if to is int or to is float:
				if int(to) < 1 or int(to) > parts.size():
					return {}
				out.append(int(to) - 1)
			elif to is String:
				out.append(to)
			else:
				return {}
		if out[0] < 0 or out[0] >= parts.size() or out[1] < 0 or out[1] > 5:
			return {}
		links.append(out)
	return {"parts": parts, "links": links}


# Lua の数は小数で届くので、整数の値は整数に直す（保存の技と同じ形にするため）。
static func _whole(value: Variant) -> Variant:
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 1e9:
		return int(value)
	return value


# Lua の配列（Array か、1 から始まる番号の辞書）を配列に直す。
static func _lua_list(value: Variant) -> Array:
	if value is Array:
		return value
	var items: Array = []
	if value is Dictionary:
		for i in range(1, value.size() + 1):
			if not (value.has(i) or value.has(float(i))):
				return []
			items.append(value.get(i, value.get(float(i))))
	return items


func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "命中時のLuaを実行できませんでした。"


# Lua の表（1 から始まる番号の辞書になることもある）を、書いた順の配列に直す。
static func _requests(value: Variant) -> Array:
	var rows: Array = []
	var items: Array = []
	if value is Array:
		items = value
	elif value is Dictionary:
		for i in range(1, value.size() + 1):
			items.append(value.get(i, value.get(float(i))))
	for item: Variant in items:
		var row: Array = []
		var cells: Array = item if item is Array else []
		if item is Dictionary:
			for k in range(1, 8):
				cells.append(item.get(k, item.get(float(k), "")))
		for cell: Variant in cells:
			if not (cell is String and cell.is_empty()):
				row.append(cell)
		if not row.is_empty():
			rows.append(row)
	return rows
