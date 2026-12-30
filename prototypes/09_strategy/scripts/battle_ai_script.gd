# 戦闘の AI の台本の係（#2438 段階1、仕様 docs/codex/tasks/BATTLE-AI-SCRIPT.md）。
#   軍（陣営 0・1）ごとに Lua の台本を1つ持ち、戦闘の間ずっと同じ Lua の状態（ai.memo・ai.every）を持ち続ける。
#   台本は組み込みの作戦（軍の作戦 battle_army_tactics.cpp・部隊の作戦）への「上乗せ」。台本が何もしなければ今までと同じ戦い。
#   台本の入口：on_start(ai)・ai.every(秒, 関数)・on_unit_down(ai, u)・on_arrive(ai, 部隊)・on_move_timeout(ai, 部隊)・on_resume(ai)。
#   台本から使える部品は技の Lua（skill_hit_lua.gd）と同じもの（読み取り・技の付け外し・状態など）を白い一覧で選んで使い、
#   AI だけの部品（部隊の一覧・部隊を動かす・乱数・難易度など）は下の LUA の ai の表に置く。
#   部品を足すとき：技の Lua の部品を使えるようにするなら LUA の SHARED に名前を1つ、AI だけの部品なら methods に関数を1つ
#   （戦闘の値を読むなら、この係の _reader に名前を1つ）足す。
#   battle_sim.gd からは setup・before_step・after_step・checkpoint_state・restore だけを呼ぶ。
extends RefCounted

const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")
const CombatSkill := preload("res://scripts/combat_skill.gd")

const FIELD := "ai_scripts"              # 戦闘データの欄：{"0": {"source": "..."} か {"path": "..."}, "1": ...}
const DIFFICULTY_FIELD := "difficulty"   # 戦闘データの欄：難易度（数。無ければ 0。今は読むだけ）
const ROOT_FIELD := "_ai_script_root"    # 戦闘データの欄：path の相対パスの元のフォルダー（無ければ res://data）
const SOURCE_LIMIT := 65536              # 台本の本文の上限（バイト）
const INSTRUCTION_LIMIT := 200000        # 1回の呼び出し（on_start・every の1回など）の命令数の上限
const MEMORY_LIMIT := 4 * 1024 * 1024    # 軍ごとの Lua の使えるメモリ
const EVERY_LIMIT := 32                  # 動いている ai.every の数の上限（軍ごと）
const EVERY_SECONDS_MAX := 3600
const MOVE_LIMIT := 64                   # 1回の呼び出しで出せる部隊の命令の数
const SAY_LIMIT_NOTE := 8                # ai.say の1回の呼び出しの上限（Lua の SAY_LIMIT と同じ値）
const LOG_LIMIT := 16                    # 1回の呼び出しで出せる ai.log の数
# 途中保存に入れる ai.memo のテープ（下の memo_tape）の長さの上限。文字・数・真偽は1つで2（印と値）、
#   表は1つで2（始めと終わり）と数える。たとえば数だけを入れた配列なら、おおよそ 10000 個まで入る。
const MEMO_TOKEN_LIMIT := 20000
const MOVE_SECONDS_MAX := 3600           # ai.move の持ち時間（秒）に書ける一番大きな値
# ai.move の持ち時間を書かなかったときの見積もり：（隊長から行き先までの直線の距離 ÷ 部隊で一番遅い人の移動の速さ）
#   の MOVE_TIME_FACTOR 倍 ＋ MOVE_TIME_EXTRA 秒。回り道（崖・川・味方をよける）や地形で遅くなる分を3倍で見込み、
#   歩き出す前の隊列の組み直しと、近い行き先で見積もりが短すぎる分を5秒で見込む。超えたら組み込みの作戦に戻す。
const MOVE_TIME_FACTOR := 3.0
const MOVE_TIME_EXTRA := 5.0
const MOVE_SPEED_MIN := 0.1              # 見積もりで使う速さの下限（速さ 0 の部隊でも持ち時間が決まるように）
const PROBLEM_LIMIT := 64                # 覚えておく誤りの文の数
const LOG_KEEP := 200                    # 覚えておく ai.log の行の数
const ORDER_NONE := 0                    # battle_sim の squad_order：0 なし・1 移動・2 攻撃
const ORDER_MOVE := 1

# Lua 側（技の Lua の部品 DRIVER の上に読み込む拡張。skill_hit_lua.gd の load_driver_extension）。
const LUA := r"""
local parts, TEAM, DIFFICULTY, INSTRUCTION_LIMIT, EVERY_LIMIT, EVERY_SECONDS_MAX, MOVE_LIMIT, LOG_LIMIT, MEMO_TOKEN_LIMIT,
    MOVE_SECONDS_MAX = ...
local SAY_LIMIT = 8
local api, select_spec, begin_run, finish_run, query, stop_read, sethook =
    parts.api, parts.select_spec, parts.begin, parts.finish, parts.query, parts.stop, parts.sethook
local type, pairs, ipairs, tostring, error, pcall, load, setmetatable, rawget =
    type, pairs, ipairs, tostring, error, pcall, load, setmetatable, rawget
local math_lib = math
local math_type = math_lib and math_lib.type
local math_huge = 1 / 0

-- 技の Lua の部品のうち、台本から使えるもの（白い一覧。ここに無い名前は台本から見えない）。
--   技を使う人がいないと意味の無いもの（hit_*・rewind_*・timer_*・watch・fire・summon_* など）は入れない。
local SHARED = {
    "ipairs", "pairs", "next", "type", "tostring", "tonumber",
    "battle_tick", "battle_time_left",
    "unit_hp", "unit_max_hp", "unit_side", "unit_person", "unit_type", "unit_origin",
    "unit_alive", "unit_is_leader", "unit_is_building", "unit_is_copy",
    "unit_pos", "unit_distance", "unit_distance_to", "unit_has_status", "unit_stat", "same_side", "level_get",
    "find_persons", "person_get", "person_units",
    "pick_random", "random_int", "take", "filter", "sort_by", "count", "contains", "union", "except",
    "unit_skills", "skill_grant", "skill_remove", "skill_copy", "transform",
    "skill_seal", "skill_unseal", "skill_sealed",
    "status_apply", "status_remove", "unit_damage", "unit_heal",
    "set_object_state", "break_object", "object_unit", "object_state",
}
local ai_api = {}
for _, name in ipairs(SHARED) do
    if api[name] == nil then error("AI の台本の部品 " .. name .. " がありません") end
    ai_api[name] = api[name]
end
-- 数の関数（乱数 math.random は入れない。乱数は ai.rand を使う）。
if math_lib ~= nil then
    local m = {}
    for _, name in ipairs({"floor", "ceil", "abs", "min", "max", "sqrt", "huge", "pi", "sin", "cos", "atan", "fmod",
            "tointeger", "type", "maxinteger", "mininteger"}) do
        m[name] = math_lib[name]
    end
    ai_api.math = m
end

local env, chunk                       -- 台本の大域（作者が関数を置く表）と本文
local memo = {}                        -- ai.memo（戦闘の間ずっと残る。途中保存にも入る）
local timers, timer_seq = {}, 0        -- ai.every の登録 {id, interval（刻み）, next（刻み）, fn, active}（登録順）
local now_tick, rate = 0, 30           -- 物語の時計の刻み・1秒の刻み数
local move_requests, pending_moves, logs = {}, {}, {}
local event_name_request, say_requests = nil, {}   -- ai.battle_event の名前（1回の呼び出しで1件）・ai.say の要求

local function whole_number(value, low, high)
    return type(value) == "number" and value == value and value % 1 == 0 and value >= low and value <= high
end
local function squad_number(s)
    if not whole_number(s, 0, 2147483647) then error("部隊番号は0以上の整数で指定してください", 3) end
    return s
end
local function unit_number(u)
    if not whole_number(u, 0, 2147483647) then error("ユニット番号は0以上の整数で指定してください", 3) end
    return u
end
local function finite(n, what)
    if type(n) ~= "number" or n ~= n or n == math_huge or n == -math_huge then error(what .. "は数で指定してください", 3) end
    return n
end
-- Godot から来た配列（番号の表）を、Lua の新しい配列に写す。
local function copy_list(value)
    local out = {}
    if type(value) == "table" then
        for i = 1, #value do out[i] = value[i] end
    end
    return out
end

local methods = {}
-- ○秒ごとに fn(ai) を呼ぶ（戦闘の秒。最初は登録から○秒後）。戻り値は番号（ai.cancel に渡す）。
function methods.every(seconds, fn)
    if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 or seconds > EVERY_SECONDS_MAX then
        error("ai.every の秒は0より大きく" .. EVERY_SECONDS_MAX .. "以下の数で指定してください", 2)
    end
    if type(fn) ~= "function" then error("ai.every の2つ目には関数を渡してください", 2) end
    local active = 0
    for i = 1, #timers do
        if timers[i].active then active = active + 1 end
    end
    if active >= EVERY_LIMIT or #timers >= EVERY_LIMIT * 8 then
        error("ai.every で登録できるのは" .. EVERY_LIMIT .. "件までです", 2)
    end
    -- 秒を刻みに直す（切り上げ。小数の誤差で1刻み延びないよう、ごく小さな端は切り捨てる。最低1刻み）。
    local raw = seconds * rate
    local ticks = raw - raw % 1
    if raw - ticks > 1e-9 then ticks = ticks + 1 end
    if ticks < 1 then ticks = 1 end
    timer_seq = timer_seq + 1
    timers[#timers + 1] = {id = timer_seq, interval = ticks, next = now_tick + ticks, fn = fn, active = true}
    return timer_seq
end
-- ai.every を止める。止めたら true。
function methods.cancel(id)
    for i = 1, #timers do
        local t = timers[i]
        if t.id == id and t.active then
            t.active = false
            return true
        end
    end
    return false
end
-- 戦闘の乱数で 0〜n−1 の整数を1つ（ai.rand(100) < 30 なら 30%）。
function methods.rand(n)
    if not whole_number(n, 1, 2147483647) then error("ai.rand の n は1以上の整数で指定してください", 2) end
    local value = query("rand_index", 0, n)
    if type(value) ~= "number" then return 0 end
    return value
end
-- 戦闘が始まってからの秒（物語の時計。巻き戻しでも戻らない）。
function methods.seconds() return now_tick / rate end
-- この軍を人が操作しているか（自動で戦う設定なら false）。
function methods.is_player() return query("ai_is_player", 0, "") == true end
-- この軍の部隊・敵の部隊の番号（生きている部隊。建物と召喚物の部隊は入れない。番号の小さい順）。
function methods.squads() return copy_list(query("ai_squads", 0, "own")) end
function methods.enemy_squads() return copy_list(query("ai_squads", 0, "enemy")) end
-- 部隊の今の隊長のユニット番号（全滅した部隊は nil）・隊長以外の生きている兵（部隊の並び順）。
function methods.leader(s) return query("ai_leader", squad_number(s), "") end
function methods.troops(s) return copy_list(query("ai_troops", squad_number(s), "")) end
-- ユニットのいる部隊の番号（倒れた人は nil）。
function methods.squad_of(u) return query("ai_squad_of", unit_number(u), "") end
-- 部隊が台本の移動の命令で動いているか（着くまで true）。
function methods.moving(s)
    s = squad_number(s)
    if pending_moves[s] ~= nil then return pending_moves[s] end
    return query("ai_moving", s, "") == true
end
-- 移動の持ち時間（秒）。書かなければ -1（戦闘側が距離と速さから見積もる）、0 は無制限。
local function move_seconds(limit)
    if limit == nil then return -1 end
    if type(limit) ~= "number" or limit ~= limit or limit < 0 or limit > MOVE_SECONDS_MAX then
        error("ai.move の持ち時間は0以上" .. MOVE_SECONDS_MAX .. "以下の秒で指定してください（0 は無制限）", 3)
    end
    return limit
end
-- move・move_to_unit から末尾で呼ぶ（呼んだ関数の段は消えるので、誤りの段 2 が作者の行になる）。
local function request_move(s, x, y, limit)
    if #move_requests >= MOVE_LIMIT then
        error("1回の呼び出しで出せる部隊の命令は" .. MOVE_LIMIT .. "件までです", 2)
    end
    if query("ai_can_move", s, "") ~= true then return false end
    move_requests[#move_requests + 1] = {"move", s, x, y, limit}
    pending_moves[s] = true
    return true
end
-- 部隊 s を地点 (x, y)（マス）へ動かす。着くまでは台本の命令に従い、着いたら組み込みの作戦に戻る。受け付けたら true。
--   limit（省略可）は持ち時間の秒。過ぎても着かなければ組み込みの作戦に戻して on_move_timeout(ai, s) を呼ぶ。
--   省略すると距離と速さから見積もった時間、0 なら無制限（着くまでずっと台本の命令に従う）。
function methods.move(s, x, y, limit)
    s = squad_number(s)
    x, y = finite(x, "x"), finite(y, "y")
    limit = move_seconds(limit)
    return request_move(s, x, y, limit)
end
-- 部隊 s をユニット u（味方の隊長など）の今いる所へ動かす。u が倒れていれば false。limit は ai.move と同じ。
function methods.move_to_unit(s, u, limit)
    s, u = squad_number(s), unit_number(u)
    limit = move_seconds(limit)
    local x, y = api.unit_pos(u)
    if x == nil then return false end
    return request_move(s, x, y, limit)
end
-- 台本の移動をやめて、すぐ組み込みの作戦に戻す。動かしていなければ false。
function methods.release(s)
    s = squad_number(s)
    if not methods.moving(s) then return false end
    if #move_requests >= MOVE_LIMIT then
        error("1回の呼び出しで出せる部隊の命令は" .. MOVE_LIMIT .. "件までです", 2)
    end
    move_requests[#move_requests + 1] = {"release", s}
    pending_moves[s] = false
    return true
end
-- 確かめ用の文を出す（Godot の出力と戦闘の記録 ai_logs に出る）。
function methods.log(...)
    if #logs >= LOG_LIMIT then return end
    local text = ""
    local values = {...}
    for i = 1, select("#", ...) do
        if i > 1 then text = text .. " " end
        text = text .. tostring(values[i])
    end
    logs[#logs + 1] = text
end

-- この軍が戦闘の攻め手なら true、守り手なら false。攻め手・守り手の区別が無い戦闘（ステージ制など）は nil。
function methods.is_attacker() return query("ai_is_attacker", 0, "") end
-- 戦闘のイベント（会話など）を要求する。名前は1〜64バイトの文字。1回の呼び出しで1件まで。
--   イベントが終わるまで戦闘は止まる（技の Lua の battle_event と同じ）。台本の関数が誤りで終わったら要求は捨てる。
function methods.battle_event(name)
    if type(name) ~= "string" or #name == 0 or #name > 64 then
        error("イベントの名前は1〜64バイトの文字で指定してください", 2)
    end
    if event_name_request ~= nil then error("battle_event は1回の呼び出しで1件までです", 2) end
    event_name_request = name
end
-- ユニット u（話す人）の台詞を画面の下に出す。人の操作の戦闘の画面だけに出る（戦闘は止まらない）。1回の呼び出しで8件まで。
function methods.say(u, text)
    unit_number(u)
    if type(text) ~= "string" or #text == 0 or #text > 200 then
        error("ai.say の文は1〜200バイトの文字で指定してください", 2)
    end
    if #say_requests >= SAY_LIMIT then error("1回の呼び出しで出せる ai.say は" .. SAY_LIMIT .. "件までです", 2) end
    say_requests[#say_requests + 1] = {u, text}
end

-- 台本へ渡す ai。欄は書き換えられない（覚えておく値は ai.memo へ）。ai:every(...) の書き方も受け付ける。
local ai = {}
local wrapped = {}
for name, fn in pairs(methods) do
    wrapped[name] = function(first, ...)
        if first == ai then return fn(...) end
        return fn(first, ...)
    end
end
setmetatable(ai, {
    __index = function(_, key)
        if key == "memo" then return memo end
        if key == "team" then return TEAM end
        if key == "difficulty" then return DIFFICULTY end
        return wrapped[key]
    end,
    __newindex = function() error("ai の欄は書き換えられません（覚えておく値は ai.memo.名前 = 値 と書きます）", 2) end,
    __metatable = false,
})
env = setmetatable({}, {
    __index = function(_, key)
        if key == "ai" then return ai end
        if key == "battle_event" then return wrapped.battle_event end   -- 技の Lua と同じ書き方も使える
        return ai_api[key]
    end,
    __metatable = false,
})
-- select_units：基準は unit（base_unit）・mark・person（台本には技を使う人がいない）。味方・敵はこの軍から見る。
function ai_api.select_units(spec)
    spec = select_spec(spec)
    local result = query("ai_select", 0, spec)
    if type(result) == "string" then error(result, 2) end
    return copy_list(result)
end

-- 次に every が来る刻み（無ければ -1）。
local function next_due()
    local best = -1
    for i = 1, #timers do
        local t = timers[i]
        if t.active and (best < 0 or t.next < best) then best = t.next end
    end
    return best
end

-- 1つの関数を、命令数の上限をかけて動かす。誤りなら {problem = 文}。正常なら要求の表（技の Lua と同じ形 + moves）。
local function run(lookup, context, fn, ...)
    now_tick, rate = context.tick or 0, context.rate or 30
    begin_run(0, now_tick, nil, nil, lookup, {place = "ai", now = context.now, rate = rate})
    move_requests, pending_moves, logs = {}, {}, {}
    event_name_request, say_requests = nil, {}
    local budget = context.start_budget or INSTRUCTION_LIMIT
    sethook(function()
        error("AI の台本の命令数が多すぎます（1回の呼び出しで " .. budget .. " まで）", 2)
    end, "", budget)
    local ok, reason = pcall(fn, ...)
    sethook()
    stop_read()
    if not ok then return {problem = tostring(reason), logs = logs} end
    local result = finish_run()
    result.moves = move_requests
    result.logs = logs
    result.battle_event = event_name_request
    result.says = say_requests
    return result
end

-- 台本の本文を読み込む（まだ動かさない）。構文の誤りは文で返す。
function ai_load(source, label)
    local fn, problem = load(source, "@" .. label, "t", env)
    if not fn then return tostring(problem) end
    chunk = fn
    return ""
end

-- 台本を動かす。kind："main"（本文の一番外側）・"on_start"・"on_resume"・"on_unit_down"（arg＝倒れたユニット）・
--   "on_arrive"（arg＝着いた部隊）・"on_move_timeout"（arg＝持ち時間を過ぎた部隊）・"every"（arg＝every の番号。時刻が来ていれば次の時刻を決めてから呼ぶ）。
--   呼ぶ関数が無いときは {skipped = true}。どれも next_due（次の every の刻み）を付けて返す。
local CALLBACKS = {on_start = true, on_resume = true, on_unit_down = true, on_arrive = true, on_move_timeout = true}
function ai_run(kind, arg, lookup, context)
    context = type(context) == "table" and context or {}
    local result = {skipped = true}
    if kind == "main" then
        if chunk ~= nil then result = run(lookup, context, chunk) end
    elseif kind == "every" then
        for i = 1, #timers do
            local t = timers[i]
            if t.id == arg and t.active and t.next <= (context.tick or 0) then
                -- 次の時刻：止まっていた間の分はまとめて飛ばす（一度に何回も呼ばない）。
                t.next = t.next + t.interval
                if t.next <= context.tick then t.next = context.tick + t.interval end
                result = run(lookup, context, t.fn, ai)
                break
            end
        end
    elseif CALLBACKS[kind] then
        local fn = rawget(env, kind)
        if type(fn) == "function" then
            if arg ~= nil then
                result = run(lookup, context, fn, ai, arg)
            else
                result = run(lookup, context, fn, ai)
            end
        end
    else
        result = {problem = "知らない呼び出し " .. tostring(kind)}
    end
    result.next_due = next_due()
    return result
end

-- 時刻 now が来た every の番号（登録順）。
function ai_due(now)
    local out = {}
    for i = 1, #timers do
        local t = timers[i]
        if t.active and t.next <= now then out[#out + 1] = t.id end
    end
    return out
end

-- 途中保存の形：ai.memo を「印と値」の並び（テープ）にする。印 "T" 表の始め・"E" 表の終わり・
--   "s" 文字・"b" 真偽・"i" 整数・"f" 小数（印の次が値）。表の鍵は文字・数・真偽だけ。関数などは保存しない。
local function memo_tape()
    local tape, problem, seen = {}, nil, {}
    local function saveable(v)
        local kind = type(v)
        if kind == "number" then return v == v and v ~= math_huge and v ~= -math_huge end
        return kind == "string" or kind == "boolean" or kind == "table"
    end
    local function put(v, depth)
        local kind = type(v)
        if #tape > MEMO_TOKEN_LIMIT then
            problem = "ai.memo が大きすぎるので途中保存に入れません"
            return
        end
        if kind == "string" then
            tape[#tape + 1] = "s"; tape[#tape + 1] = v
        elseif kind == "boolean" then
            tape[#tape + 1] = "b"; tape[#tape + 1] = v
        elseif kind == "number" then
            local integer = (math_type ~= nil and math_type(v) == "integer") or (math_type == nil and v % 1 == 0)
            tape[#tape + 1] = integer and "i" or "f"; tape[#tape + 1] = v
        else
            tape[#tape + 1] = "T"
            seen[v] = true
            for k, x in pairs(v) do
                local key_kind = type(k)
                if key_kind ~= "string" and key_kind ~= "boolean" and not (key_kind == "number" and saveable(k)) then
                    problem = "ai.memo の表の鍵（" .. key_kind .. "）は保存されません"
                elseif not saveable(x) then
                    problem = "ai.memo の " .. tostring(k) .. " の値（" .. type(x) .. "）は保存されません"
                elseif type(x) == "table" and (seen[x] or depth >= 16) then
                    problem = "ai.memo の " .. tostring(k) .. " は表の中に同じ表があるか深すぎるので保存されません"
                else
                    put(k, depth)
                    put(x, depth + 1)
                end
            end
            seen[v] = nil
            tape[#tape + 1] = "E"
        end
    end
    put(memo, 0)
    if #tape > MEMO_TOKEN_LIMIT then return false, problem end
    return tape, problem
end

function ai_state()
    local tape, problem = memo_tape()
    local rows = {}
    for i = 1, #timers do
        local t = timers[i]
        rows[i] = {t.id, t.interval, t.next, t.active}
    end
    return {memo = tape, timers = rows, seq = timer_seq, problem = problem or ""}
end

-- 途中保存から戻す。memo は今の ai.memo の表の中身を入れ替える（台本が表を覚えていても同じ表のまま）。
--   timers は番号の同じ every の次の時刻と止めた印を戻す。番号の無い登録（on_start の外で登録したもの）は戻せない。
function ai_restore(tape, rows, seq)
    local problem = ""
    if type(tape) == "table" and #tape > 0 then
        local pos = 1
        local function value(depth)
            if depth > 32 then error("深すぎます") end
            local tag = tape[pos]
            pos = pos + 1
            if tag == "T" then
                local t = {}
                while tape[pos] ~= "E" do
                    if tape[pos] == nil then error("表の終わりがありません") end
                    local k = value(depth + 1)
                    local v = value(depth + 1)
                    if k == nil then error("鍵がありません") end
                    t[k] = v
                end
                pos = pos + 1
                return t
            end
            local v = tape[pos]
            pos = pos + 1
            if tag == "s" and type(v) == "string" then return v end
            if tag == "b" and type(v) == "boolean" then return v end
            if tag == "i" and type(v) == "number" then return v // 1 | 0 end
            if tag == "f" and type(v) == "number" then return v + 0.0 end
            error("値の形が違います")
        end
        local ok, restored = pcall(value, 0)
        if ok and type(restored) == "table" then
            for k in pairs(memo) do memo[k] = nil end
            for k, v in pairs(restored) do memo[k] = v end
        else
            problem = "保存した ai.memo を読めません（" .. tostring(restored) .. "）"
        end
    end
    local lost = 0
    if type(rows) == "table" then
        for i = 1, #rows do
            local row = rows[i]
            local found = false
            if type(row) == "table" then
                for k = 1, #timers do
                    local t = timers[k]
                    if t.id == row[1] then
                        if type(row[2]) == "number" and row[2] >= 1 then t.interval = row[2] end
                        if type(row[3]) == "number" then t.next = row[3] end
                        t.active = row[4] == true
                        found = true
                    end
                end
                if not found and row[4] == true then lost = lost + 1 end
            end
        end
    end
    if type(seq) == "number" and seq > timer_seq then timer_seq = seq end
    return {problem = problem, lost = lost, next_due = next_due()}
end
"""

# battle_sim.gd（循環の参照を避けるため型を書かない）。sim もこの係を持つので、強い参照だと互いに離さず
#   後片付けされない（試験の終わりに「leaked」と出る）。弱い参照（WeakRef）で持ち、読むときに取り出す。
var _sim_ref: WeakRef = null
var sim:
	get:
		return _sim_ref.get_ref() if _sim_ref != null else null
var teams: Dictionary = {}               # 陣営 → {"runner": SkillHitLua, "label": 文字, "next_due": 刻み, "text": 台本の本文}
var moves: Dictionary = {}               # 台本の移動で動いている部隊 → 陣営（着いたら組み込みの作戦に戻す）
var move_deadlines: Dictionary = {}      # 台本の移動の持ち時間：部隊 → この刻み（sim.tick）で時間切れ。−1 は無制限
var moved_ever: Dictionary = {}          # 台本で一度でも動かした部隊 → 陣営（巻き戻しの後の見直しに使う）
var problems: Array[String] = []         # 誤りの文（同じ文は1回だけ）。画面や試験が読む
var logs: Array[String] = []             # ai.log の文（新しいものから LOG_KEEP 行まで）
var difficulty := 0.0
var attack_team := -1                    # 攻め手の陣営（0・1）。攻め手・守り手の区別が無い戦闘は -1（ai.is_attacker が nil）
var started := false
var _resume_pending := false
var _replaying := false                  # 途中保存の読み込みで on_start をやり直している間（要求は捨て、乱数は 0）
var _team := -1                          # いま動かしている台本の陣営（_reader が読む）
var _effects: Array = []
var _last_native_tick := 0


# 戦闘データ stage の ai_scripts を読み、陣営ごとに Lua を用意する（本文はまだ動かさない。構文の誤りはここで知らせる）。
func setup(p_sim, stage: Dictionary) -> void:
	_sim_ref = weakref(p_sim)
	var attacker: Variant = stage.get("_attack_team")
	# JSON 経由だと 1.0 のような小数で来るので、battle_sim と同じく int() にそろえる。
	if (attacker is int or attacker is float) and (int(attacker) == 0 or int(attacker) == 1):
		attack_team = int(attacker)
	var raw: Variant = stage.get(FIELD)
	var level: Variant = stage.get(DIFFICULTY_FIELD, 0)
	if level is int or level is float:
		difficulty = float(level)
	else:
		_problem(-1, "difficulty は数で書いてください（0 として動かします）。")
	if raw == null:
		return
	if not raw is Dictionary:
		_problem(-1, "ai_scripts は {\"0\": {...}, \"1\": {...}} の形で書いてください。")
		return
	_effects = CombatSkill.on_hit_effect_ids(sim.effect_defs)
	var root: Variant = stage.get(ROOT_FIELD, "")
	var selects := false
	for key: Variant in raw:
		var team := _team_key(key)
		if team < 0:
			_problem(-1, "ai_scripts の陣営 %s は 0 か 1 で書いてください。" % str(key))
			continue
		if teams.has(team):
			_problem(team, "陣営 %d の台本が2つあります。" % team)
			continue
		var entry: Variant = raw[key]
		var text := _entry_text(team, entry, String(root) if root is String else "")
		if text.is_empty():
			continue
		var label := _entry_label(team, entry)
		if not _start_runner(team, text, label):
			continue
		selects = selects or text.contains("select_units")
	# select_units の base = "person" は、部隊の先頭に人材の番号が付いていないと誰も選べない。
	#   番号は「技やギミックが select_units を使う戦闘」でだけ付くので、台本が使うならここで後から付ける
	#   （途中保存の読み込みでも同じ setup を通るので、保存の前と後で同じになる）。
	if selects and sim.has_method("_late_target_registry"):
		sim._late_target_registry()


# 陣営 team の Lua を新しく作って台本の本文を読み込み、teams に入れる（本文はまだ動かさない）。
#   setup と、途中保存の読み込み（restore）で使う。新しい Lua なので ai.memo も ai.every の登録も空から始まる。
#   読み込めなければ誤りを知らせて false（その陣営は teams から外れ、組み込みの作戦で戦う）。
func _start_runner(team: int, text: String, label: String) -> bool:
	var runner := SkillHitLua.new()
	var problem := runner.start_extension(LUA, "AI の台本の部品", [team, difficulty, INSTRUCTION_LIMIT, EVERY_LIMIT,
		EVERY_SECONDS_MAX, MOVE_LIMIT, LOG_LIMIT, MEMO_TOKEN_LIMIT, MOVE_SECONDS_MAX], ["base", "debug", "math"], MEMORY_LIMIT)
	if problem.is_empty():
		var loaded: Variant = runner.call_extension("ai_load", [text, label])
		problem = String(loaded) if loaded is String else "台本を読み込めません。"
	if not problem.is_empty():
		teams[team] = {"label": label}
		_problem(team, problem)
		teams.erase(team)
		return false
	teams[team] = {"runner": runner, "label": label, "next_due": -1, "text": text}
	return true


# 台本のある陣営があるか（無ければ戦闘は今までと同じ道を通る）。
func active() -> bool:
	return not teams.is_empty()


# C++ の1刻みの前：始めの1回だけ本文と on_start、途中保存の読み込みの後は on_resume を呼ぶ。
func before_step() -> void:
	if teams.is_empty() or sim.winner != -1:
		return
	if not started:
		started = true
		_last_native_tick = sim.native_tick
		for team: int in _team_order():
			_run(team, "main")
			_run(team, "on_start")
	elif _resume_pending:
		_resume_pending = false
		for team: int in _team_order():
			_run(team, "on_resume")


# C++ の1刻みの後（命中の Lua・合図の後）：移動の着いた部隊・持ち時間の過ぎた部隊を戻す → on_arrive・on_move_timeout
#   → on_unit_down → 時刻の来た every。
#   ev は C++ の出来事（5つ組。種類 1 が倒れた人）。
func after_step(ev: PackedFloat32Array) -> void:
	if teams.is_empty() or not started or sim.winner != -1:
		return
	_check_rewind()
	_check_moves()
	var downs: Array[int] = []
	for k in range(0, ev.size(), 5):
		if int(ev[k]) == 1:
			downs.append(int(ev[k + 1]))
	for unit: int in downs:
		for team: int in _team_order():
			_run(team, "on_unit_down", unit)
	for team: int in _team_order():
		if not teams.has(team):
			continue
		var due: int = teams[team].next_due
		if due < 0 or sim.tick < due:
			continue
		var ids: Variant = (teams[team].runner as SkillHitLua).call_extension("ai_due", [sim.tick])
		for id: Variant in SkillHitLua._lua_list(ids):
			_run(team, "every", int(id))


# 台本の移動で動いている部隊のうち、着いた（命令が「なし」になった）部隊と、持ち時間を過ぎても着かない部隊
#   （崖に囲まれた所など、通れない地点へ向かった部隊）を組み込みの作戦に戻す。着いた部隊は on_arrive、
#   時間切れの部隊は on_move_timeout を呼ぶ（部隊の番号の小さい順）。台本の誤りで部隊が動かなくなるのを防ぐため。
#   全滅した部隊・人の操作に変わった軍の部隊は戻さずに外す。台本の待機（scripted_squad_holds）は台本の方を優先する。
func _check_moves() -> void:
	var done: Array = []
	var keys: Array = moves.keys()
	keys.sort()
	for squad: int in keys:
		var team: int = moves[squad]
		if squad >= sim.squad_n or sim.squad_alive[squad] == 0 or not bool(sim.auto_teams[team]):
			_forget_move(squad)
			continue
		var entry := "on_arrive"
		if sim.squad_order[squad] != ORDER_NONE:
			var deadline: int = move_deadlines.get(squad, -1)
			if deadline < 0 or sim.tick < deadline:
				continue
			entry = "on_move_timeout"
		_forget_move(squad)
		if sim.scripted_squad_holds.has(squad):
			continue
		sim.native.release_squad(squad)
		done.append([team, entry, squad])
	for row: Array in done:
		_run(row[0], row[1], row[2])


# 戦闘中の地図切替（#2722）：C++ は前の地図の行き先（移動の命令）を取り消すので、台本の移動で動いていた部隊は
#   着いたのではない。on_arrive・on_move_timeout は呼ばず、見張りから外して組み込みの作戦に戻す（着いたときと同じ戻し方。
#   人の操作に変わった軍・台本の待機は戻さない）。新しい地図で改めて ai.move した部隊は、ふつうに着いたときに1回だけ on_arrive。
func map_switched() -> void:
	var keys: Array = moves.keys()
	keys.sort()
	for squad: int in keys:
		var team: int = moves[squad]
		_forget_move(squad)
		# 全滅した部隊・人の操作に変わった軍の部隊・台本の待機中の部隊は戻さない（_check_moves と同じ決まり）。
		if squad >= sim.squad_n or sim.squad_alive[squad] == 0 or not bool(sim.auto_teams[team]) \
				or sim.scripted_squad_holds.has(squad):
			continue
		sim.native.release_squad(squad)


# 台本の移動の見張りから部隊を外す（持ち時間も一緒に消す）。
func _forget_move(squad: int) -> void:
	moves.erase(squad)
	move_deadlines.erase(squad)


# 台本の移動の持ち時間の終わりの刻み（sim.tick）。seconds が 0 なら無制限（−1）、負なら見積もる（MOVE_TIME_FACTOR の説明）。
func _move_deadline(squad: int, goal: Vector2, seconds: float) -> int:
	if seconds == 0.0:
		return -1
	if seconds < 0.0:
		var leader: int = sim.squad_leader[squad]
		var distance := 0.0
		if leader >= 0 and leader < sim.n:
			distance = (sim.pos[leader] as Vector2).distance_to(goal)
		seconds = distance / _slowest_speed(squad) * MOVE_TIME_FACTOR + MOVE_TIME_EXTRA
	return sim.tick + int(ceil(minf(seconds, float(MOVE_SECONDS_MAX) * MOVE_TIME_FACTOR) * float(sim.rate())))


# 部隊の生きている人のうち、一番遅い移動の速さ（マス/秒。Lua の unit_stat の move と同じ値）。下限は MOVE_SPEED_MIN。
func _slowest_speed(squad: int) -> float:
	var slowest := -1.0
	if squad < sim.squad_members.size():
		for unit: int in sim.squad_members[squad]:
			if unit < 0 or unit >= sim.n or sim.alive[unit] == 0:
				continue
			var value: Variant = sim._unit_stat(unit, "move")
			if _is_number(value) and (slowest < 0.0 or float(value) < slowest):
				slowest = float(value)
	return maxf(slowest, MOVE_SPEED_MIN)


# 巻き戻し（C++ の刻みが戻った）の後：台本で動かしたことのある部隊が、また移動の途中に戻っていれば見張り直す
#   （見張らないと、着いた後も組み込みの作戦に戻らない）。
func _check_rewind() -> void:
	if sim.native_tick < _last_native_tick:
		var keys: Array = moved_ever.keys()
		keys.sort()
		for squad: int in keys:
			if squad < sim.squad_n and sim.squad_alive[squad] != 0 and sim.squad_order[squad] == ORDER_MOVE:
				moves[squad] = moved_ever[squad]
				# まだ見張っている部隊は、台本が決めた持ち時間（無制限・秒指定）をそのまま使う。
				#   見張りを外した後（着いた・時間切れ）なら、今の場所から見積もり直す（巻き戻しでも戻らない時計 sim.tick で数える）。
				if not move_deadlines.has(squad):
					move_deadlines[squad] = _move_deadline(squad, sim.squad_goal[squad], -1.0)
	_last_native_tick = sim.native_tick


# 台本の関数を1つ動かし、正常に終わったら要求を書いた順に適用する。誤りはその呼び出しの要求を全部捨てて文で知らせる
#   （戦闘は止めない。ai.memo の書き換えと ai.every の登録は Lua の中のことなので残る）。
func _run(team: int, kind: String, arg: Variant = null) -> void:
	if not teams.has(team) or sim.winner != -1:
		return
	var info: Dictionary = teams[team]
	var runner: SkillHitLua = info.runner
	_team = team
	var context := {"tick": sim.tick, "now": sim.native_tick, "rate": sim.rate()}
	# 初回の全軍分類にだけ、大編成の部隊数に応じた有限の枠を設ける。
	if kind == "on_start" and sim.squad_n > 128:
		context["start_budget"] = INSTRUCTION_LIMIT + mini(400000,(sim.squad_n-128)*1024)
	var raw: Variant = runner.call_extension("ai_run", [kind, arg, _reader, context])
	_team = -1
	if not raw is Dictionary:
		_problem(team, "台本を動かせませんでした（Lua のメモリが足りないなど）。")
		return
	var result: Dictionary = raw
	if _is_number(result.get("next_due")):
		info.next_due = int(result.next_due)
	if not _replaying:
		_take_logs(team, result.get("logs"))
	if result.get("skipped") == true:
		return
	var problem: Variant = result.get("problem", "")
	if problem is String and not problem.is_empty():
		_problem(team, problem)
		return
	if _replaying:
		return
	var move_rows: Variant = result.get("moves")
	var says: Variant = result.get("says")
	for key: String in ["moves", "logs", "next_due", "skipped", "says"]:
		result.erase(key)
	var tidy := SkillHitLua.tidy(result, _effects)
	if not String(tidy.get("problem", "")).is_empty():
		_problem(team, String(tidy.problem))
		return
	# 技の Lua と同じ適用の順（状態 → 体力 → 封印 → 技の付け外し）。使い手はいないので -1。
	sim._apply_lua_result(tidy, -1, -1, -1, [])
	_apply_moves(team, move_rows)
	_request_event(team, tidy.get("battle_event"))
	_show_says(says)


# ai.battle_event の要求を戦闘のイベントの列へ入れる（技の Lua と同じ。戦闘が止まり、外へ知らせる）。
#   途中保存の形を変えないため、要求の「ユニット・技」はこの軍の最初の部隊の隊長とその兵種で代用する
#   （イベントが終わった合図 event_done もこの隊長に届く）。隊長がいなければ要求は捨てる。
func _request_event(team: int, name: Variant) -> void:
	if not name is String or String(name).is_empty():
		return
	var speaker := -1
	for squad: int in _squads(team, true):
		var leader: int = sim.squad_leader[squad]
		if leader >= 0 and leader < sim.n and sim.alive[leader] != 0:
			speaker = leader
			break
	if speaker < 0 or sim.utype[speaker] < 0 or sim.utype[speaker] >= sim.type_ids.size():
		_problem(team, "battle_event「%s」を出せる隊長がいません。" % String(name).left(64))
		return
	sim._battle_event_new.append({"name": name, "unit": speaker, "watcher": speaker, "skill": sim.type_ids[sim.utype[speaker]],
		"origin": sim.origin_of(speaker), "tick": sim.tick})
	sim._commit_battle_events()


# ai.say の台詞を表示側への知らせ（view_events）に積む。表示側が台詞を読む設定（play_classic_sounds）のときだけ。
func _show_says(rows: Variant) -> void:
	if not sim.play_classic_sounds:
		return
	var count := 0
	for raw: Variant in SkillHitLua._lua_list(rows):
		var row := SkillHitLua._lua_list(raw)
		if row.size() != 2 or not _is_number(row[0]) or count >= SAY_LIMIT_NOTE:
			continue
		var unit: int = int(row[0])
		if unit < 0 or unit >= sim.n or sim.alive[unit] == 0:
			continue
		# 既存の台詞と同じ _line_for を通す（顔絵・表示の長さ btl_msgtime が付く）。
		sim.view_events.append(sim._line_for(String(row[1]), unit))
		count += 1


# 部隊の命令の要求を書いた順に出す。受け付けた後に動かせなくなった部隊は黙って捨てる。
func _apply_moves(team: int, rows: Variant) -> void:
	for row: Variant in SkillHitLua._lua_list(rows):
		var cells := SkillHitLua._lua_list(row)
		if cells.size() < 2 or not cells[1] is float and not cells[1] is int:
			continue
		var squad := int(cells[1])
		if cells[0] == "move" and cells.size() == 5:
			if not _can_move(team, squad):
				continue
			var goal := Vector2(float(cells[2]), float(cells[3]))
			# 軍の作戦・部隊の作戦は、人や台本の命令（manual）を受けた部隊を動かさない（army_tactics_drive）。
			#   C++ の order_move は軍の作戦の進み方（自分の枠へ歩く道）も捨てる。攻城の作戦もこの部隊を考えない。
			sim.native.order_move(squad, goal)
			sim.siege.plans.erase(squad)
			moves[squad] = team
			moved_ever[squad] = team
			# 持ち時間（cells[4]：秒、−1 は見積もり、0 は無制限）。
			move_deadlines[squad] = _move_deadline(squad, goal, float(cells[4]) if _is_number(cells[4]) else -1.0)
		elif cells[0] == "release" and moves.has(squad):
			_forget_move(squad)
			sim.native.release_squad(squad)


# 台本の読み取りの係。AI だけの名前はここで答え、ほかは技の Lua の読み取り（battle_sim の _hit_lua_read）に渡す。
func _reader(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
	var name := String(what)
	if name == "rand_index" and _replaying:
		return 0   # やり直しの間は戦闘の乱数を進めない
	if not name.begins_with("ai_"):
		return sim._hit_lua_read(what, unit_value, extra)
	var number := int(unit_value) if _is_number(unit_value) else -1
	match name:
		"ai_is_player":
			return _team >= 0 and not bool(sim.auto_teams[_team])
		"ai_is_attacker":
			return null if attack_team < 0 or _team < 0 else _team == attack_team
		"ai_squads":
			return _squads(_team, String(extra) == "own")
		"ai_leader":
			if number < 0 or number >= sim.squad_n or sim.squad_alive[number] == 0:
				return null
			var leader: int = sim.squad_leader[number]
			return leader if leader >= 0 and leader < sim.n and sim.alive[leader] != 0 else null
		"ai_troops":
			var out: Array = []
			if number >= 0 and number < sim.squad_n and number < sim.squad_members.size() and sim.squad_alive[number] != 0:
				for unit: int in sim.squad_members[number]:
					if unit != sim.squad_leader[number] and unit < sim.n and sim.alive[unit] != 0:
						out.append(unit)
			return out
		"ai_squad_of":
			if number < 0 or number >= sim.n or number >= sim.squad_of.size() or sim.alive[number] == 0:
				return null
			return sim.squad_of[number]
		"ai_moving":
			return moves.has(number)
		"ai_can_move":
			return _can_move(_team, number)
		"ai_select":
			return _select(extra)
	return null


# 陣営 team の軍（own）か、その敵の生きている部隊。建物・召喚物の部隊と、陣営 0・1 でない部隊は入れない。
func _squads(team: int, own: bool) -> Array:
	var out: Array = []
	var fixed: PackedByteArray = sim.native.get_fixed_units() if sim.native.has_method("get_fixed_units") else PackedByteArray()
	for squad in sim.squad_n:
		var side: int = sim.squad_team[squad]
		if sim.squad_alive[squad] == 0 or side < 0 or side > 1 or (side == team) != own:
			continue
		var leader: int = sim.squad_leader[squad]
		if leader < 0 or leader >= sim.n or sim.alive[leader] == 0:
			continue
		if (leader < fixed.size() and fixed[leader] != 0) or (leader < sim.summon_sources.size() and sim.summon_sources[leader] >= 0):
			continue
		out.append(squad)
	return out


# 台本が動かしてよい部隊か：この軍の生きている部隊で、CPU が動かす軍（自動で戦う）であり、建物・召喚物・台本の待機・
#   付いて行く（イベントの追従）の部隊でないこと。
func _can_move(team: int, squad: int) -> bool:
	if team < 0 or team > 1 or squad < 0 or squad >= sim.squad_n or sim.squad_alive[squad] == 0:
		return false
	if sim.squad_team[squad] != team or not bool(sim.auto_teams[team]) or sim.scripted_squad_holds.has(squad):
		return false
	# 対象の隊長だけ検査する。各部隊の移動可否を調べるたびに全軍を列挙しない。
	var leader: int = sim.squad_leader[squad]
	if leader < 0 or leader >= sim.n or sim.alive[leader] == 0:
		return false
	var fixed: PackedByteArray = sim.native.get_fixed_units() if sim.native.has_method("get_fixed_units") else PackedByteArray()
	if (leader < fixed.size() and fixed[leader] != 0) or (leader < sim.summon_sources.size() and sim.summon_sources[leader] >= 0):
		return false
	if sim.native.has_method("get_following_squads") and Array(sim.native.get_following_squads()).has(squad):
		return false
	return true


# select_units{...}：ギミックの開始条件と同じ決まり（base は unit・mark・person）で、mark・person の味方・敵はこの軍から見る。
#   pick = "random" は戦闘の乱数で選んでよい。途中保存の読み込みのやり直しの間は戦闘の乱数を進めないよう、
#   pick を "nearest"（近い順。乱数を使わない）に替えて返す（ai.rand が 0 を返すのと同じ考え。やり直しの要求は捨てるので結果は残らない）。
func _select(raw: Variant) -> Variant:
	if not raw is Dictionary:
		return "select_units には表 {...} を渡してください。"
	var target: Dictionary = (raw as Dictionary).duplicate()
	var base: Variant = target.get("base")
	if not base in ["unit", "mark", "person"]:
		return "AI の台本の select_units には base（\"unit\"・\"mark\"・\"person\" のどれか）を書いてください（台本には技を使う人がいません）。"
	if base != "unit":
		target["team"] = _team
	if _replaying and target.get("pick") == "random":
		target["pick"] = "nearest"
	return sim._gimmick_select_units(target, true)


# 途中保存に入れる表（台本が無ければ空）。版は上げない（#1482 の保存の方針：欄を足すだけ）。
#   {"started": 真偽, "moves": [[部隊, 陣営, 持ち時間の終わりの刻み（−1 は無制限）], ...],
#    "teams": {陣営: {"memo": テープ, "timers": [[番号, 間隔, 次, 動く], ...], "seq": 番号}}}
func checkpoint_state() -> Dictionary:
	if teams.is_empty():
		return {}
	var out := {"started": started, "moves": [], "teams": {}}
	var keys: Array = moves.keys()
	keys.sort()
	for squad: int in keys:
		(out.moves as Array).append([squad, int(moves[squad]), int(move_deadlines.get(squad, -1))])
	for team: int in _team_order():
		var raw: Variant = (teams[team].runner as SkillHitLua).call_extension("ai_state", [])
		if not raw is Dictionary:
			continue
		var problem: Variant = raw.get("problem", "")
		if problem is String and not problem.is_empty():
			_problem(team, "途中保存：" + problem)
		var timers: Array = []
		for row: Variant in SkillHitLua._lua_list(raw.get("timers")):
			var cells := SkillHitLua._lua_list(row)
			if cells.size() == 4:
				timers.append([int(cells[0]), int(cells[1]), int(cells[2]), cells[3] == true])
		var memo: Variant = raw.get("memo")
		out.teams[team] = {"memo": SkillHitLua._lua_list(memo) if memo is Array or memo is Dictionary else [],
			"timers": timers, "seq": int(raw.get("seq", 0))}
	return out


# 途中保存を読んだ後。陣営ごとの Lua を setup と同じ手順で新しく作り直し（ai.memo・ai.every の登録を空にする）、
#   台本の本文と on_start を「要求を出さずに」やり直して ai.every の登録と関数を作り直し、
#   保存した ai.memo・every の次の時刻・移動中の部隊を戻す。次の刻みの前に on_resume(ai) があれば呼ぶ。
#   作り直すのは、すでに動いた戦闘に重ねて読み込んだとき、前の ai.every が残って二重に呼ばれないようにするため。
#   保存が開戦前（on_start の前）なら、作り直すだけで動かさない（次の刻みで普通に始まる）。
func restore(state: Variant) -> void:
	if teams.is_empty():
		return
	var saved: Dictionary = state if state is Dictionary else {}
	for team: int in _team_order():
		var info: Dictionary = teams[team]
		_start_runner(team, String(info.get("text", "")), String(info.get("label", "")))
	moves.clear()
	move_deadlines.clear()
	moved_ever.clear()
	_resume_pending = false
	_last_native_tick = sim.native_tick
	if teams.is_empty() or not bool(saved.get("started", sim.tick > 0)):
		started = false
		return
	started = true
	_resume_pending = true
	_replaying = true
	for team: int in _team_order():
		_run(team, "main")
		_run(team, "on_start")
	_replaying = false
	var rows: Variant = saved.get("teams", {})
	for team: int in _team_order():
		var row: Variant = rows.get(team) if rows is Dictionary else null
		if not row is Dictionary or not teams.has(team):
			continue
		var back: Variant = (teams[team].runner as SkillHitLua).call_extension("ai_restore",
			[row.get("memo", []), row.get("timers", []), row.get("seq", 0)])
		if not back is Dictionary:
			continue
		if back.get("problem") is String and not String(back.problem).is_empty():
			_problem(team, String(back.problem))
		if _is_number(back.get("lost")) and int(back.lost) > 0:
			_problem(team, "途中から再開したので、on_start の外で登録した ai.every（%d 件）は戻せません（on_resume で登録し直せます）。" % int(back.lost))
		if _is_number(back.get("next_due")):
			teams[team].next_due = int(back.next_due)
	for move: Variant in saved.get("moves", []):
		# 持ち時間の欄（3つ目）が無い古い保存は、今の場所から見積もり直す。
		if move is Array and move.size() in [2, 3] and _is_number(move[0]) and _is_number(move[1]):
			var squad := int(move[0])
			var team := int(move[1])
			if teams.has(team) and squad >= 0 and squad < sim.squad_n and sim.squad_alive[squad] != 0:
				moves[squad] = team
				moved_ever[squad] = team
				if move.size() == 3 and _is_number(move[2]):
					move_deadlines[squad] = int(move[2])
				else:
					move_deadlines[squad] = _move_deadline(squad, sim.squad_goal[squad], -1.0)


# ---- 小さな部品 ----

# 台本を動かす陣営の順（番号の小さい順）。
func _team_order() -> Array:
	var keys: Array = teams.keys()
	keys.sort()
	return keys


# ai_scripts の鍵（"0"・"1"・0・1）を陣営の番号に。読めなければ −1。
static func _team_key(key: Variant) -> int:
	if key is String and key in ["0", "1"]:
		return int(key)
	if (key is int or key is float) and float(key) in [0.0, 1.0]:
		return int(key)
	return -1


# 台本の本文：source（文字）か path（ファイル）。読めなければ誤りを知らせて ""。
func _entry_text(team: int, entry: Variant, root: String) -> String:
	if not entry is Dictionary:
		_problem(team, "陣営 %d の台本は {\"source\": \"...\"} か {\"path\": \"...\"} の形で書いてください。" % team)
		return ""
	var source: Variant = entry.get("source")
	var path: Variant = entry.get("path")
	if source is String and path is String:
		_problem(team, "陣営 %d の台本は source と path のどちらか1つにしてください。" % team)
		return ""
	if source is String:
		if source.to_utf8_buffer().size() > SOURCE_LIMIT:
			_problem(team, "台本の本文の上限は64 KiBです。")
			return ""
		if source.strip_edges().is_empty():
			_problem(team, "台本の本文が空です。")
			return ""
		return source
	if path is String and not path.is_empty():
		var read := read_script_file(path, root)
		if not String(read.problem).is_empty():
			_problem(team, "%s（%s）" % [read.problem, path])
			return ""
		return read.text
	_problem(team, "陣営 %d の台本に source か path を書いてください。" % team)
	return ""


# 誤りの文・ai.log の頭に付ける名前：label、無ければ path のファイル名、無ければ「軍0の台本」。
static func _entry_label(team: int, entry: Variant) -> String:
	if entry is Dictionary:
		var label: Variant = entry.get("label")
		if label is String and not label.strip_edges().is_empty():
			return label.strip_edges().left(64)
		var path: Variant = entry.get("path")
		if path is String and not path.is_empty():
			return path.get_file().left(64)
	return "軍%dの台本" % team


# 台本のファイルを読む。path は res://・user://・絶対パス（作品フォルダーが外にあるとき）か、root からの相対パス
#   （root が空なら res://data）。拡張子は .lua、64 KiB まで、UTF-8 の文字だけ（頭の BOM は外す）。
#   戻り値 {"text": 本文, "problem": 誤りの文（無ければ ""）}。
static func read_script_file(path: String, root: String) -> Dictionary:
	var full := path
	if not (path.begins_with("res://") or path.begins_with("user://") or path.is_absolute_path()):
		if path.contains("..") or path.contains("\\") or path.contains(":"):
			return {"text": "", "problem": "台本の相対パスに .. や \\ や : は使えません"}
		full = (root if not root.is_empty() else "res://data").path_join(path)
	if full.get_extension().to_lower() != "lua":
		return {"text": "", "problem": "台本のファイルは .lua にしてください"}
	var file := FileAccess.open(full, FileAccess.READ)
	if file == null:
		return {"text": "", "problem": "台本のファイルを読めません"}
	var size := file.get_length()
	if size > SOURCE_LIMIT:
		return {"text": "", "problem": "台本の本文の上限は64 KiBです"}
	var bytes := file.get_buffer(size)
	if bytes.size() != size or bytes.has(0):
		return {"text": "", "problem": "台本は UTF-8 のテキストにしてください"}
	if bytes.size() >= 3 and bytes[0] == 0xef and bytes[1] == 0xbb and bytes[2] == 0xbf:
		bytes = bytes.slice(3)
	var text := bytes.get_string_from_utf8()
	if text.to_utf8_buffer() != bytes:
		return {"text": "", "problem": "台本は UTF-8 のテキストにしてください"}
	if text.strip_edges().is_empty():
		return {"text": "", "problem": "台本の本文が空です"}
	return {"text": text, "problem": ""}


# 誤りの文を1回だけ知らせる（Godot の警告と problems）。戦闘は止めない。
func _problem(team: int, message: String) -> void:
	var label := "AI の台本"
	if teams.has(team):
		label = "AI の台本（%s）" % String(teams[team].get("label", ""))
	var text := "%s: %s" % [label, message.left(400)]
	if problems.has(text):
		return
	if problems.size() < PROBLEM_LIMIT:
		problems.append(text)
	push_warning(text)


# ai.log の文を覚えて出力する。
func _take_logs(team: int, rows: Variant) -> void:
	for row: Variant in SkillHitLua._lua_list(rows):
		var text := "[%s %.1f秒] %s" % [String(teams[team].label), float(sim.tick) / float(sim.rate()), String(row).left(400)]
		logs.append(text)
		print(text)
	while logs.size() > LOG_KEEP:
		logs.pop_front()


# 数（整数か小数）か。
static func _is_number(value: Variant) -> bool:
	return value is int or value is float
