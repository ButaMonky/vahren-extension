# 「スクリプト制御」（AviUtl2 のアニメーション効果）。物に付けた Lua の文を、その時刻の物の値（obj）で動かし、
# 文が変えた obj の値（ox・oy・oz・rx・ry・rz・zoom・alpha・aspect・cx・cy・cz）を物の値に重ねる。
# AviUtl2 の obj のうち、物の値と時刻（x・y・z・time・frame など）と、読む・計算する関数
# （obj.rand・rand1・getvalue・getinfo・getoption・getpoint・interpolation、RGB・HSV・OR・AND・XOR・SHIFT・rotation、
#  print・global、LuaJIT 向けの bit・math.pow・table.getn）と obj.effect・obj.draw を用意する（#2673 段階1）。
# 文の頭の --track@ などの頭書きは、既定値だけを Lua の変数に入れる（つまみにするのは段階5）。
# obj.effect（フィルタ効果を掛ける）と obj.draw（物の写しを描く）は、物のフィルタ効果の並びに段を足す。
# どの種類の物も同じ物の出力（cutscene_canvas.gd）でその並びを通すので、画像・テキスト・背景などすべてに効く（#2443）。
# ほかの絵を描き替える命令（obj.load・obj.drawpoly・画素の読み書きなど）はまだ何もしない。
# 文の誤りや命令の数の上限で止まったときは、何も変えない。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const Fields := preload("cutscene_filter_fields.gd")

const SOURCE_LIMIT := 65536
# 1回の文で obj.effect と obj.draw を呼べる回数の上限（重くなりすぎないように）。
const EFFECT_LIMIT := 16
const DRAW_LIMIT := 256
# obj.draw の写しを描く段の名前（メニューには出ない内部の名前。描くのは cutscene_object_filter_chain.gd）。
const DRAW_TITLE := "スクリプト制御(写し)"
const SCREEN := Vector2(1920.0, 1080.0)
const FPS := 60.0

const DRIVER := r"""
local limit = debug.sethook
local set_environment = debug.setupvalue
local cpu_clock = os.clock
local scripts = {}
local floor = math.floor
local huge = math.huge

local function noop() end

-- ---- 実行ごとに入れ替わる状態（RGB の時間の割合や print の行に使う） ----
local state = {time = 0, totaltime = 0}
local logs = {}

-- ---- 数の道具 ----
local function number_of(x, fallback)
    x = tonumber(x)
    if x == nil or x ~= x then return fallback or 0 end
    return x
end

local function clamp(x, low, high)
    x = number_of(x, low)
    if x < low then return low end
    if x > high then return high end
    return x
end

-- ---- 32ビットの整数の道具（OR・AND・XOR・SHIFT と bit ライブラリが使う） ----
-- 0 から 4294967295 の整数にそろえる。
local function unsigned32(x)
    x = number_of(x)
    if x == huge or x == -huge then return 0 end
    return floor(x % 4294967296)
end

-- 符号つき（-2147483648 から 2147483647）にそろえる。
local function signed32(u)
    if u >= 2147483648 then return u - 4294967296 end
    return u
end

local function bit_and(...)
    local r = 0xffffffff
    for i = 1, select("#", ...) do r = r & unsigned32((select(i, ...))) end
    return signed32(r)
end

local function bit_or(...)
    local r = 0
    for i = 1, select("#", ...) do r = r | unsigned32((select(i, ...))) end
    return signed32(r)
end

local function bit_xor(...)
    local r = 0
    for i = 1, select("#", ...) do r = r ~ unsigned32((select(i, ...))) end
    return signed32(r)
end

local function bit_not(x) return signed32((~unsigned32(x)) & 0xffffffff) end
local function bit_left(x, n) return signed32((unsigned32(x) << (floor(number_of(n)) & 31)) & 0xffffffff) end
local function bit_right(x, n) return signed32(unsigned32(x) >> (floor(number_of(n)) & 31)) end
-- 算術シフト：符号を保ったまま右へ送る（負の数は負のまま）。
local function bit_arith(x, n) return signed32(unsigned32(x)) // (1 << (floor(number_of(n)) & 31)) end

local bit = {band = bit_and, bor = bit_or, bxor = bit_xor, bnot = bit_not, lshift = bit_left,
    rshift = bit_right, arshift = bit_arith, tobit = function(x) return signed32(unsigned32(x)) end}

-- SHIFT(a, n)：n が正なら左、負なら右（算術）へ n ビット送る。
local function SHIFT(a, n)
    n = floor(number_of(n))
    if n >= 0 then
        if n >= 32 then return 0 end
        return bit_left(a, n)
    end
    n = -n
    if n >= 32 then return signed32(unsigned32(a)) < 0 and -1 or 0 end
    return bit_arith(a, n)
end

-- ---- 色の道具 ----
local function progress()
    if state.totaltime > 0 then return clamp(state.time / state.totaltime, 0, 1) end
    return 0
end

local function channel(x) return floor(clamp(x, 0, 255) + 0.5) end

local function pack_color(r, g, b) return (channel(r) << 16) | (channel(g) << 8) | channel(b) end

local function unpack_color(c)
    c = floor(number_of(c)) & 0xffffff
    return (c >> 16) & 255, (c >> 8) & 255, c & 255
end

-- 色相 0〜360・彩度 0〜100・明度 0〜100 から、赤緑青（0〜255）を出す。
local function hsv_to_rgb(h, s, v)
    h = (number_of(h) % 360) / 60
    s = clamp(s, 0, 100) / 100
    v = clamp(v, 0, 100) / 100
    local i = floor(h)
    local f = h - i
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    local r, g, b
    i = i % 6
    if i == 0 then r, g, b = v, t, p
    elseif i == 1 then r, g, b = q, v, p
    elseif i == 2 then r, g, b = p, v, t
    elseif i == 3 then r, g, b = p, q, v
    elseif i == 4 then r, g, b = t, p, v
    else r, g, b = v, p, q end
    return r * 255, g * 255, b * 255
end

local function rgb_to_hsv(r, g, b)
    r, g, b = clamp(r, 0, 255) / 255, clamp(g, 0, 255) / 255, clamp(b, 0, 255) / 255
    local top, bottom = math.max(r, g, b), math.min(r, g, b)
    local d = top - bottom
    local h = 0
    if d > 0 then
        if top == r then h = ((g - b) / d) % 6
        elseif top == g then h = (b - r) / d + 2
        else h = (r - g) / d + 4 end
        h = h * 60
    end
    local s = top > 0 and d / top or 0
    return h, s * 100, top * 100
end

-- RGB(r,g,b)＝色の整数、RGB(色)＝r,g,b、RGB(r1,g1,b1,r2,g2,b2)＝物の時間の割合で混ぜた色。
local function RGB(...)
    local n = select("#", ...)
    local a, b, c, d, e, f = ...
    if n == 1 then return unpack_color(a) end
    if n >= 6 then
        local t = progress()
        return pack_color(number_of(a) + (number_of(d) - number_of(a)) * t,
            number_of(b) + (number_of(e) - number_of(b)) * t, number_of(c) + (number_of(f) - number_of(c)) * t)
    end
    if n >= 3 then return pack_color(a, b, c) end
    return nil
end

-- HSV も RGB と同じ3つの形。
local function HSV(...)
    local n = select("#", ...)
    local a, b, c, d, e, f = ...
    if n == 1 then return rgb_to_hsv(unpack_color(a)) end
    if n >= 6 then
        local t = progress()
        return pack_color(hsv_to_rgb(number_of(a) + (number_of(d) - number_of(a)) * t,
            number_of(b) + (number_of(e) - number_of(b)) * t, number_of(c) + (number_of(f) - number_of(c)) * t))
    end
    if n >= 3 then return pack_color(hsv_to_rgb(a, b, c)) end
    return nil
end

-- rotation(x0,y0,…,x3,y3, 拡大, 角度)：4つの点を原点中心に拡大して回し、8つの数を返す。角度は度。
local function rotation(...)
    local v = {...}
    local scale, angle = number_of(v[9], 1), math.rad(number_of(v[10]))
    local cs, sn = math.cos(angle), math.sin(angle)
    local out = {}
    for i = 0, 3 do
        local x, y = number_of(v[i * 2 + 1]), number_of(v[i * 2 + 2])
        out[#out + 1] = (x * cs - y * sn) * scale
        out[#out + 1] = (x * sn + y * cs) * scale
    end
    return table.unpack(out)
end

-- obj.interpolation(t, p0, p1, p2, p3)：p1 と p2 の間の t（0〜1）の位置をカトマル・ロム曲線で返す。
-- 点は1次元〜3次元（引数は 5・9・13 個）。点ごとに x,y,z の順で並べる。
local function interpolation(t, ...)
    local n = select("#", ...)
    local dims = n // 4
    if dims < 1 or dims > 3 or dims * 4 ~= n then return nil end
    local v = {...}
    t = number_of(t)
    local t2, t3 = t * t, t * t * t
    local out = {}
    for k = 1, dims do
        local p0, p1 = number_of(v[k]), number_of(v[dims + k])
        local p2, p3 = number_of(v[dims * 2 + k]), number_of(v[dims * 3 + k])
        out[k] = 0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
            + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
    end
    return table.unpack(out)
end

-- ---- print・debug_print：行を集めて、実行のあとに Godot 側が print する（100 行まで） ----
local levels = {["@info"] = true, ["@warn"] = true, ["@error"] = true, ["@verbose"] = true}

local function text_of(v)
    local kind = type(v)
    if kind == "string" then return v end
    if kind == "number" or kind == "boolean" or kind == "nil" then return tostring(v) end
    if kind == "table" then return "table" end
    return ""
end

local function log_line(...)
    if #logs >= 100 then return end
    local n = select("#", ...)
    local first, level = 1, "@info"
    local head = ...
    if type(head) == "string" and levels[head] then first, level = 2, head end
    local parts = {}
    for i = first, n do parts[#parts + 1] = text_of((select(i, ...))) end
    logs[#logs + 1] = {level = level, text = string.sub(table.concat(parts, " "), 1, 2000)}
end

-- ---- global：全部のスクリプトで共用の表。値は文字列にして持つ ----
local global_store = {}
local global_count = 0
local global_proxy = setmetatable({}, {
    __index = function(_, key) return global_store[key] end,
    __newindex = function(_, key, value)
        local kind = type(key)
        if kind ~= "string" and kind ~= "number" then return end
        if value == nil then
            if global_store[key] ~= nil then global_count = global_count - 1 end
            global_store[key] = nil
            return
        end
        if global_store[key] == nil then
            if global_count >= 1000 then return end
            global_count = global_count + 1
        end
        local vt = type(value)
        if vt == "number" or vt == "boolean" or vt == "string" then
            global_store[key] = string.sub(tostring(value), 1, 4096)
        else
            global_store[key] = ""
        end
    end,
    __pairs = function() return next, global_store, nil end,
    __metatable = false,
})

function clear_global_script_control()
    for key in pairs(global_store) do global_store[key] = nil end
    global_count = 0
end

-- ---- 文から見える道具。LuaJIT（Lua 5.1）向けの文も動くよう math.pow・table.getn・bit を足す ----
local function copy(source)
    local result = {}
    for key, value in pairs(source) do result[key] = value end
    return result
end

-- 読み取り専用の窓：文が math・table などを書き換えても、元の表にも次の文にも残らない（書き込みは捨てる）。
local function read_only(source)
    return setmetatable({}, {__index = source, __newindex = noop, __metatable = false,
        __pairs = function() return next, source, nil end})
end

local safe_math = copy(math)
safe_math.pow = safe_math.pow or function(a, b) return a ^ b end
local safe_table = copy(table)
safe_table.getn = function(t) return #t end
safe_math, safe_table = read_only(safe_math), read_only(safe_table)
local safe_string = read_only(copy(string))
bit = read_only(bit)

-- 命令数の上限の誤りは、文の中の pcall で握りつぶせないようにする（止まらない文を防ぐ）。
local LIMIT_MESSAGE = "スクリプト制御の命令数が多すぎます"
local over_limit = false
local raw_pcall = pcall
local function safe_pcall(f, ...)
    local result = table.pack(raw_pcall(f, ...))
    if over_limit then error(LIMIT_MESSAGE, 0) end
    return table.unpack(result, 1, result.n)
end

local library = {
    math = safe_math, string = safe_string, table = safe_table, bit = bit,
    pairs = pairs, ipairs = ipairs, next = next, select = select, type = type,
    tostring = tostring, tonumber = tonumber, pcall = safe_pcall, error = error, assert = assert,
    unpack = table.unpack, print = log_line, debug_print = log_line, global = global_proxy,
    RGB = RGB, HSV = HSV, rotation = rotation,
    OR = bit_or, AND = bit_and, XOR = bit_xor, SHIFT = SHIFT,
}

function compile_script_control(id, source)
    local chunk, problem = load(source, "@スクリプト制御", "t", {})
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
end

-- 付いている効果の並び list から、名前（"ぼかし:1" は同名の2つ目）と項目名で値を探す。
local function find_effect(list, name, label)
    name = tostring(name)
    local base, order = string.match(name, "^(.-):(%d+)$")
    if base then order = tonumber(order) else base, order = name, 0 end
    local seen = 0
    local i = 1
    while list[i] do
        local entry = list[i]
        if entry.name == base then
            if seen == order then
                if entry.fields then return entry.fields[tostring(label)] end
                return nil
            end
            seen = seen + 1
        end
        i = i + 1
    end
    return nil
end

function run_script_control(id, values)
    local chunk = scripts[id]
    if not chunk then return {problem = "スクリプト制御の文が登録されていません"} end
    logs = {}
    local started = cpu_clock()
    local o = {}
    for key, value in pairs(values) do o[key] = value end
    -- Godot 側が渡した内部の値は、文から見える obj には出さない。
    local vars, track_vars, filters = o.vars or {}, o.track_vars or {}, o.filters or {}
    local clock_now, frame_max, layer_max = number_of(o.clock), o.frame_max, o.layer_max
    o.vars, o.track_vars, o.filters, o.clock, o.frame_max, o.layer_max = nil, nil, nil, nil, nil, nil
    state.time, state.totaltime = number_of(o.time), number_of(o.totaltime)
    o.ox, o.oy, o.oz, o.rx, o.ry, o.rz = 0, 0, 0, 0, 0, 0
    o.zoom, o.alpha, o.cx, o.cy, o.cz = 1, 1, 0, 0, 0
    o.sx, o.sy, o.sz = 1, 1, 1
    o.id, o.effect_id, o.scene_id = number_of(o.seed), 0, 0
    o.frame_s = number_of(o.frame_s)
    o.frame_e = o.frame_e or (number_of(o.totalframe) - 1)
    o.effect_layer = o.layer
    o.originframe = o.frame_s + number_of(o.frame)
    local base_aspect = o.aspect
    local base_seed, base_frame = floor(number_of(o.seed)), floor(number_of(o.frame))

    -- 決まった乱数。種が正なら物ごとに違う値（物の種と混ぜる）、負なら全部の物で同じ値、省くと物ごとの値。
    local function random_bits(seed, frame)
        local s
        if seed == nil then s = base_seed
        else
            seed = floor(number_of(seed))
            if seed >= 0 then s = seed * 1000003 + base_seed else s = seed end
        end
        local f = frame == nil and base_frame or floor(number_of(frame))
        local x = (s * 1103515245 + f * 12345 + 2531011) % 2147483648
        return (x * 1103515245 + 12345) % 2147483648
    end
    function o.rand(low, high, seed, frame)
        low = floor(number_of(low))
        high = floor(number_of(high))
        if high < low then low, high = high, low end
        return low + random_bits(seed, frame) % (high - low + 1)
    end
    -- obj.rand1([種, フレーム])：0 以上 1 未満の小数。
    function o.rand1(seed, frame)
        return random_bits(seed, frame) / 2147483648
    end
    o.mes = noop

    -- obj.getvalue：track・物の値・3つ組・段の値・効果の項目を読む。時刻と区間の指定はまだ使わず今の値で答える。
    local simple = {x = true, y = true, z = true, rx = true, ry = true, rz = true, cx = true, cy = true, cz = true,
        sx = true, sy = true, sz = true, alpha = true, aspect = true, time = true, frame_s = true, frame_e = true}
    function o.getvalue(first, second, third)
        if type(first) == "number" then
            if type(second) == "string" then
                -- getvalue(段, 効果名, 項目名)：自分の段だけ読める（別の段の効果は値を持たないので nil）。
                if floor(first) == o.layer then return find_effect(filters, second, third) end
                return nil
            end
            local index = floor(first)
            if index >= 0 and index <= 3 then return o["track" .. index] end
            return nil
        end
        if type(first) ~= "string" then return nil end
        if type(second) == "string" then return find_effect(filters, first, second) end
        local name = first
        if simple[name] then return o[name] end
        if name == "pos" then return o.x, o.y, o.z end
        if name == "angle" then return o.rx, o.ry, o.rz end
        if name == "center" then return o.cx, o.cy, o.cz end
        if name == "scale" then return o.sx * 100, o.sy * 100, o.sz * 100 end
        if name == "zoom" then return o.zoom * 100 end
        if name == "scenechange" then return 0 end
        local track = string.match(name, "^track%.(.+)$")
        if track then return track_vars[track] end
        local layer = string.match(name, "^layer(%d+)$")
        if layer then return tonumber(layer) == o.layer end
        local other, field = string.match(name, "^layer(%d+)%.(.+)$")
        if other then
            if tonumber(other) == o.layer and simple[field] then return o[field] end
            return nil
        end
        -- 昔の呼び方（obj.getvalue("totaltime") など）も、数・文字・真偽の値なら今までどおり答える。
        local old = values[name]
        local kind = type(old)
        if kind == "number" or kind == "string" or kind == "boolean" then return old end
        return nil
    end

    function o.getinfo(name)
        if name == "script_path" then return "" end
        if name == "filter" or name == "reference_frame" or name == "saving" then return false end
        if name == "origin_scene_id" or name == "rendering_id" then return 0 end
        if name == "image_max" then return 4096, 4096 end
        if name == "frame_max" then return frame_max or o.totalframe end
        if name == "layer_max" then return layer_max or 100 end
        if name == "bpm" then return 120, 4, 0 end
        if name == "bpm_list" then return {{tempo = 120, beat = 4, start = 0, offset = 0}} end
        if name == "clock" then return clock_now end
        if name == "script_time" then return (cpu_clock() - started) * 1000 end
        if name == "version" then return 1 end
        return nil
    end

    -- obj.getoption：段階2で本物の値に替える。今は決まった既定値を返す。
    function o.getoption(name)
        if name == "track_mode" or name == "camera_mode" or name == "blend" or name == "billboard" then return 0 end
        if name == "section_num" then return 1 end
        if name == "script_name" then return "" end
        if name == "drawtarget" then return "framebuffer" end
        if name == "camera_param" then
            return {x = 0, y = 0, z = -1000, tx = 0, ty = 0, tz = 0, ux = 0, uy = 1, uz = 0, rx = 0, ry = 0, rz = 0, d = 1000}
        end
        if name == "gui" or name == "multi_object" or name == "culling" or name == "draw_state"
                or name == "enable_group" or name == "enable_camera" or name == "clipping_object"
                or name == "clipping_upper_object" then
            return false
        end
        return nil
    end

    -- obj.getpoint：トラックバー移動用。区間は1つだけとして答える。
    function o.getpoint(target, sub)
        if type(target) == "number" then return 0 end
        if target == "index" then return 0 end
        if target == "num" then return 2 end
        if target == "time" then return o.time end
        if target == "accelerate" or target == "decelerate" then return false end
        if target == "link" then return 0, 1 end
        if target == "frame_s" then return o.frame_s end
        if target == "frame_e" then return o.frame_e end
        if target == "framerate" then return o.framerate end
        if target == "multi_object" then
            if sub == "index" then return o.index end
            if sub == "num" then return o.num end
            return nil
        end
        if target == "timecontrol" or target == "default" then return 0 end
        return nil
    end
    o.interpolation = interpolation
    function o.data() return nil, 0 end

    -- obj.effect("ぼかし", "範囲", 10, ...)：名前と、項目名と値の組を覚える。名前を省いた呼び出しは何もしない。
    local effects, draws = {}, {}
    function o.effect(name, ...)
        if name == nil or #effects >= 16 then return end
        local call = {tostring(name)}
        local args = table.pack(...)
        for i = 1, args.n do call[#call + 1] = args[i] end
        effects[#effects + 1] = call
    end
    -- obj.draw(ox, oy, oz, zoom, alpha, rx, ry, rz)：その時の物の絵の写しを、ずらして描く。
    function o.draw(ox, oy, oz, zoom, alpha, rx, ry, rz)
        if #draws >= 256 then return end
        draws[#draws + 1] = {tonumber(ox) or 0, tonumber(oy) or 0, tonumber(oz) or 0, tonumber(zoom) or 1,
            tonumber(alpha) or 1, tonumber(rx) or 0, tonumber(ry) or 0, tonumber(rz) or 0}
    end
    -- まだ何もしない命令（段階2・5で本物にする）。
    for _, name in ipairs({"drawpoly", "load", "setoption", "copybuffer", "setfont",
            "pixeloption", "getpixel", "putpixel", "copypixel", "getpixeldata", "putpixeldata", "setanchor",
            "getaudio", "clearbuffer", "filter"}) do
        o[name] = noop
    end

    local environment = setmetatable({obj = o, rand = o.rand, rand1 = o.rand1, mes = noop},
        {__index = library, __metatable = false})
    -- 頭書き（--track@ など）の既定値を、文の変数として入れる。
    for name, value in pairs(vars) do
        if type(name) == "string" and name ~= "obj" then environment[name] = value end
    end
    set_environment(chunk, 1, environment)
    over_limit = false
    limit(function() over_limit = true; error(LIMIT_MESSAGE, 0) end, "", 100000)
    local ok, reason = pcall(chunk)
    limit()
    if not ok then return {problem = tostring(reason), logs = logs} end
    local result = {problem = "", effects = effects, draws = draws, logs = logs}
    for _, name in ipairs({"ox", "oy", "oz", "rx", "ry", "rz", "zoom", "alpha", "cx", "cy", "cz", "sx", "sy"}) do
        local value = tonumber(o[name])
        if value == nil or value ~= value or value == huge or value == -huge then
            return {problem = "obj." .. name .. " が数ではありません", logs = logs}
        end
        result[name] = value
    end
    local aspect = tonumber(o.aspect)
    if aspect ~= nil and aspect == aspect and aspect ~= base_aspect then result.aspect = aspect end
    return result
end
"""

static var _vm = null
static var _compiled := {}
# 頭書きを読んだ結果（文ごと）と、頭書きの行の形。
static var _headers := {}
static var _header_pattern: RegEx = null
static var _old_pattern: RegEx = null


# 物の値 pose に、スクリプト制御 item の文を掛ける。age・length は秒、seed は物ごとの乱数の種。
# context は物の帯の情報（省いてよい）：start＝帯の開始秒、layer＝帯の段（1 から）、filters＝帯に付いている効果の並び。
# 文が obj.effect・obj.draw で足したフィルタ効果の段を返す（物のフィルタ効果の並びのこの位置に入る）。
static func apply(item: Dictionary, pose: Dictionary, age: float, length: float, seed: int, context: Dictionary = {}) -> Array:
	var options: Variant = item.get("filter_options", {})
	var source := str(options.get("スクリプト", "")) if options is Dictionary else ""
	if source.strip_edges().is_empty():
		return []
	var result := run(source, values_of(pose, age, length, seed, context))
	if not result.get("problem", "").is_empty():
		return []
	var extra := []
	for call: Variant in _list(result.get("effects", [])):
		var filter := effect_item(_list(call))
		if not filter.is_empty():
			extra.append(filter)
	var copies := draw_item(_list(result.get("draws", [])), float(pose.get("scale", 1.0)))
	if not copies.is_empty():
		extra.append(copies)
	pose.x = float(pose.get("x", 0.0)) + float(result.ox)
	pose.y = float(pose.get("y", 0.0)) + float(result.oy)
	for pair: Array in [["z", "oz"], ["rotation", "rz"], ["rotation_x", "rx"], ["rotation_y", "ry"], ["center_x", "cx"],
			["center_y", "cy"], ["center_z", "cz"]]:
		if float(result[pair[1]]) != 0.0:
			pose[pair[0]] = float(pose.get(pair[0], 0.0)) + float(result[pair[1]])
	pose.scale = float(pose.get("scale", 1.0)) * maxf(float(result.zoom), 0.0)
	pose.opacity = float(pose.get("opacity", 1.0)) * clampf(float(result.alpha), 0.0, 1.0)
	if result.has("aspect"):
		pose.aspect = clampf(float(result.aspect), -1.0, 1.0) * 100.0
	scale_axes(pose, float(result.get("sx", 1.0)), float(result.get("sy", 1.0)))
	return extra


# obj.sx・obj.sy（横と縦の拡大率の掛け算）を、物の「拡大率 scale と縦横比 aspect」に戻す。
# 物の元の幅・高さの倍率 bx・by は scale と aspect から出し、sx・sy を掛けて、大きい方を scale、比を aspect にする。
static func scale_axes(pose: Dictionary, sx: float, sy: float) -> void:
	if sx == 1.0 and sy == 1.0:
		return
	var scale := float(pose.get("scale", 1.0))
	if scale <= 0.0:
		return
	var aspect := clampf(float(pose.get("aspect", 0.0)), -100.0, 100.0) / 100.0
	var wide := scale * (1.0 - maxf(aspect, 0.0)) * maxf(sx, 0.0)
	var high := scale * (1.0 + minf(aspect, 0.0)) * maxf(sy, 0.0)
	var widest := maxf(wide, high)
	if widest <= 0.0:
		pose.scale = 0.0
		pose.aspect = 0.0
		return
	pose.scale = widest
	if wide >= high:
		pose.aspect = -(1.0 - high / widest) * 100.0
	else:
		pose.aspect = (1.0 - wide / widest) * 100.0


# obj.effect の1回分（[名前, 項目名, 値, 項目名, 値, ...]）を、帯に付けるフィルタ効果と同じ形にする。
# 名前は AviUtl2 のフィルタ効果の名前、項目名は設定画面の名前（「範囲」など）。知らない名前・項目は使わない。
# 数の項目は設定画面と同じ範囲に収める。
static func effect_item(call: Array) -> Dictionary:
	if call.is_empty():
		return {}
	var title := str(call[0])
	if Filters.kind_for(title, true) != Filters.EFFECT:
		return {}
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	var rows: Array = Fields.ROWS.get(title, [])
	for i in range(1, call.size() - 1, 2):
		var label := str(call[i])
		var value: Variant = call[i + 1]
		var done := false
		for key: String in rows:
			if Fields.NUMBERS.has(key) and Fields.NUMBERS[key][0] == label and (value is float or value is int):
				item.properties[key] = clampf(float(value), float(Fields.NUMBERS[key][1]), float(Fields.NUMBERS[key][2]))
				done = true
				break
		if done or not item.filter_options.has(label):
			continue
		var current: Variant = item.filter_options[label]
		if current is bool:
			item.filter_options[label] = (value is bool and value) or ((value is float or value is int) and float(value) != 0.0)
		elif (current is float or current is int) and (value is float or value is int):
			item.filter_options[label] = float(value)
		elif current is String:
			item.filter_options[label] = str(value)
	return item


# obj.draw の呼び出し（[ox, oy, oz, zoom, alpha, rx, ry, rz] の並び）を、写しを描く段にする。
# 写しの位置は物の画素で持つので、物の拡大率で割る（画面外から登場の写しと同じ）。X・Y軸回転はまだ使わない。
static func draw_item(calls: Array, scale: float) -> Dictionary:
	var places := []
	var zoom := maxf(scale, 1e-3)
	for call: Variant in calls:
		var v := _list(call)
		if v.size() < 8:
			continue
		places.append([Vector3(float(v[0]), float(v[1]), float(v[2])) / zoom, float(v[7]), 1.0,
			maxf(float(v[3]), 0.0), clampf(float(v[4]), 0.0, 1.0)])
	if places.is_empty():
		return {}
	return {"kind": Filters.EFFECT, "enabled": true, "filter_name": DRAW_TITLE, "filter_options": {}, "properties": {},
		"copy_places": places}


# Lua の表（配列の形）を Godot の配列にする。LuaAPI は表を配列か、1 からの番号を鍵にした辞書で返す。
static func _list(value: Variant) -> Array:
	if value is Array:
		return value
	if not value is Dictionary:
		return []
	var result := []
	var i := 1
	while value.has(i) or value.has(float(i)):
		result.append(value.get(i, value.get(float(i))))
		i += 1
	return result


# 帯に付いている効果の並び items を、文が読める形（名前と、項目名→値の表）にする。
# 項目名は設定画面の名前。スクリプト制御そのものの中身（文）は渡さない。
static func filter_table(items: Array) -> Array:
	var table := []
	for item: Variant in items:
		if not item is Dictionary or not item.get("filter_name") is String:
			continue
		var title: String = item.filter_name
		var fields := {}
		var properties: Variant = item.get("properties", {})
		var options: Variant = item.get("filter_options", {})
		if title != "スクリプト制御":
			for key: String in Fields.ROWS.get(title, []):
				if Fields.NUMBERS.has(key):
					var value: Variant = properties.get(key) if properties is Dictionary else null
					var spec: Array = Fields.NUMBERS[key]
					fields[spec[0]] = float(value) if value is float or value is int else float(spec[4])
				elif options is Dictionary and options.has(key):
					var option: Variant = options[key]
					if option is bool or option is int or option is float or option is String:
						fields[key] = option
		table.append({"name": title, "fields": fields})
	return table


# 文に渡す obj の値。位置は AviUtl2 と同じく画面の中心が原点。context は apply の説明を見る。
static func values_of(pose: Dictionary, age: float, length: float, seed: int, context: Dictionary = {}) -> Dictionary:
	var frame := floori(age * FPS + 1e-6)
	var total := floori(length * FPS + 1e-6)
	var first := floori(float(context.get("start", 0.0)) * FPS + 1e-6)
	var values := {"x": float(pose.get("x", 0.0)) - SCREEN.x * 0.5, "y": float(pose.get("y", 0.0)) - SCREEN.y * 0.5,
		"z": float(pose.get("z", 0.0)), "aspect": clampf(float(pose.get("aspect", 0.0)), -100.0, 100.0) / 100.0,
		"time": age, "totaltime": length, "frame": frame, "totalframe": total, "framerate": FPS,
		"layer": int(context.get("layer", 0)), "index": 0, "num": 1, "w": 0, "h": 0, "screen_w": SCREEN.x, "screen_h": SCREEN.y,
		"track0": 0.0, "track1": 0.0, "track2": 0.0, "track3": 0.0, "check0": false, "seed": posmod(seed, 1000000),
		"frame_s": first, "frame_e": first + maxi(total - 1, 0)}
	if context.get("filters") is Array:
		values["filters"] = filter_table(context.filters)
	return values


# 文を動かした結果（problem が空なら ox などの値を持つ）。Lua が使えないときは problem を返す。
# 文の頭書きの既定値と、print の行（Godot のログへ出す）もここで扱う。
static func run(source: String, values: Dictionary) -> Dictionary:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return {"problem": "スクリプトの上限は64 KiBです。"}
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return {"problem": "Luaを起動できません。"}
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 8 * 1024 * 1024
		_vm.bind_libraries(["base", "math", "string", "table", "debug", "os"])
		var status = _vm.do_string(DRIVER)
		if not _vm.function_exists("run_script_control"):
			_vm = null
			return {"problem": _problem(status)}
	var id := hash(source)
	if not _compiled.has(id):
		var compiled = _vm.call_function("compile_script_control", [id, source])
		_compiled[id] = compiled if compiled is String else _problem(compiled)
	if not String(_compiled[id]).is_empty():
		return {"problem": String(_compiled[id])}
	var given := values.duplicate()
	var header := parse_header(source)
	# 辞書の鍵は文字（String）にする。ドット書きの代入は StringName になり、Lua へ渡せない。
	given["vars"] = header.vars
	given["track_vars"] = header.track_vars
	given.merge(header.old, true)
	if not given.has("clock"):
		given["clock"] = float(Time.get_ticks_msec()) / 1000.0
	var result = _vm.call_function("run_script_control", [id, given])
	if not result is Dictionary:
		return {"problem": _problem(result)}
	for line: Variant in _list(result.get("logs", [])):
		if line is Dictionary:
			_print_line(str(line.get("level", "@info")), str(line.get("text", "")))
	return result


# print・debug_print の1行を Godot のログへ出す。@error は警告として出す。
static func _print_line(level: String, text: String) -> void:
	if level == "@error":
		push_warning("[スクリプト制御] " + text)
	else:
		print("[スクリプト制御] ", text)


# global（全部のスクリプトで共用の表）を空に戻す。演出を最初から再生したときに呼ぶ。
static func clear_global() -> void:
	if _vm != null:
		_vm.call_function("clear_global_script_control", [])


# ---- 頭書き（--track@ など）。文の最初の、-- で始まる行の並びを読んで、既定値だけを取り出す ----
# 結果：vars＝変数名→既定値、track_vars＝--track@ の変数名→数、old＝旧形式の track0〜3・check0 の値。
# 同じ文は何度も読まないよう、覚えておく。
static func parse_header(source: String) -> Dictionary:
	if _headers.has(source):
		return _headers[source]
	if _headers.size() > 256:
		_headers.clear()
	var result := {"vars": {}, "track_vars": {}, "old": {}}
	if _header_pattern == null:
		_header_pattern = RegEx.new()
		_header_pattern.compile("^--(track|check|color|file|select|value)@([A-Za-z_][A-Za-z0-9_]*):(.*)$")
		_old_pattern = RegEx.new()
		_old_pattern.compile("^--(track|check)([0-3]):(.*)$")
	for raw: String in source.split("\n"):
		var line := raw.strip_edges()
		if line.is_empty():
			continue
		if not line.begins_with("--"):
			break
		var found := _header_pattern.search(line)
		if found != null:
			_header_new(result, found.get_string(1), found.get_string(2), found.get_string(3))
			continue
		found = _old_pattern.search(line)
		if found != null:
			_header_old(result, found.get_string(1), int(found.get_string(2)), found.get_string(3))
			continue
		if line.begins_with("--dialog:"):
			_header_dialog(result, line.substr(9))
	_headers[source] = result
	return result


# 新形式（--名前@変数名:…）1行。
static func _header_new(result: Dictionary, kind: String, name: String, rest: String) -> void:
	var parts := rest.split(",")
	match kind:
		"track":
			var number := _number_of(parts[3]) if parts.size() > 3 else 0.0
			result.vars[name] = number
			result.track_vars[name] = number
		"check":
			result.vars[name] = _check_value(parts[1] if parts.size() > 1 else "0")
		"color":
			result.vars[name] = _color_value(parts[1] if parts.size() > 1 else "0")
		"file":
			result.vars[name] = ""
		"select":
			var head := parts[0]
			var equal := head.find("=")
			var text := head.substr(equal + 1).strip_edges() if equal >= 0 else "0"
			var read := read_literal(text)
			result.vars[name] = read.value if read.ok else text
		"value":
			var comma := rest.find(",")
			if comma >= 0:
				var read := read_literal(rest.substr(comma + 1))
				if read.ok:
					result.vars[name] = read.value


# 旧形式（--track0:…、--check0:…）1行。obj.track0〜3・obj.check0 の既定値になる。
static func _header_old(result: Dictionary, kind: String, index: int, rest: String) -> void:
	var parts := rest.split(",")
	if kind == "track":
		result.old["track%d" % index] = _number_of(parts[3]) if parts.size() > 3 else 0.0
	elif index == 0:
		var value: Variant = _check_value(parts[1] if parts.size() > 1 else "0")
		result.old["check0"] = value if value is bool else float(value) != 0.0


# 旧形式の --dialog:名前/chk,変数名=既定;… から、変数の既定値だけを取り出す。
static func _header_dialog(result: Dictionary, rest: String) -> void:
	for entry: String in rest.split(";"):
		var comma := entry.find(",")
		var equal := entry.find("=", comma + 1)
		if comma < 0 or equal < 0:
			continue
		var name := entry.substr(comma + 1, equal - comma - 1).strip_edges()
		var read := read_literal(entry.substr(equal + 1))
		if name.is_valid_identifier() and read.ok:
			result.vars[name] = read.value


static func _number_of(text: String) -> float:
	var read := read_literal(text)
	return float(read.value) if read.ok and (read.value is float or read.value is int) else 0.0


# --check の既定：true/false は真偽、数はそのまま数。
static func _check_value(text: String) -> Variant:
	var read := read_literal(text)
	if read.ok and (read.value is bool or read.value is int or read.value is float):
		return read.value
	return 0


# --color の既定（0xRRGGBB か 10進数）を整数にする。
static func _color_value(text: String) -> int:
	var read := read_literal(text)
	return int(read.value) if read.ok and (read.value is float or read.value is int) else 0


# Lua の値の書き方（数・文字列・true/false・入れ子の { } の表）だけを読む小さな読み手。load で実行はしない。
# 結果：{ok, value}。表は Dictionary（並んだ値は 1 から始まる整数の鍵、名前つきは文字の鍵）。
static func read_literal(text: String) -> Dictionary:
	var cursor := [0]
	var value: Variant = _read_value(text, cursor, 0)
	if value is _Failure:
		return {"ok": false, "value": null}
	_skip_space(text, cursor)
	if cursor[0] != text.length():
		return {"ok": false, "value": null}
	return {"ok": true, "value": value}


# 読めなかったことを表す印。
class _Failure:
	pass


static func _skip_space(text: String, cursor: Array) -> void:
	while cursor[0] < text.length() and text[cursor[0]] in [" ", "\t", "\r", "\n"]:
		cursor[0] += 1


static func _read_value(text: String, cursor: Array, depth: int) -> Variant:
	if depth > 8:
		return _Failure.new()
	_skip_space(text, cursor)
	if cursor[0] >= text.length():
		return _Failure.new()
	var c: String = text[cursor[0]]
	if c == "{":
		cursor[0] += 1
		return _read_table(text, cursor, depth)
	if c == "\"" or c == "'":
		return _read_string(text, cursor)
	var start: int = cursor[0]
	while cursor[0] < text.length() and not text[cursor[0]] in [",", ";", "}", " ", "\t", "\r", "\n", "="]:
		cursor[0] += 1
	var word := text.substr(start, cursor[0] - start)
	if word == "true":
		return true
	if word == "false":
		return false
	var body := word.trim_prefix("-").trim_prefix("+")
	if body.begins_with("0x") or body.begins_with("0X"):
		if not body.substr(2).is_valid_hex_number():
			return _Failure.new()
		var big := body.hex_to_int()
		return -big if word.begins_with("-") else big
	if word.is_valid_int():
		return word.to_int()
	if word.is_valid_float():
		return word.to_float()
	return _Failure.new()


static func _read_string(text: String, cursor: Array) -> Variant:
	var quote: String = text[cursor[0]]
	cursor[0] += 1
	var out := ""
	while cursor[0] < text.length():
		var c: String = text[cursor[0]]
		cursor[0] += 1
		if c == quote:
			return out
		if c == "\\" and cursor[0] < text.length():
			var next: String = text[cursor[0]]
			cursor[0] += 1
			out += {"n": "\n", "t": "\t", "r": "\r"}.get(next, next)
		else:
			out += c
	return _Failure.new()


# 名前に使える文字（英数字と _）か。
static func _is_word_char(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9")


static func _read_table(text: String, cursor: Array, depth: int) -> Variant:
	var table := {}
	var position := 1
	while true:
		_skip_space(text, cursor)
		if cursor[0] >= text.length():
			return _Failure.new()
		if text[cursor[0]] == "}":
			cursor[0] += 1
			return table
		# 名前つき（名前 = 値）かどうかを先読みする。
		var named := ""
		var key_start: int = cursor[0]
		while cursor[0] < text.length() and _is_word_char(text[cursor[0]]):
			cursor[0] += 1
		var word := text.substr(key_start, cursor[0] - key_start)
		_skip_space(text, cursor)
		if word.is_valid_identifier() and cursor[0] < text.length() and text[cursor[0]] == "=" \
				and (cursor[0] + 1 >= text.length() or text[cursor[0] + 1] != "="):
			cursor[0] += 1
			named = word
		else:
			cursor[0] = key_start
		var value: Variant = _read_value(text, cursor, depth + 1)
		if value is _Failure:
			return value
		if named.is_empty():
			table[position] = value
			position += 1
		else:
			table[named] = value
		_skip_space(text, cursor)
		if cursor[0] < text.length() and text[cursor[0]] in [",", ";"]:
			cursor[0] += 1
	return _Failure.new()


static func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "スクリプト制御を実行できませんでした。"
