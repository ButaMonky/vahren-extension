# 「スクリプト制御」（AviUtl2 のアニメーション効果）。物に付けた Lua の文を、その時刻の物の値（obj）で動かし、
# 文が変えた obj の値（ox・oy・oz・rx・ry・rz・zoom・alpha・aspect・cx・cy・cz）を物の値に重ねる。
# AviUtl2 の obj のうち、物の値と時刻（x・y・z・time・frame など）と、読む・計算する関数
# （obj.rand・rand1・getvalue・getinfo・getoption・getpoint・interpolation、RGB・HSV・OR・AND・XOR・SHIFT・rotation、
#  print・global、LuaJIT 向けの bit・math.pow・table.getn）と obj.effect・obj.draw を用意する（#2673 段階1）。
# 文の頭の --track@ などの頭書きは cutscene_script_header.gd が読み、保存した値（項目の script_values）か既定値を
# Lua の変数に入れる（値を変える欄は段階5の後の小段）。
# obj.effect（フィルタ効果を掛ける）と obj.draw（物の写しを描く）は、物のフィルタ効果の並びに段を足す。
# どの種類の物も同じ物の出力（cutscene_canvas.gd）でその並びを通すので、画像・テキスト・背景などすべてに効く（#2443）。
# 設定（obj.setoption・getoption）と、描く命令（draw・drawpoly・load・copybuffer・clearbuffer）の記録（描画リスト）までは
# 作ってあるが、実際に描くのはまだ obj.draw の写しだけ（#2673 段階2a）。画素の読み書きなどはまだ何もしない。
# obj.setanchor（段階5e）は、点の座標を変数に入れ、下見に出す点の記録を pose["script_anchors"] に足す（描くのは段階5f）。
# 文の誤りや命令の数の上限で止まったときは、何も変えない。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const Fields := preload("cutscene_filter_fields.gd")
const Render := preload("cutscene_script_render.gd")
const Assets := preload("cutscene_script_assets.gd")
const Layers := preload("cutscene_layers.gd")
const Pixels := preload("cutscene_script_pixels.gd")
const ScriptEffects := preload("cutscene_script_effects.gd")
const Header := preload("cutscene_script_header.gd")
const ScriptRequire := preload("cutscene_script_require.gd")
const ScriptRoot := preload("cutscene_script_root.gd")
const ScriptAudio := preload("cutscene_script_audio.gd")
const ScriptShader := preload("cutscene_script_shader.gd")
const ScriptInput := preload("cutscene_script_input.gd")
const ScriptSound := preload("cutscene_script_sound.gd")

const SOURCE_LIMIT := 65536
# 1回の文で obj.effect と obj.draw を呼べる回数の上限（重くなりすぎないように）。
const EFFECT_LIMIT := 16
const DRAW_LIMIT := 256
# obj.draw の写しを描く段の名前（メニューには出ない内部の名前。描くのは cutscene_object_filter_chain.gd）。
const SCREEN := Vector2(1920.0, 1080.0)
const FPS := 60.0
const SceneValues := preload("cutscene_scene_values.gd")

const DRIVER := r"""
local limit = debug.sethook
local set_environment = debug.setupvalue
local cpu_clock = os.clock
local scripts = {}
local drawing_scripts = {}
local floor = math.floor
local huge = math.huge

local function noop() end

-- 数を文字にする所は LuaJIT（AviUtl2 の既定）と同じ書き方にする。Lua 5.4 は 3.0 を "3.0" と書くが、LuaJIT は "3"。
-- 文の中の .. や table.concat も含めて、この VM だけ Lua 本体の書き方を切り替える（tools/native/build_luaapi.sh の
-- 足し。ほかの Lua の VM は今までどおり）。切り替えの無い古い部品でも、下の tostring で print などはそろえる。
if debug.setjitnumbers then debug.setjitnumbers(true) end
-- print・tostring・global・load("text", 数)・obj.mes・string.format("%s", 数) がこれを使う。
local raw_tostring, raw_number_kind = tostring, math.type
local function tostring(...)
    local v = ...
    if raw_number_kind(v) == "float" then
        -- nan・無限大は書式の書き方が OS で違う（Windows は -nan(ind)）ので、LuaJIT と同じ文字にそろえる。
        if v ~= v then return "nan" end
        if v == huge then return "inf" elseif v == -huge then return "-inf" end
        return string.format("%.14g", v)
    end
    if select("#", ...) == 0 then error("bad argument #1 to 'tostring' (value expected)", 2) end
    return raw_tostring(v)
end

-- 画素の関数（#2673 段階3a）。画素そのものは Godot 側（cutscene_script_pixels.gd）が持ち、ここはその Callable を呼ぶだけ。
-- 先に局所変数へ移す（文の中で何度も呼ぶので、大域の表を引かない）。
local pixel_open, pixel_read, pixel_put, pixel_copy = pixel_open, pixel_read, pixel_put, pixel_copy
local pixel_snapshot, pixel_pending, pixel_drop, pixel_clone, pixel_warn =
    pixel_snapshot, pixel_pending, pixel_drop, pixel_clone, pixel_warn
local pixel_data_get, pixel_data_put = pixel_data_get, pixel_data_put
local pixel_outline = pixel_outline
-- GPU にしか無い下地の説明（読み取り専用の使い回し）。
local GPU_BASE = {"gpu"}
-- require・obj.module（#2673 段階6a）。読むのは Godot 側（cutscene_script_require.gd）。翻訳した部品は「場所＋中身」で覚える。
local script_module, script_module_note = script_module, script_module_note
local module_chunks, module_chunk_count = {}, 0
-- obj.getaudio（#2673 段階6b）。音を読むのは Godot 側（cutscene_script_audio.gd）。
local script_audio = script_audio
-- obj.pixelshader（#2673 段階6d）。掛けてよいかは Godot 側（cutscene_script_shader.gd）が決める。
local script_shader = script_shader
-- obj.computeshader（段階6e）。同じ名前の shader@ が無い時の知らせ方だけが違う。
local script_compute = script_compute
local move_values = table.move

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
-- 図形ワイプのように1コマで何千回も呼ばれるので、表を作らずに直接返す。
local function rotation(x0, y0, x1, y1, x2, y2, x3, y3, zoom, r)
    local scale, angle = number_of(zoom, 1), math.rad(number_of(r))
    local c, s = math.cos(angle) * scale, math.sin(angle) * scale
    x0, y0, x1, y1 = number_of(x0), number_of(y0), number_of(x1), number_of(y1)
    x2, y2, x3, y3 = number_of(x2), number_of(y2), number_of(x3), number_of(y3)
    return x0 * c - y0 * s, x0 * s + y0 * c, x1 * c - y1 * s, x1 * s + y1 * c,
        x2 * c - y2 * s, x2 * s + y2 * c, x3 * c - y3 * s, x3 * s + y3 * c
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
-- Lua 5.4 で無くなった、LuaJIT にはある関数（AviUtl2 の標準スクリプトが math.atan2 を使う）。
safe_math.atan2 = function(y, x) return math.atan(y, x) end
safe_math.log10 = function(x) return math.log(x, 10) end
-- 2 の累乗は 2 つに分けて掛ける（2^1024 などが無限大・0 にならないように）。
safe_math.ldexp = function(m, e)
    local half = e // 2
    return m * 2.0 ^ half * 2.0 ^ (e - half)
end
safe_math.frexp = function(x)
    if x == 0 or x ~= x or x == huge or x == -huge then return x, 0 end
    local e = floor(math.log(math.abs(x), 2)) + 1
    local m = x / 2.0 ^ (e - 1) / 2
    -- 割った後の丸めで 0.5 未満・1 以上にずれた分を直す。
    if math.abs(m) >= 1 then m, e = m / 2, e + 1 elseif math.abs(m) < 0.5 then m, e = m * 2, e - 1 end
    return m, e
end
safe_math.cosh = function(x) local a = math.exp(x) return (a + 1 / a) / 2 end
safe_math.sinh = function(x) local a = math.exp(x) return (a - 1 / a) / 2 end
safe_math.tanh = function(x)
    if x > 20 then return 1.0 elseif x < -20 then return -1.0 end
    local a = math.exp(2 * x)
    return (a - 1) / (a + 1)
end
safe_math.mod = math.fmod
local safe_table = copy(table)
safe_table.getn = function(t) return #t end
safe_table.maxn = function(t)
    local n = 0
    for key in pairs(t) do if type(key) == "number" and key > n then n = key end end
    return n
end
safe_math, safe_table = read_only(safe_math), read_only(safe_table)
-- string.format：%d などの整数の書式に小数（0.0166 など）が来ても、小数点以下を捨てて書式にそろえる。
-- 本物の Lua 5.4 では誤りになるが、AviUtl の文（string.format("%02d", obj.time % 60) など）がそのまま動くようにする。
local raw_format = string.format
local integer_formats = {d = true, i = true, c = true, o = true, x = true, X = true, u = true}
local function friendly_format(format, ...)
    if type(format) ~= "string" then return raw_format(format, ...) end
    local args = table.pack(...)
    local index = 0
    local at = 1
    while true do
        local start, stop, conv = string.find(format, "%%[-+ #0]*%d*%.?%d*(%a?)", at)
        if not start then break end
        if string.sub(format, start, start + 1) == "%%" then
            at = start + 2
        else
            index = index + 1
            local v = args[index]
            if integer_formats[conv] and type(v) == "number" and v == v and v ~= huge and v ~= -huge then
                if conv == "u" then args[index] = floor(v) else args[index] = v >= 0 and floor(v) or -floor(-v) end
            elseif conv == "s" and raw_number_kind(v) == "float" then
                args[index] = tostring(v)
            end
            at = stop + 1
        end
    end
    return raw_format(format, table.unpack(args, 1, args.n))
end
local safe_string = copy(string)
safe_string.format = friendly_format
safe_string = read_only(safe_string)
bit = read_only(bit)

-- 命令数の上限の誤りは、文の中の pcall で握りつぶせないようにする（止まらない文を防ぐ）。
local LIMIT_MESSAGE = "スクリプト制御の命令数が多すぎます"
local over_limit = false
local hook_count, hook_allowed = 0, 1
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
    -- 描く関数（draw・drawpoly）が文にあるか。あれば命令数の上限を 210万まで上げる（run_script_control の最後）。
    -- draw・drawpoly を呼ぶ所（「draw」「drawpoly」の後に括弧）。getoption("draw_state") などの名前では上げない。
    drawing_scripts[id] = string.find(source, "%f[%w_]draw%w*%s*%(") ~= nil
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

-- input（#2673 段階7）：このコマのマウス・キーの写し snapshot を読む入れ物。知らない名前は「押していない」・0。
local function make_input(snapshot)
    local function button_of(name)
        if name == nil then name = "left" end
        if type(name) ~= "string" then return nil end
        return snapshot.buttons[name]
    end
    -- 鍵の無い写しでも誤りにしない。
    local function key_of(name)
        if name == nil then name = "ok" end
        if type(name) ~= "string" or not snapshot.keys then return nil end
        return snapshot.keys[string.lower(name)]
    end
    return read_only({
        mouse = function() return snapshot.x, snapshot.y, snapshot.inside end,
        button = function(name)
            local b = button_of(name)
            if not b then return false, false, false end
            return b.down, b.pressed, b.released
        end,
        clicks = function(name)
            local b = button_of(name)
            if not b then return 0, 0, 0 end
            return b.count, b.x, b.y
        end,
        key = function(name)
            local k = key_of(name)
            if not k then return false, false, false end
            return k.down, k.pressed, k.released
        end,
        presses = function(name)
            local k = key_of(name)
            return k and k.count or 0
        end,
        stick = function(side)
            if side == nil then side = "left" end
            local s = (side == "left" or side == "right") and snapshot.sticks and snapshot.sticks[side]
            if not s then return 0, 0 end
            return s.x, s.y
        end,
    })
end

-- sound（#2673 段階7e）：効果音はここでは鳴らさず、呼び出しを sounds に積む（鳴らすのは描画面）。1回の文で 16 件まで。
local function make_sound(sounds)
    local function value_of(options, key, fallback, low, high)
        local v = options and options[key]
        if type(v) ~= "number" or v ~= v then return fallback end
        if v < low then return low end
        if v > high then return high end
        return v
    end
    local function usable_name(name) return type(name) == "string" and name ~= "" and #name <= 512 end
    return read_only({
        play = function(name, options)
            if not usable_name(name) or #sounds >= 16 then return end
            if type(options) ~= "table" then options = nil end
            sounds[#sounds + 1] = {op = "play", name = name, volume = value_of(options, "volume", 100, 0, 200),
                pan = value_of(options, "pan", 0, -100, 100), speed = value_of(options, "speed", 100, 25, 400)}
        end,
        stop = function(name)
            if name == nil then name = "" elseif not usable_name(name) then return end
            if #sounds >= 16 then return end
            sounds[#sounds + 1] = {op = "stop", name = name}
        end,
    })
end

function run_script_control(id, values)
    local chunk = scripts[id]
    if not chunk then return {problem = "スクリプト制御の文が登録されていません"} end
    logs = {}
    local started = cpu_clock()
    -- obj は代理の表。位置・拡大・回転・中心・不透明度の11個の値は裏の表 t に持ち、書き換えたとき dirty を立てる。
    -- 描く命令（obj.draw）が「呼んだ時の値」を安く覚えるため（値が変わった時だけ写しを取る）。
    local t = {}
    local dirty = true
    local transform_keys = {ox = true, oy = true, oz = true, rx = true, ry = true, rz = true,
        cx = true, cy = true, cz = true, zoom = true, alpha = true}
    local o = setmetatable({}, {
        __index = function(_, key) return t[key] end,
        __newindex = function(self, key, value)
            if transform_keys[key] then t[key] = value; dirty = true else rawset(self, key, value) end
        end,
        __metatable = false})
    for key, value in pairs(values) do o[key] = value end
    -- Godot 側が渡した内部の値は、文から見える obj には出さない。
    local vars, track_vars, filters = o.vars or {}, o.track_vars or {}, o.filters or {}
    local clock_now, frame_max, layer_max = number_of(o.clock), o.frame_max, o.layer_max
    local option_values = o.option_values or {}
    -- カメラ制御の帯の文（#2673 段階6g）：今のカメラの値。書き戻し（setoption）はここへ混ぜ、cam_written を立てる。
    local cam_now, cam_written = option_values.camera_param, false
    local anchor_info = o.anchor_info or {}
    o.anchor_info = nil
    local input_api = make_input(o.input)
    o.input = nil
    o.vars, o.track_vars, o.filters, o.clock, o.frame_max, o.layer_max = nil, nil, nil, nil, nil, nil
    o.option_values = nil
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
        if name == "scenechange" then return number_of(option_values.scenechange) end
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

    -- ---- 設定（setoption）と描画リストの記録 ----
    -- 設定は1回の文の中だけ覚える（文ごとに既定へ戻る）。Lua は絵を作らず、描く命令を list に順に並べるだけ。
    local opts = {}
    local list, n_entries, n_draws = {}, 0, 0
    -- 引数の形の drawpoly を続けて呼んだ分の束（{"q", cfg, w, h, 数の並び, 透明度の並び}）と、入っている四角形の数。
    local quad_batch, quad_n = nil, 0
    local obj_changed, effect_all, drew_frm, scanned = false, false, false, 0
    -- frm に描く命令（draw・drawpoly）を記録した回数（multiobject が「関数の中で自分で描いたか」を調べる）。
    local frm_n = 0
    local cur_img, img_count = 0, 0
    local target = "frm"
    -- multiobject の中だけ真（getoption("multi_object") の答え）。
    local in_multi = false
    -- テキストの本文の <?…?> を動かしている間は 0 でない（かたまりの番号。obj.mes と obj.effect が見る）。
    local chunk_at = 0
    local tmp_exists = false
    -- 下の絵（フレームバッファ）を読んだか（#2673 2h）。Godot 側が、読む物の分だけ下の絵の子画面を作る。
    local reads_frame = false
    local frame_key = option_values.frame_key or ""
    -- 自分の段と、今物がいる段の一覧（load("layer")・load("before") の相手の確かめ。#2673 2i）。
    local layer_self = tonumber(option_values.layer_self) or 0
    local layers_live = {}
    if type(option_values.layers_live) == "table" then
        for _, v in ipairs(option_values.layers_live) do layers_live[floor(v)] = true end
    end
    local cache_names, cache_count = {}, 0
    -- 画素の関数のバッファ番号：0＝obj、1＝frm、2＝tmp、3〜18＝cache（名前ごとに振る）、19＝multiobject の控え。
    local slot_name = {[0] = "obj", "frm", "tmp"}
    local slot_of = {obj = 0, frm = 1, tmp = 2}
    -- 画素の関数の状態：pany＝画素の関数でバッファを開いたか、pt＝型（1 col・2 rgb・3 yc）、pget・pput＝読む先・書く先、
    -- pblend＝書く時の合成（-1 置き換え・0 通常・1 加算・2 減算・3 乗算）。pbase＝バッファの下地の説明、popen＝開いた結果。
    local pany, pt, pget, pput, pblend = false, 1, 0, 0, -1
    local pbase, popen = {[0] = GPU_BASE, [1] = GPU_BASE}, {}
    local px_reset, px_before_draw, measure
    -- tmp・cache の今の大きさ（名前 → {幅, 高さ}）。obj の大きさは o.w・o.h。描き手（Godot）にも同じ大きさを渡す。
    local bsize = {}
    local cfg
    local ENTRY_LIMIT, DRAW_CAP = 32768, 4096
    local quads_left, tris_left = 16384, 32768
    local blend_names = {[0] = "none", "add", "sub", "mul", "screen", "overlay", "light", "dark", "brightness",
        "chroma", "shadow", "light_dark", "diff"}
    local long_names = {object = "obj", obj = "obj", tempbuffer = "tmp", tmp = "tmp", framebuffer = "frm", frm = "frm"}

    local function blend_name(v)
        if type(v) == "number" then return blend_names[floor(v)] or "none" end
        if type(v) == "string" then return string.lower(v) end
        return "none"
    end

    local function truthy(v)
        if type(v) == "number" then return v ~= 0 end
        return v and true or false
    end

    -- 描く時の設定を1つの表にまとめる（変わるまで同じ表を使い回す）。
    local function refresh()
        cfg = {to = target, img = cur_img, blend = blend_name(opts.blend), billboard = opts.billboard or 0,
            culling = truthy(opts.culling)}
        if opts.sampler ~= nil then cfg.sampler = string.lower(tostring(opts.sampler)) end
    end
    refresh()

    -- バッファの名前を "obj"・"tmp"・"frm"・"cache:名前"（と "image:ファイル"）にそろえる。違えば nil。
    local function buffer_name(name, allow_image)
        if type(name) ~= "string" then return nil end
        local plain = long_names[string.lower(name)]
        if plain then return plain end
        local head, rest = string.match(name, "^(%a+):(.+)$")
        head = head and string.lower(head)
        if head == "cache" then return "cache:" .. rest end
        if allow_image and head == "image" then return "image:" .. rest end
        return nil
    end

    local function add_entry(entry)
        if n_entries >= ENTRY_LIMIT then return false end
        n_entries = n_entries + 1
        list[n_entries] = entry
        return true
    end

    -- 文字・数・真偽だけを残した引数の写し（描画リストに入れる）。
    local function plain_args(...)
        local out = {}
        for i = 1, select("#", ...) do
            local v = (select(i, ...))
            local kind = type(v)
            if kind == "number" or kind == "string" or kind == "boolean" then out[i] = v else out[i] = "" end
        end
        return out
    end

    -- 数だけを残した引数の写し（drawpoly の数の並び。数でない物は nil、33個まで）。
    local function plain_numbers(...)
        local count = select("#", ...)
        if count > 33 then count = 33 end
        local out = {n = count}
        for i = 1, count do out[i] = tonumber((select(i, ...))) end
        return table.unpack(out, 1, count)
    end
    local concat = table.concat
    -- 行の中身が数（か数に読める文字）だけかを調べる。string.pack の "n" は数でない値で誤りになり、数を文字に
    -- 書き直さないので、table.concat で調べるより速い（球体の 2500 行×32 個で 20ms ほど違う）。行が表でなければ偽。
    local unpack_row, pack = table.unpack, string.pack
    local pack_formats = {}
    local function numbers_only(row, size)
        if type(row) ~= "table" then return false end
        local format = pack_formats[size]
        if not format then format = string.rep("n", size); pack_formats[size] = format end
        -- 名前の鍵などほかの中身のある行（自分を指す表など）は Godot へ渡さない。
        if not raw_pcall(pack, format, unpack_row(row, 1, size)) then return false end
        local ok, extra = raw_pcall(next, row, size)
        return ok and extra == nil
    end

    -- 名前つきバッファが使えるか（cache は 16 個まで）。
    local function usable(name)
        local cache = string.match(name, "^cache:(.+)$")
        if cache == nil then return true end
        if cache_names[cache] then return true end
        if cache_count >= 16 then return false end
        cache_names[cache] = true
        cache_count = cache_count + 1
        -- 画素の関数のバッファ番号（3〜18）。
        slot_of[name] = 2 + cache_count
        slot_name[2 + cache_count] = name
        return true
    end

    function o.setoption(name, a, b, c)
        name = tostring(name)
        if name == "drawtarget" then
            local plain = type(a) == "string" and long_names[string.lower(a)] or nil
            if plain == "frm" then
                target = "frm"
            elseif plain == "tmp" then
                target = "tmp"
                if a ~= nil and type(b) == "number" and type(c) == "number" then
                    tmp_exists = true
                    local tw, th = clamp(floor(b), 1, 4096), clamp(floor(c), 1, 4096)
                    bsize.tmp = {tw, th}
                    add_entry({op = "clear", buf = "tmp", w = tw, h = th})
                    px_reset(2, {"clear", tw, th, -1})
                end
            end
            refresh()
        elseif name == "blend" or name == "culling" or name == "billboard" or name == "sampler" or name == "focus_mode" then
            opts[name] = a
            refresh()
        elseif name == "draw_state" then
            opts.draw_state = truthy(a)
        elseif name == "camera_param" then
            if type(a) ~= "table" then return end
            if not cam_now then opts.camera_param = a; return end
            -- 数でない・無限の項目だけ無視する。
            for key in pairs(cam_now) do
                local v = a[key]
                if type(v) == "number" and v == v and v ~= huge and v ~= -huge then cam_now[key] = v end
            end
            cam_written = true
        end
        -- camera_focus と知らない名前は何もしない。
    end

    function o.getoption(name)
        if name == "drawtarget" then return target == "tmp" and "tempbuffer" or "framebuffer" end
        if name == "blend" then return opts.blend or 0 end
        if name == "billboard" then return opts.billboard or 0 end
        if name == "culling" then return opts.culling or false end
        if name == "sampler" then return opts.sampler end
        if name == "focus_mode" then return opts.focus_mode end
        if name == "draw_state" then
            -- frm に描く命令がすでにあれば真（まだ調べていない分だけ数える）。
            while not drew_frm and scanned < n_entries do
                scanned = scanned + 1
                local e = list[scanned]
                if (e[1] == "d" or e[1] == "p" or e[1] == "q") and e[2].to == "frm" then drew_frm = true end
            end
            return opts.draw_state or drew_frm
        end
        if name == "multi_object" then return in_multi end
        if name == "enable_camera" or name == "clipping_upper_object" then return option_values[name] == true end
        if name == "camera_param" then
            if cam_now then return copy(cam_now) end
            return opts.camera_param or
                {x = 0, y = 0, z = -1000, tx = 0, ty = 0, tz = 0, ux = 0, uy = 1, uz = 0, rx = 0, ry = 0, rz = 0, d = 1000}
        end
        if name == "track_mode" or name == "camera_mode" then return 0 end
        if name == "section_num" then return 1 end
        if name == "script_name" then return "" end
        if name == "gui" or name == "enable_group" or name == "clipping_object" then return false end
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

    local effects = {}

    -- obj.draw(ox, oy, oz, zoom, alpha, rx, ry, rz)：描く命令を1つ記録する（命令数を節約するため引数はそのまま入れる）。
    -- 呼んだ時の obj の値は、値が変わった時だけ写しを取って使い回す。
    local snap
    function o.draw(...)
        if n_draws >= DRAW_CAP then return end
        if pany then px_before_draw() end
        n_draws = n_draws + 1
        n_entries = n_entries + 1
        if cfg.to == "frm" then frm_n = frm_n + 1 end
        if dirty then
            snap = {number_of(t.ox), number_of(t.oy), number_of(t.oz), number_of(t.rx), number_of(t.ry), number_of(t.rz),
                number_of(t.cx), number_of(t.cy), number_of(t.cz), number_of(t.zoom, 1), number_of(t.alpha, 1)}
            dirty = false
        end
        -- 引数は8個までを数に直して入れる（表や関数を渡されても Godot へはそのまま渡さない）。
        local a1, a2, a3, a4, a5, a6, a7, a8 = ...
        list[n_entries] = {"d", cfg, snap, tonumber(a1), tonumber(a2), tonumber(a3), tonumber(a4), tonumber(a5),
            tonumber(a6), tonumber(a7), tonumber(a8)}
    end

    -- obj.drawpoly：表の形は引数で見分ける。数が多い表は先頭だけ切り出し、細かい検査は Godot 側でする。
    function o.drawpoly(first, ...)
        if n_entries >= ENTRY_LIMIT then return end
        if pany then px_before_draw() end
        local entry
        if type(first) == "table" then
            local rows = #first
            if rows == 0 then return end
            local head = first[1]
            local size = type(head) == "table" and #head or 0
            local keep, corners, over = 0, 4, false
            if size == 20 or size == 32 or size == 28 or size == 40 then
                keep = rows
                if keep > quads_left then keep = quads_left; over = true end
                quads_left = quads_left - keep
            elseif size == 5 or size == 8 or size == 7 or size == 10 then
                corners = (...) == 3 and 3 or 4
                keep = rows // corners
                if corners == 3 then
                    if keep > tris_left then keep = tris_left; over = true end
                    tris_left = tris_left - keep
                else
                    if keep > quads_left then keep = quads_left; over = true end
                    quads_left = quads_left - keep
                end
                keep = keep * corners
            else
                return
            end
            if keep <= 0 then return end
            -- 行の長さが先頭と同じで、中身が数（数に読める文字を含む）だけの行だけを使う（ほかの形の行は飛ばす）。
            -- 大きすぎる行や循環する表を Godot へ渡さないため（numbers_only は数以外があると偽）。
            -- 命令数を節約するため、まず先頭から続く正しい行を数え、全部正しければ table.move で写す。
            local good = 0
            for i = 1, keep do
                local row = first[i]
                if not numbers_only(row, size) or row[size + 1] ~= nil then break end
                good = i
            end
            local rows_kept
            if good == keep then
                rows_kept = table.move(first, 1, good, 1, {})
            else
                -- 途中に別の形の行があるときだけ、1行ずつ選び直す（ほかの形の行は飛ばす）。
                rows_kept, good = {}, 0
                for i = 1, rows do
                    if good >= keep then break end
                    local row = first[i]
                    if numbers_only(row, size) and row[size + 1] == nil then
                        good = good + 1
                        rows_kept[good] = row
                    end
                end
            end
            if corners == 3 or corners == 4 and size <= 10 then
                for i = good - good % corners + 1, good do rows_kept[i] = nil end
                good = good - good % corners
            end
            if good <= 0 then return end
            entry = {"p", cfg, rows_kept, number_of(o.w), number_of(o.h), plain_numbers(...)}
        else
            if quads_left <= 0 then return end
            -- UV まで全部数で書いた呼び出し（星・雪のように何千回も呼ぶ形）は、直前の束に足す。
            -- 1回ずつ別の命令にすると、Godot 側で命令を1つずつ作り直すのが重い（1500 回で 30ms ほど）。
            local x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3, u0, v0, u1, v1, u2, v2, u3, v3, a = first, ...
            x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3 = tonumber(x0), tonumber(y0), tonumber(z0), tonumber(x1),
                tonumber(y1), tonumber(z1), tonumber(x2), tonumber(y2), tonumber(z2), tonumber(x3), tonumber(y3), tonumber(z3)
            u0, v0, u1, v1, u2, v2, u3, v3 = tonumber(u0), tonumber(v0), tonumber(u1), tonumber(v1), tonumber(u2),
                tonumber(v2), tonumber(u3), tonumber(v3)
            if x0 and y0 and z0 and x1 and y1 and z1 and x2 and y2 and z2 and x3 and y3 and z3
                    and u0 and v0 and u1 and v1 and u2 and v2 and u3 and v3 then
                local w, h = number_of(o.w), number_of(o.h)
                local last = list[n_entries]
                if last == nil or last ~= quad_batch or last[2] ~= cfg or last[3] ~= w or last[4] ~= h then
                    quad_batch, quad_n = {"q", cfg, w, h, {}, {}}, 0
                    n_entries = n_entries + 1
                    list[n_entries] = quad_batch
                end
                quads_left = quads_left - 1
                local d, k = quad_batch[5], quad_n * 20
                d[k + 1], d[k + 2], d[k + 3], d[k + 4], d[k + 5] = x0, y0, z0, u0, v0
                d[k + 6], d[k + 7], d[k + 8], d[k + 9], d[k + 10] = x1, y1, z1, u1, v1
                d[k + 11], d[k + 12], d[k + 13], d[k + 14], d[k + 15] = x2, y2, z2, u2, v2
                d[k + 16], d[k + 17], d[k + 18], d[k + 19], d[k + 20] = x3, y3, z3, u3, v3
                quad_n = quad_n + 1
                quad_batch[6][quad_n] = tonumber(a) or 1
                if cfg.to == "frm" then frm_n = frm_n + 1 end
                return
            end
            quads_left = quads_left - 1
            -- 命令数を節約するため、引数は表へ一度に入れてから数に直す（33 個より後ろは捨てる）。
            local count = select("#", ...) + 1
            entry = {"p", cfg, false, number_of(o.w), number_of(o.h), first, ...}
            if count > 33 then
                for i = 39, count + 5 do entry[i] = nil end
                count = 33
            end
            for i = 6, count + 5 do entry[i] = tonumber(entry[i]) end
        end
        n_entries = n_entries + 1
        list[n_entries] = entry
        if cfg.to == "frm" then frm_n = frm_n + 1 end
    end

    -- 物の画像を差し替えたことを記録する（新しい画像番号を付ける）。
    local function replace_image()
        img_count = img_count + 1
        cur_img = img_count
        obj_changed = true
        refresh()
        return cur_img
    end

    -- ---- 画素の関数（#2673 段階3a） ----
    -- バッファの大きさ（幅, 高さ）。まだ無いバッファは 0, 0。
    local function psize(idx)
        if idx == 0 then return floor(number_of(o.w)), floor(number_of(o.h)) end
        if idx == 1 then return 1920, 1080 end
        local s = bsize[slot_name[idx]]
        if s then return s[1], s[2] end
        return 0, 0
    end

    -- バッファを開く（下地を Godot 側に作らせる）。戻り値：1 CPU で作れた・2 前のコマの読み戻し・3 読み戻しがまだ無い・0 開けない。
    -- 2・3 のときは読み戻しの命令を出す（次のコマのために読み直し続ける）。
    -- frm（3d）は下の絵を読む物の枠（load("framebuffer") と共有、1コマ 4 個）が取れたときだけ開ける。
    local reads_n = 0
    local function px_open(idx)
        local st = popen[idx]
        if st then return st end
        local base = pbase[idx]
        if base == nil then return 0 end
        if idx == 1 then
            if n_entries >= ENTRY_LIMIT or not measure("frame", frame_key) then popen[1] = 0; return 0 end
            reads_frame = true
        end
        local w, h = psize(idx)
        if w < 1 or h < 1 then return 0 end
        pany = true
        hook_allowed = 7
        st = pixel_open(idx, base, w, h)
        popen[idx] = st
        if st == 2 or st == 3 then
            -- n は 1回の文の中の読み戻しの番号（0 から）。Godot 側の記憶の鍵と同じ数え方。
            add_entry({op = "readback", buf = slot_name[idx], w = w, h = h, n = reads_n})
            reads_n = reads_n + 1
        end
        return st
    end

    -- 差分を描画リストへ出す。文の途中（last が偽）は 1回の文で 16 回まで、かつ Godot 側で写しが上限に収まるときだけ。
    -- 出せなければ何もせず、書いた印は残るので文の最後にまとめて出る。
    local emits = 0
    local function px_emit(idx, last)
        if not last then
            if emits >= 16 then pixel_warn(2); return end
            local pic = pixel_snapshot(idx, false)
            if pic == 0 then pixel_warn(2); return end
            emits = emits + 1
            local w, h = psize(idx)
            local entry = {op = "pixels", buf = slot_name[idx], pic = pic, w = w, h = h}
            if idx == 0 then entry.prev = cur_img; entry.img = replace_image() end
            add_entry(entry)
            return
        end
        local w, h = psize(idx)
        local entry = {op = "pixels", buf = slot_name[idx], pic = pixel_snapshot(idx, true), w = w, h = h}
        if idx == 0 then entry.prev = cur_img; entry.img = replace_image() end
        add_entry(entry)
    end

    -- そのバッファに書いた所があれば差分を出す（そのバッファを読む命令の前に呼ぶ）。
    local function px_flush(idx)
        local st = popen[idx]
        if st and st > 0 and pixel_pending(idx) == 1 then px_emit(idx, false) end
    end

    -- 中身を丸ごと置き換える命令の後：下地の説明を替え、開いていた物は捨てる（書いた差分も捨てる）。
    px_reset = function(idx, base)
        pbase[idx] = base
        local st = popen[idx]
        if st ~= nil then
            if st > 0 then pixel_drop(idx) end
            popen[idx] = nil
        end
    end

    -- 描く命令の前：描く元の物の差分を出す。tmp に描くなら tmp の差分も出し、tmp の下地は GPU の絵になる。
    px_before_draw = function()
        px_flush(0)
        if target == "tmp" and pbase[2] ~= nil then
            px_flush(2)
            px_reset(2, GPU_BASE)
        end
    end

    -- 大きさを測る道具（Godot 側）を呼ぶ。1回の文で 256 回まで。測れなければ nil。
    local measure_calls = 0
    measure = function(kind, ...)
        if not asset_measure or measure_calls >= 256 then return nil end
        measure_calls = measure_calls + 1
        local m = asset_measure(kind, {...})
        if type(m) ~= "table" or type(m[1]) ~= "number" or m[1] <= 0 or m[2] <= 0 then return nil end
        return m
    end
    -- ---- obj.effect（#2673 段階4b）：効果の種類で道を分ける ----
    -- 前置き（描画リストが空・画素の関数なし・multiobject の外）の絵・写しの効果は effects へ。
    -- 途中の絵の効果は描画リストの "effect" の命令に（描き手が効果の鎖で、その位置の物の画像に掛ける）。
    -- 動きの効果は obj の値にその場で足す。無い効果は何もしない（名前ごとに1回ログ）。
    local effect_calls, effect_logged = 0, {}
    local function effect_log(key, text)
        if effect_logged[key] then return end
        effect_logged[key] = true
        log_line("@warn", text)
    end

    function o.effect(name, ...)
        if name == nil then effect_all = true; return end
        if chunk_at ~= 0 or not effect_of then return end
        if effect_calls >= 16 then
            effect_log("limit", "obj.effect は 1回の文で 16 回までです")
            return
        end
        effect_calls = effect_calls + 1
        local call = {tostring(name)}
        local args = table.pack(...)
        for i = 1, args.n do
            local v = args[i]
            local kind = type(v)
            if kind == "number" or kind == "string" or kind == "boolean" then call[i + 1] = v else call[i + 1] = "" end
        end
        local ow, oh = floor(number_of(o.w)), floor(number_of(o.h))
        local middle = n_entries > 0 or pany or in_multi
        local m = effect_of(call, ow, oh, number_of(o.time), number_of(o.totaltime), base_seed,
            number_of(o.ox), number_of(o.oy), middle and 1 or 0)
        if type(m) ~= "table" then return end
        local kind = m.kind
        if kind == "pose" then
            o.ox = o.ox + m.ox; o.oy = o.oy + m.oy; o.oz = o.oz + m.oz
            o.rx = o.rx + m.rx; o.ry = o.ry + m.ry; o.rz = o.rz + m.rz
            o.zoom = o.zoom * m.zoom; o.alpha = o.alpha * m.alpha
            o.sx = o.sx * m.sx; o.sy = o.sy * m.sy
        elseif kind == "copy" then
            if middle then
                effect_log("copy:" .. tostring(m.name), "obj.effect(" .. tostring(m.name) .. ") は描く途中では使えません（おおよそ）")
            else
                effects[#effects + 1] = call
            end
        elseif kind == "picture" then
            if m.skip then
                effect_log("size", "obj.effect(" .. tostring(m.name) .. ") は大きさが上限を超えるので掛けません")
                return
            end
            if not middle then
                effects[#effects + 1] = call
                o.w, o.h = m.w, m.h
                return
            end
            if n_entries >= ENTRY_LIMIT then return end
            px_flush(0)
            local prev = cur_img
            local entry = {op = "effect", call = call, prev = prev, w = m.w, h = m.h, w0 = ow, h0 = oh,
                t = number_of(o.time), len = number_of(o.totaltime)}
            entry.img = replace_image()
            add_entry(entry)
            px_reset(0, GPU_BASE)
            o.w, o.h = m.w, m.h
        else
            effect_log("none:" .. tostring(m.name), "obj.effect(" .. tostring(m.name) .. ") はこの作品では使えません")
        end
    end

    local figure_names = {["背景"] = true, ["円"] = true, ["四角形"] = true, ["三角形"] = true, ["五角形"] = true,
        ["六角形"] = true, ["星型"] = true, ["ハート"] = true}

    local load_kinds = {figure = "figure", image = "image", text = "text", ["text.layout"] = "text.layout",
        textlayout = "text.layout", movie = "movie", ["movie.frame"] = "movie.frame", ["movie.info"] = "movie.info",
        layer = "layer", before = "before", tempbuffer = "tempbuffer", framebuffer = "framebuffer"}
    local image_ext = {png = true, jpg = true, jpeg = true, webp = true, bmp = true, tga = true, svg = true}
    local movie_ext = {mp4 = true, webm = true, avi = true, mov = true, mkv = true, json = true}

    -- ---- 文字（#2673 段階2f） ----
    -- setfont で決めた書体の設定。1回の文の中だけ効く（文ごとに既定に戻る）。
    local font = {name = "", size = 34, deco = 0, c1 = 0xffffff, c2 = 0x000000, bold = false, italic = false,
        spacing = 0, line = 0}
    -- obj.setfont(名前, 大きさ[, 装飾, 色1, 色2, 太字, 斜体, 字間, 行間])：渡した値だけ変える。
    function o.setfont(name, size, deco, c1, c2, bold, italic, spacing, line)
        font.name = type(name) == "string" and string.sub(name, 1, 256) or ""
        -- 数は先に範囲へ収める（inf・nan・巨大な数でも & などで止まらない。nan は下限になる）。
        if type(size) == "number" then font.size = floor(clamp(size, 1, 4096) + 0.5) end
        if type(deco) == "number" then font.deco = floor(clamp(deco, 0, 6)) end
        if type(c1) == "number" then font.c1 = floor(clamp(c1, 0, 0xffffff)) end
        if type(c2) == "number" then font.c2 = floor(clamp(c2, 0, 0xffffff)) end
        if bold ~= nil then font.bold = truthy(bold) end
        if italic ~= nil then font.italic = truthy(italic) end
        if type(spacing) == "number" then font.spacing = clamp(spacing, -256, 256) end
        if type(line) == "number" then font.line = clamp(line, -1024, 1024) end
    end
    function o.getfont()
        return font.name, font.size, font.deco, font.c1, font.c2, font.bold, font.italic, font.spacing, font.line
    end

    -- load("text", 文字[, 速さ, 時間, 揃え]) と load("text.layout", …)。args は load の引数（文字から先）。
    -- 大きさは Godot 側の測る道具に聞く（Lua は絵を作らない）。text.layout は w, h（揃えがあれば cx, cy も）を返すだけ。
    local function load_text(kind, args)
        local text = args[1]
        if type(text) == "number" then text = tostring(text) end
        local is_layout = kind == "text.layout"
        if type(text) ~= "string" or text == "" then
            if is_layout then return 0, 0 end
            return false
        end
        if not is_layout and (option_values.text_object or n_entries >= ENTRY_LIMIT) then return false end
        if #text > 16384 then
            -- 文字の途中（UTF-8 の続きのバイト）で切らないよう、文字の頭まで戻る。
            local cut = 16384
            while cut > 0 do
                local b = string.byte(text, cut + 1)
                if b == nil or b < 0x80 or b >= 0xC0 then break end
                cut = cut - 1
            end
            text = string.sub(text, 1, cut)
        end
        -- 「時間 × 速さ」文字まで出す。速さが 0 か無ければ全部。
        local limit = -1
        local speed = type(args[2]) == "number" and args[2] or 0
        if speed > 0 then
            local at = type(args[3]) == "number" and args[3] or (tonumber(o.time) or 0)
            limit = clamp(floor(at * speed + 0.000001), 0, 1000000)
        end
        local align = type(args[4]) == "number" and clamp(floor(args[4]), 0, 17) or -1
        local packed = {text, font.size, font.deco, font.c1, font.c2, font.bold and 1 or 0, font.italic and 1 or 0,
            font.spacing, font.line, font.name, limit, align}
        local m = measure("text", table.unpack(packed, 1, 12))
        if not m then
            if is_layout then return 0, 0 end
            return false
        end
        local w, h = floor(m[1]), floor(m[2])
        if is_layout then
            if align >= 0 then return w, h, m[3], m[4] end
            return w, h
        end
        local id = replace_image()
        px_reset(0, GPU_BASE)
        o.w, o.h = w, h
        if align >= 0 then o.cx, o.cy = m[3], m[4] else o.cx, o.cy = 0, 0 end
        add_entry({op = "load", img = id, kind = "text", w = w, h = h, args = packed})
        return true
    end

    -- obj.load：種類を省いたときは最初の引数の形から推す。2a では描かず、記録だけ（大きさを測るのは 2e 以降）。
    function o.load(first, ...)
        local kind = type(first) == "string" and load_kinds[string.lower(first)] or nil
        local args
        if kind then
            args = plain_args(...)
        else
            args = plain_args(first, ...)
            if type(first) == "number" then
                kind = "layer"
            else
                local ext = string.match(tostring(first), "%.(%w+)$")
                ext = ext and string.lower(ext)
                if ext and image_ext[ext] then kind = "image"
                elseif ext and movie_ext[ext] then kind = "movie"
                else kind = "text" end
            end
        end
        -- 動画は作品のフォルダの中のコマ送り素材（JSON）だけ。読めない・本物の動画ファイルは 0 で、物の画像は変えない。
        if kind == "movie.frame" or kind == "movie.info" or kind == "movie" then
            if type(args[1]) ~= "string" then return 0 end
            local m = measure("movie", args[1])
            if not m or m[2] < 1 then return 0 end
            if kind == "movie.info" then return m[2], m[3], 1 end
            if n_entries >= ENTRY_LIMIT then return 0 end
            local at, index = tonumber(o.time) or 0, -1
            if kind == "movie" and type(args[2]) == "number" then at = args[2] end
            if kind == "movie.frame" and type(args[2]) == "number" then index = floor(clamp(args[2], 0, m[2] - 1)) end
            if at ~= at or at == huge or at == -huge then at = 0 end
            local id = replace_image()
            px_reset(0, {"movie", args[1], at, index})
            o.w, o.h = m[4], m[5]
            o.cx, o.cy = 0, 0
            add_entry({op = "load", img = id, kind = "movie", w = m[4], h = m[5], args = {args[1], at, index}})
            if kind == "movie" then return m[1] end
            return m[2]
        end
        if kind == "text" or kind == "text.layout" then return load_text(kind, args) end
        -- tmp の今の版（範囲を付けたらその部分。左上が原点の画素）。tmp がまだ無い・範囲が空なら false。
        local region
        if kind == "tempbuffer" then
            local s = bsize.tmp
            if not tmp_exists or s == nil then return false end
            local x0, y0, x1, y1 = 0, 0, s[1], s[2]
            local ax, ay, aw, ah = args[1], args[2], args[3], args[4]
            if type(ax) == "number" and type(ay) == "number" and type(aw) == "number" and type(ah) == "number" then
                x0, y0 = clamp(floor(ax), 0, s[1]), clamp(floor(ay), 0, s[2])
                x1, y1 = clamp(floor(ax) + floor(aw), 0, s[1]), clamp(floor(ay) + floor(ah), 0, s[2])
            end
            if x1 <= x0 or y1 <= y0 then return false end
            region = {x0, y0, x1 - x0, y1 - y0}
            if pany then px_flush(2) end
        end
        -- 下の絵：範囲（画面の画素、左上が原点）と「透明度を保つ」。読む物は1コマ 4 個まで（Godot 側が数える）。
        if kind == "framebuffer" then
            if n_entries >= ENTRY_LIMIT then return false end
            local got = measure("frame", frame_key)
            if not got then return false end
            local x0, y0, rw, rh, keep_at = 0, 0, 1920, 1080, 1
            local ax, ay, aw, ah = args[1], args[2], args[3], args[4]
            if type(ax) == "number" and type(ay) == "number" and type(aw) == "number" and type(ah) == "number" then
                x0, y0 = clamp(floor(ax), 0, 1919), clamp(floor(ay), 0, 1079)
                rw, rh = clamp(floor(aw), 0, 1920 - x0), clamp(floor(ah), 0, 1080 - y0)
                keep_at = 5
            end
            if rw < 1 or rh < 1 then return false end
            region = {x0, y0, rw, rh, truthy(args[keep_at]) and 1 or 0}
            reads_frame = true
        end
        -- ほかの段の物の出力の絵（舞台の大きさ）。自分の段・物の無い段は false。読む物は下の絵と同じ枠（1コマ 4 個）を使う。
        if kind == "layer" or kind == "before" then
            if n_entries >= ENTRY_LIMIT then return false end
            local target, after = args[1], truthy(args[2])
            if kind == "before" then target, after = layer_self - 1, true end
            if type(target) ~= "number" or target ~= target or target < 1 or target > 349524 then return false end
            target = floor(target)
            if target == layer_self or not layers_live[target] then return false end
            if not measure("frame", frame_key) then return false end
            if not measure("layer_slot", frame_key, target, after and 1 or 0) then return false end
            kind = "layer"
            region = {target, after and 1 or 0, 1920, 1080}
        end
        if n_entries >= ENTRY_LIMIT then return false end
        -- 画像・SVG の図形は先に大きさを測り、読めなければ false（物の画像は変えない）。
        local found
        if kind == "image" or (kind == "figure" and type(args[1]) == "string" and not figure_names[args[1]]) then
            if type(args[1]) ~= "string" then return false end
            found = measure("image", args[1])
            if not found then return false end
        elseif kind == "figure" and not figure_names[args[1]] then
            return false
        end
        local id = replace_image()
        local w, h = 0, 0
        if found then
            w, h = found[1], found[2]
            o.w, o.h = w, h
        end
        if region then
            args = region
            w, h = region[3], region[4]
            o.w, o.h = w, h
        end
        if kind == "figure" and figure_names[args[1]] then
            local size = clamp(args[3] or 100, 1, 4000)
            local aspect = clamp(args[6] or 0, -100, 100)
            w = size * (1 - (aspect > 0 and aspect or 0) / 100)
            h = size * (1 + (aspect < 0 and aspect or 0) / 100)
            w, h = floor(w + 0.5), floor(h + 0.5)
            if args[1] == "背景" then w, h = 1920, 1080 end
            if w < 1 then w = 1 end
            if h < 1 then h = 1 end
            o.w, o.h = w, h
        end
        o.cx, o.cy = 0, 0
        add_entry({op = "load", img = id, kind = kind, w = w, h = h, args = args})
        -- 画素の下地の説明：画像・SVG は読んだ画像、名前の図形は図形、ほかは GPU の絵。
        if kind == "image" or (kind == "figure" and not figure_names[args[1]]) then
            px_reset(0, {"image", args[1]})
        elseif kind == "figure" then
            px_reset(0, {"figure", args[1], args[2], args[3], args[4], args[5], args[6]})
        else
            px_reset(0, GPU_BASE)
        end
        return true
    end

    -- obj.copybuffer(先, 元)：描かずに、先の絵を元の絵に向けるという記録だけ。
    function o.copybuffer(dst, src)
        dst, src = buffer_name(dst), buffer_name(src, true)
        if dst == nil or src == nil or n_entries >= ENTRY_LIMIT then return false end
        -- 元の大きさ。まだ作っていない tmp・cache は元にできない。frm・image は 2h・2e で扱う（大きさは分からない）。
        local sw, sh
        if src == "frm" then
            -- 下の絵を元にする（先が frm の自分自身は意味が無いので false）。
            if dst == "frm" or not measure("frame", frame_key) then return false end
            sw, sh = 1920, 1080
            reads_frame = true
        elseif src == "obj" then
            sw, sh = o.w, o.h
        elseif bsize[src] then
            sw, sh = bsize[src][1], bsize[src][2]
        elseif src == "tmp" or string.sub(src, 1, 6) == "cache:" then
            return false
        end
        if not usable(dst) or not usable(src) then return false end
        local image_size
        if string.sub(src, 1, 6) == "image:" then
            image_size = measure("image", string.sub(src, 7))
            if not image_size then return false end
            sw, sh = image_size[1], image_size[2]
        end
        -- frm への書き込みは、元の大きさが画面と同じときだけ。
        if dst == "frm" and not (sw == 1920 and sh == 1080) then return false end
        -- 画素：元が開いていれば、先に元の差分を出す（描画リストの順を守る）。
        local sidx, didx = slot_of[src], slot_of[dst]
        local clone_src = false
        if sidx and pany and popen[sidx] and popen[sidx] > 0 then
            px_flush(sidx)
            clone_src = didx ~= sidx
        end
        local entry = {op = "copy", dst = dst, src = src}
        if sw then
            entry.w, entry.h = floor(sw), floor(sh)
            if dst == "obj" then
                o.w, o.h = sw, sh
            elseif dst ~= "frm" then
                bsize[dst] = {entry.w, entry.h}
            end
        end
        if string.sub(src, 1, 6) == "image:" then
            -- 画像は先に読み込みの命令を出し、その番号を使う。
            img_count = img_count + 1
            local id = img_count
            add_entry({op = "load", img = id, kind = "image", w = sw, h = sh, silent = true, args = {string.sub(src, 7)}})
            entry.img = id
            if dst == "obj" then
                cur_img, obj_changed = id, true
                refresh()
            end
        elseif dst == "obj" then
            entry.img = replace_image()
        end
        if dst == "tmp" then tmp_exists = true end
        add_entry(entry)
        if didx and didx ~= 1 and didx ~= sidx then
            local from = sidx and pbase[sidx]
            if not from and string.sub(src, 1, 6) == "image:" then from = {"image", string.sub(src, 7)} end
            px_reset(didx, from or GPU_BASE)
            if clone_src then
                if pixel_clone(didx, sidx) == 1 then popen[didx] = 1 else pbase[didx] = GPU_BASE end
            end
        end
        return true
    end

    -- obj.clearbuffer(先[, 色])・(先, 幅, 高さ[, 色])：色を省くと透明。
    function o.clearbuffer(dst, a, b, c)
        dst = buffer_name(dst)
        if dst == nil or string.sub(dst, 1, 6) == "image:" or n_entries >= ENTRY_LIMIT or not usable(dst) then return false end
        local entry = {op = "clear", buf = dst}
        local color = a
        local given_size = false
        if type(a) == "number" and type(b) == "number" then
            color = c
            given_size = dst ~= "frm"
            if dst ~= "frm" then
                entry.w, entry.h = clamp(floor(a), 1, 4096), clamp(floor(b), 1, 4096)
            end
        end
        if type(color) == "number" then entry.color = floor(color) & 0xffffff end
        -- 大きさ：渡されたもの、無ければ今の大きさ、まだ無い tmp・cache は物の画像の大きさ。
        if dst ~= "frm" then
            if not entry.w then
                local s = bsize[dst]
                if dst == "obj" or s == nil then
                    entry.w, entry.h = clamp(floor(o.w), 1, 4096), clamp(floor(o.h), 1, 4096)
                else
                    entry.w, entry.h = s[1], s[2]
                end
            end
            if dst ~= "obj" then bsize[dst] = {entry.w, entry.h} end
        end
        if dst == "obj" then
            entry.img = replace_image()
            if given_size then o.w, o.h = entry.w, entry.h end
        elseif dst == "tmp" then
            tmp_exists = true
        end
        add_entry(entry)
        if dst ~= "frm" then px_reset(slot_of[dst], {"clear", entry.w, entry.h, entry.color or -1}) end
        return true
    end

    -- ---- obj.multiobject：個別オブジェクトとして何回も描く（#2673 段階2g） ----
    -- 関数を 0 から 数−1 まで呼ぶ。毎回、呼ぶ前の obj の値と物の画像を覚え、呼んだ後にその時の物を1回 frm に描き、
    -- 覚えた値へ戻す（関数の中で自分で frm に描いたときは描き足さない）。時間のずらし（関数の戻り値）は使わない。
    function o.multiobject(count, fn)
        if type(fn) ~= "function" or in_multi then return end
        hook_allowed = 7
        count = floor(clamp(count, 0, 4096))
        if pany then px_flush(0) end
        local old_index, old_num = o.index, o.num
        local old_target, old_img = target, cur_img
        in_multi = true
        local failure
        for i = 0, count - 1 do
            -- 呼ぶ前の値を覚える（命令数を節約するため、裏の表 t を直接読み書きする）。
            local ox, oy, oz, rx, ry, rz = t.ox, t.oy, t.oz, t.rx, t.ry, t.rz
            local zoom, alpha, cx, cy, cz = t.zoom, t.alpha, t.cx, t.cy, t.cz
            local aspect, sx, sy, w, h = o.aspect, o.sx, o.sy, o.w, o.h
            -- 画素：obj の下地の説明と開いているかを覚え、開いていれば今の中身を控え（19 番）に写す。
            local saved_base, saved_open, saved_ok = pbase[0], popen[0], false
            if saved_open and saved_open > 0 then saved_ok = pixel_clone(19, 0) == 1 end
            o.index, o.num = i, count
            -- 関数の中で frm に描いたかを、描く命令の数の増え方で調べる。
            local before = frm_n
            local ok, reason = raw_pcall(fn)
            if not ok then failure = reason end
            if ok and frm_n == before and target == "frm" then o.draw() end
            t.ox, t.oy, t.oz, t.rx, t.ry, t.rz = ox, oy, oz, rx, ry, rz
            t.zoom, t.alpha, t.cx, t.cy, t.cz = zoom, alpha, cx, cy, cz
            dirty = true
            o.aspect, o.sx, o.sy, o.w, o.h = aspect, sx, sy, w, h
            if pany then
                -- 画素も呼ぶ前へ戻す（中で開いた物は捨てる。控えに写せなかったときは GPU の絵から読み直す）。
                local now_open = popen[0]
                pbase[0], popen[0] = saved_base, saved_open
                if saved_open and saved_open > 0 then
                    if not (saved_ok and pixel_clone(0, 19) == 1) then
                        pixel_drop(0)
                        pbase[0], popen[0] = GPU_BASE, nil
                    end
                elseif now_open and now_open > 0 then
                    pixel_drop(0)
                end
            end
            if failure ~= nil then break end
            if cur_img ~= old_img then cur_img = old_img; refresh() end
        end
        in_multi = false
        o.index, o.num = old_index, old_num
        cur_img, target = old_img, old_target
        refresh()
        if failure ~= nil then error(failure, 0) end
    end

    -- ---- obj.mes：テキストの物の本文の <?…?> の位置に文字を足す（#2673 段階2g） ----
    -- Godot 側は本文のかたまりごとに __chunk(番号) を呼んでから文を動かす。mes は今のかたまりの出力に足す。
    local mes_text, mes_bytes = {}, 0
    function o.mes(text)
        if chunk_at == 0 then return end
        if type(text) == "number" then text = tostring(text) end
        if type(text) ~= "string" or mes_bytes + #text > 65536 then return end
        mes_bytes = mes_bytes + #text
        local key = tostring(chunk_at)
        mes_text[key] = (mes_text[key] or "") .. text
    end
    local function set_chunk(i) chunk_at = floor(number_of(i)) end

    -- ---- 画素の関数（getpixel・putpixel・copypixel・pixeloption、#2673 段階3a） ----
    local pt_names = {col = 1, rgb = 2, yc = 3}
    local pbuf_names = {object = 0, obj = 0, framebuffer = 1, frm = 1}
    -- obj.pixeloption(名前, 値)：1回の文の中だけ覚える。知らない名前・値は何もしない。
    function o.pixeloption(name, value)
        if name == "type" then
            pt = pt_names[value] or pt
        elseif name == "get" then
            pget = pbuf_names[value] or pget
        elseif name == "put" then
            pput = pbuf_names[value] or pput
        elseif name == "blend" then
            if value == nil then
                pblend = -1
            elseif type(value) == "number" and value >= 0 and value <= 3 then
                pblend = floor(value)
            end
        end
    end

    -- 開いていない物を開いてから読む（開けなければ 0）。
    local function slow_read(idx, x, y)
        if px_open(idx) == 0 then return 0 end
        return pixel_read(idx, x, y)
    end

    -- 命令数を節約するため、ふだんの道（col・開いている）を一番短くしてある（1画素 90 命令以下の約束）。
    local yc_scale = 4096 / 255
    function o.getpixel(x, y, ty)
        if y == nil then return psize(pget) end
        local v = pixel_read(pget, x, y)
        if v < 0 then v = slow_read(pget, x, y) end
        local a = v >> 24
        ty = pt_names[ty] or pt
        if ty == 1 then
            if a == 0 then return 0, 0 end
            return v & 0xffffff, a / 255
        end
        if a == 0 then return 0, 0, 0, 0 end
        local r, g, b = (v >> 16) & 255, (v >> 8) & 255, v & 255
        if ty == 2 then return r, g, b, a end
        return floor((0.299 * r + 0.587 * g + 0.114 * b) * yc_scale + 0.5),
            floor((-0.168736 * r - 0.331264 * g + 0.5 * b) * yc_scale + 0.5),
            floor((0.5 * r - 0.418688 * g - 0.081312 * b) * yc_scale + 0.5), floor(a * 4096 / 255 + 0.5)
    end

    function o.putpixel(x, y, a1, a2, a3, a4)
        if y == nil then return psize(pput) end
        if pixel_put(pput, x, y, pt, a1, a2, a3, a4, pblend) < 0 then
            if px_open(pput) == 0 then return end
            pixel_put(pput, x, y, pt, a1, a2, a3, a4, pblend)
        end
    end

    function o.copypixel(dx, dy, sx, sy)
        if pixel_copy(pput, dx, dy, pget, sx, sy, pblend) < 0 then
            if px_open(pput) == 0 or px_open(pget) == 0 then return end
            pixel_copy(pput, dx, dy, pget, sx, sy, pblend)
        end
    end

    -- ---- 輪郭の座標（outline.get、#2673 段階7） ----
    -- loops, n = outline.get(しきい値, 粗さ)：今の物の絵の、不透明な所を囲む線。
    -- loops[i] は {{x=, y=}, …}（絵の中心が 0,0）。1回の文で 4 回まで。
    local outline_calls = 0
    local outline_api = {get = function(threshold, tolerance)
        local out = {}
        outline_calls = outline_calls + 1
        if outline_calls == 5 then pixel_outline(-1) end
        if outline_calls > 4 or px_open(0) == 0 then return out, 0 end
        local loops = pixel_outline(0, threshold, tolerance)
        for i = 1, #loops do
            local flat, points = loops[i], {}
            for j = 1, #flat - 1, 2 do points[#points + 1] = {x = flat[j], y = flat[j + 1]} end
            out[i] = points
        end
        return out, #out
    end}

    -- ---- 受け渡し札（getpixeldata・putpixeldata、#2673 段階3e） ----
    -- 札は中身の見えない表（__metatable で守る）。本物の札だけを tokens（弱い鍵の表）に覚え、番号は Godot 側の写しを指す。
    -- 文を動かすたびに作り直すので、文をまたぐと無効。自分で作った表・知らない表は false。
    local token_meta = {__metatable = "locked"}
    local tokens = setmetatable({}, {__mode = "k"})
    local data_formats = {rgba = 0, bgra = 1}
    local function data_index(name)
        local plain = buffer_name(name)
        if plain == nil or string.sub(plain, 1, 6) == "image:" then return nil end
        return plain, slot_of[plain]
    end

    function o.getpixeldata(name, format)
        local plain, idx = data_index(name)
        if idx == nil then return nil, 0, 0 end
        if px_open(idx) == 0 then return nil, 0, 0 end
        local got = pixel_data_get(idx, data_formats[format] or 0)
        if got == 0 then return nil, 0, 0 end
        local token = setmetatable({}, token_meta)
        tokens[token] = got & 255
        return token, (got >> 8) & 0xffff, (got >> 24) & 0xffff
    end

    function o.putpixeldata(name, token, w, h, format)
        local plain = data_index(name)
        local id = type(token) == "table" and tokens[token]
        if not id or plain == nil or not usable(plain) or n_entries >= ENTRY_LIMIT - 2 then return false end
        local idx = slot_of[plain]
        hook_allowed = 7
        local got = pixel_data_put(idx, id, w, h, data_formats[format] or 0)
        if got == 0 then return false end
        pany = true
        local nw, nh = got & 0xffff, (got >> 16) & 0xffff
        if idx ~= 1 then
            -- clearbuffer と同じ記録（透明の新しい中身）。差分（全部の画素）は、読む前か文の最後に px_flush・px_emit が出す。
            local entry = {op = "clear", buf = plain, w = nw, h = nh}
            if idx == 0 then
                entry.img = replace_image()
                o.w, o.h = nw, nh
            else
                bsize[plain] = {nw, nh}
                if idx == 2 then tmp_exists = true end
            end
            add_entry(entry)
            pbase[idx] = {"clear", nw, nh, -1}
        end
        popen[idx] = 1
        return true
    end

    -- obj.module（.mod2 の部品）は作らない。nil を返し、物ごとに1回ログ。
    function o.module(name)
        script_module_note(tostring(option_values.object_key or ""), string.sub(tostring(name), 1, 128))
        return nil
    end

    o.filter = noop

    -- n, rate[, buf] = obj.getaudio(buf, file, type, size)。引数がおかしい時は 0, 0。1回の文で 8 回まで。
    local audio_calls = 0
    function o.getaudio(buf, file, kind, size)
        if buf ~= nil and type(buf) ~= "table" then return 0, 0 end
        if type(file) ~= "string" or #file > 1024 or type(kind) ~= "string" or #kind > 32 then return 0, 0 end
        if size == nil then size = false elseif type(size) ~= "number" then return 0, 0 end
        if audio_calls >= 8 then return 0, 0 end
        audio_calls = audio_calls + 1
        local info = script_audio(file, kind, size, state.time, tostring(option_values.object_key or ""))
        local n = info.n
        if n == 0 then return 0, 0 end
        if buf == nil then return n, info.rate, info.data end
        move_values(info.data, 1, n, 1, buf)
        return n, info.rate
    end

    -- ---- obj.pixelshader(名前, 出力, 入力, 定数, 合成, サンプラー)（#2673 段階6d） ----
    -- 描画リストに "shader" の命令を足すだけ。掛けたら true。1回の文で 16 回まで。テキストの <?…?> の中では何もしない。
    local shader_calls = 0
    local shader_blends = {copy = true, mask = true, draw = true, add = true}

    -- 入力・出力の名前と今の大きさ。まだ無いバッファは nil。frm は下の絵を読む枠が要る。
    local function shader_buffer(name)
        local plain = buffer_name(name)
        if plain == nil then return nil end
        if plain == "obj" then return plain, floor(number_of(o.w)), floor(number_of(o.h)) end
        if plain == "frm" then
            if not measure("frame", frame_key) then return nil end
            return plain, 1920, 1080
        end
        local size = bsize[plain]
        if not size or not usable(plain) then return nil end
        return plain, size[1], size[2]
    end

    -- request：掛けてよいかを聞く Godot の関数（pixelshader と computeshader で知らせる文が違う）。
    local function run_shader(request, name, target, resource, constants, blend, sampler)
        if chunk_at ~= 0 or option_values.no_pixels or shader_calls >= 16 or n_entries >= ENTRY_LIMIT - 2 then
            return false
        end
        if type(name) ~= "string" or #name > 256 then return false end
        hook_allowed = 7
        local buf, tw, th = shader_buffer(target)
        if buf == nil or tw < 1 or th < 1 then return false end
        local names = {}
        if type(resource) == "string" then
            names[1] = resource
        elseif type(resource) == "table" then
            if #resource > 4 then return false end
            for i = 1, #resource do names[i] = resource[i] end
        elseif resource ~= nil then
            return false
        end
        local inputs = {}
        for i = 1, #names do
            if type(names[i]) == "string" and string.lower(names[i]) == "random" then
                inputs[i] = {buf = "random", w = 256, h = 256}
            else
                local plain, w, h = shader_buffer(names[i])
                if plain == nil or w < 1 or h < 1 then return false end
                inputs[i] = {buf = plain, w = w, h = h}
            end
        end
        local numbers = {}
        if type(constants) == "table" then
            for i = 1, math.min(#constants, 256) do numbers[i] = number_of(constants[i]) end
        end
        local job = request(name, type(sampler) == "string" and string.lower(sampler) or "clamp", numbers, tw, th)
        if job == 0 then return false end
        shader_calls = shader_calls + 1
        -- 書いた画素の差分を先に出す（入力と出力）。
        for i = 1, #inputs do
            local idx = slot_of[inputs[i].buf]
            if idx then px_flush(idx) end
        end
        px_flush(slot_of[buf])
        for i = 1, #inputs do
            if inputs[i].buf == "obj" then inputs[i].img = cur_img end
            if inputs[i].buf == "frm" then reads_frame = true end
        end
        blend = type(blend) == "string" and string.lower(blend) or "copy"
        local entry = {op = "shader", buf = buf, w = tw, h = th, res = inputs, job = job,
            blend = shader_blends[blend] and blend or "copy"}
        if buf == "obj" then
            entry.prev = cur_img
            entry.img = replace_image()
        elseif buf == "tmp" then
            tmp_exists = true
        elseif buf == "frm" then
            reads_frame = true
        end
        add_entry(entry)
        -- 出力の中身は GPU にしか無くなる。
        px_reset(slot_of[buf], GPU_BASE)
        return true
    end

    function o.pixelshader(name, target, resource, constants, blend, sampler)
        return run_shader(script_shader, name, target, resource, constants, blend, sampler)
    end

    -- ---- obj.computeshader(名前, 出力, 入力, 定数, 数X, 数Y, 数Z, サンプラー)（#2673 段階6e） ----
    -- 同じ名前の shader@ を、最初の出力へ pixelshader（合成は copy）と同じように掛ける。数X・Y・Z は読み飛ばす。
    -- 出力が2つ以上の時、2つ目からは変えない。守りと 1回の文の 16 回は pixelshader と同じものを通る。
    function o.computeshader(name, target, resource, constants, count_x, count_y, count_z, sampler)
        if type(target) == "table" then target = target[1] end
        return run_shader(script_compute, name, target, resource, constants, "copy", sampler)
    end

    -- テキストの <?…?> の中では画素の関数は何もしない（0 の並びを返す）。
    if option_values.no_pixels then
        local function zeros() return 0, 0, 0, 0 end
        o.pixeloption, o.getpixel, o.putpixel, o.copypixel = noop, zeros, noop, noop
        o.getpixeldata = function() return nil, 0, 0 end
        o.putpixeldata = function() return false end
        outline_api.get = function() return {}, 0 end
    end

    -- カメラ制御の帯には物の絵が無い。描く・読み込む・効果・画素・shader は何もしない。
    if cam_now then
        local function no() return false end
        local function zeros() return 0, 0, 0, 0 end
        o.draw, o.drawpoly, o.effect, o.pixelshader, o.computeshader = noop, noop, noop, no, no
        o.load, o.copybuffer, o.clearbuffer, o.putpixeldata = no, no, no, no
        o.pixeloption, o.getpixel, o.putpixel, o.copypixel = noop, zeros, noop, noop
        o.getpixeldata = function() return nil, 0, 0 end
        outline_api.get = function() return {}, 0 end
    end

    local sounds = {}
    local environment = setmetatable({obj = o, rand = o.rand, rand1 = o.rand1, mes = o.mes, __chunk = set_chunk,
        input = input_api, sound = make_sound(sounds), outline = outline_api},
        {__index = library, __metatable = false})
    -- ---- require("名前")（#2673 段階6a）：作品のフォルダの scripts/名前.lua を、この文と同じ囲いで動かす ----
    -- 1回の文の中で同じ名前は1回だけ動かす。部品は 32 個・合計 256 KiB・入れ子 8 段まで。命令数は本体と合計。
    local modules, module_failed, loading = {}, {}, {}
    local depth, module_count, module_bytes, asks = 0, 0, 0, 0
    environment.require = function(name)
        if type(name) ~= "string" or #name > 512 or string.find(name, "%c") then
            error("require の名前が使えません", 0)
        end
        if modules[name] ~= nil then return modules[name] end
        if module_failed[name] then error(module_failed[name], 0) end
        if loading[name] then error("require が循環しています：" .. name, 0) end
        if depth >= 8 then error("require の入れ子は 8 段までです", 0) end
        if module_count >= 32 then error("require は1回の文で 32 個までです", 0) end
        if asks >= 64 then error("require の呼び出しが多すぎます", 0) end
        asks = asks + 1
        -- まず鍵だけ聞き、翻訳を覚えていない時だけ文字をもらう（毎回 64 KiB まで写さないように）。
        local info = script_module(name, false)
        local problem = info.problem
        local module_chunk
        if not problem then
            if module_bytes + info.size > 262144 then error("require の合計は 256 KiB までです", 0) end
            module_chunk = module_chunks[info.key]
            if not module_chunk then
                info = script_module(name, true)
                problem = info.problem
                -- 書き換えた直後は2回目に読み直した中身なので、大きさをもう一度数える。
                if not problem and module_bytes + info.size > 262144 then error("require の合計は 256 KiB までです", 0) end
            end
            if not module_chunk and not problem then
                module_chunk, problem = load(info.source, "@" .. name, "t", environment)
                if module_chunk then
                    if module_chunk_count >= 64 then module_chunks, module_chunk_count = {}, 0 end
                    module_chunks[info.key] = module_chunk
                    module_chunk_count = module_chunk_count + 1
                end
            end
        end
        if problem then
            module_failed[name] = problem
            error(problem, 0)
        end
        module_count = module_count + 1
        module_bytes = module_bytes + info.size
        set_environment(module_chunk, 1, environment)
        depth = depth + 1
        loading[name] = true
        local ok, value = raw_pcall(module_chunk, name)
        loading[name] = nil
        depth = depth - 1
        if over_limit then error(LIMIT_MESSAGE, 0) end
        if not ok then error(value, 0) end
        if value == nil then value = true end
        modules[name] = value
        return value
    end
    -- 頭書き（--track@ など）の既定値を、文の変数として入れる。
    for name, value in pairs(vars) do
        if type(name) == "string" and name ~= "obj" then environment[name] = value end
    end
    -- ---- obj.setanchor（#2673 段階5e）：点の座標を変数に入れ、下見に出す点を記録する ----
    -- 1回の呼び出しで 64 点、1回の文で 16 回・合計 256 点まで。
    local anchors, anchor_at = {}, {}
    local anchor_calls, anchor_points, anchor_over = 0, 0, false
    local anchor_saved = anchor_info["saved"] or {}
    local anchor_flags = {inout = true, xyz = true, screen = true, small = true, snap = true, target = true}
    local anchor_lines = {line = true, loop = true, star = true, arm = true}
    local anchor_reserved = {obj = true, rand = true, rand1 = true, mes = true, __chunk = true, require = true,
        input = true, sound = true, outline = true}

    local function finite(v)
        return type(v) == "number" and v == v and v ~= huge and v ~= -huge
    end

    -- 表 t の先頭から need 個の数の写し。exact なら個数がちょうどのときだけ。
    local function anchor_numbers(t, need, exact)
        if type(t) ~= "table" or (exact and #t ~= need) then return nil end
        local out = {}
        for i = 1, need do
            local v = t[i]
            if not finite(v) then return nil end
            out[i] = v
        end
        return out
    end

    -- 名前と数の後ろの引数。知らない文字は読み飛ばす。
    local function anchor_options(args)
        local opt = {line = "", offset = {0, 0, 0}}
        local i = 1
        while i <= args.n do
            local a = args[i]
            if type(a) == "table" then
                opt.coords = a
            elseif anchor_lines[a] then
                opt.line = a
            elseif anchor_flags[a] then
                opt[a] = true
            elseif a == "mesh" and finite(args[i + 1]) and finite(args[i + 2]) then
                opt.mesh = {floor(clamp(args[i + 1], 1, 64)), floor(clamp(args[i + 2], 1, 64))}
                i = i + 2
            elseif (a == "color" or a == "rgba") and finite(args[i + 1]) then
                opt.color = floor(clamp(args[i + 1], 0, 0xffffffff)) & 0xffffffff
                opt.rgba = a == "rgba"
                i = i + 1
            elseif a == "offset" or a == "offset.xyz" then
                local count = a == "offset" and 2 or 3
                for k = 1, count do
                    if finite(args[i + k]) then opt.offset[k] = args[i + k] end
                end
                i = i + count
            end
            i = i + 1
        end
        return opt
    end

    -- 座標がまだ無いときの位置：1個なら中心、2個以上なら中心を囲む円の上（上から時計回り）。
    local function anchor_auto(n, stride)
        local out = {}
        local radius = math.max(math.min(number_of(o.w), number_of(o.h)) / 2, 50)
        for i = 0, n - 1 do
            local x, y = 0, 0
            if n > 1 then
                local angle = math.pi * (2 * i / n - 0.5)
                x = floor(math.cos(angle) * radius * 100 + 0.5) / 100
                y = floor(math.sin(angle) * radius * 100 + 0.5) / 100
            end
            out[#out + 1] = x
            out[#out + 1] = y
            if stride == 3 then out[#out + 1] = 0 end
        end
        return out
    end

    -- つまみ（--track@ か旧形式）の点1つ。list は {名前, 値} の並びから選んだもの。
    local function anchor_sliders(list)
        local keys, points = {}, {}
        for i = 1, #list do
            keys[i] = list[i][1]
            points[i] = number_of(list[i][2])
        end
        return keys, points
    end

    function o.setanchor(name, count, ...)
        if not finite(count) then return nil end
        local by_table = type(name) == "table"
        if not by_table and type(name) ~= "string" then return nil end
        -- 名前は 256 字まで（"a,b" の形も含む。長い文字の空白取りで重くならないように）
        if not by_table and #name > 256 then return 0 end
        local opt = anchor_options(table.pack(...))
        local stride = opt.xyz and 3 or 2
        local record_name, keys, source, points, n = "", {}, "fixed", nil, 1
        local variable = false
        if name == "track" then
            local list = anchor_info["legacy"] or {}
            if #list == 0 then list = anchor_info["tracks"] or {} end
            if #list < stride then return 0 end
            record_name, source = "track", "sliders"
            keys, points = anchor_sliders({list[1], list[2], stride == 3 and list[3] or nil})
        elseif not by_table and string.find(name, ",", 1, true) then
            local known = {}
            for _, pair in ipairs(anchor_info["tracks"] or {}) do known[pair[1]] = pair end
            local list = {}
            for part in string.gmatch(name, "[^,]+") do
                local pair = known[string.match(part, "^%s*(.-)%s*$")]
                if pair == nil or #list >= 3 then return 0 end
                list[#list + 1] = pair
            end
            if #list < 2 then return 0 end
            record_name, source, stride = name, "sliders", #list
            keys, points = anchor_sliders(list)
        else
            if not by_table then
                if not string.match(name, "^[%a_][%w_]*$") or #name > 256 or anchor_reserved[name]
                    or library[name] ~= nil then return 0 end
                variable = true
                record_name, keys, source = name, {name}, "table"
            end
            n = floor(clamp(count, 0, 100000))
            if by_table then n = math.min(n, #name // stride) end
            if n < 1 then return 0 end
        end
        if anchor_calls >= 16 or anchor_points >= 256 then
            anchor_over = true
            return 0
        end
        local allowed = math.min(64, 256 - anchor_points)
        if n > allowed then
            n = allowed
            anchor_over = true
        end
        if by_table then
            points = anchor_numbers(name, n * stride, false)
            if points == nil then return 0 end
        elseif variable then
            local need = n * stride
            points = anchor_numbers(anchor_saved[name], need, true)
                or anchor_numbers(rawget(environment, name), need, true)
                or anchor_numbers(opt.coords, need, true)
                or anchor_auto(n, stride)
            rawset(environment, name, table.move(points, 1, need, 1, {}))
        end
        anchor_calls = anchor_calls + 1
        anchor_points = anchor_points + n
        local record = {name = record_name, keys = keys, source = source, stride = stride, points = points,
            line = opt.line, mesh = opt.mesh, inout = opt.inout or false, color = opt.color, rgba = opt.rgba,
            screen = opt.screen or false, small = opt.small or false, offset = opt.offset, snap = opt.snap or false,
            target = opt.target or false}
        local at = record_name ~= "" and anchor_at[record_name] or #anchors + 1
        anchors[at] = record
        if record_name ~= "" then anchor_at[record_name] = at end
        return n
    end
    -- テキストの <?…?> の中では何もしない。
    if option_values.no_pixels or cam_now then o.setanchor = noop end

    set_environment(chunk, 1, environment)
    over_limit = false
    -- 命令数の上限。30万命令ごとに合図を受け、ふだんは1回目（30万）で止める。draw を 4096 回（記録の上限）呼ぶ文が
    -- 収まる量（#2673 2a）。multiobject・画素の関数を使う文は 7回目（210万）まで許す（#2673 2g・3a）。
    -- 描く関数（draw・drawpoly）が書いてある文も 210万まで許す。AviUtl2 の標準スクリプトの星・雪・雨（drawpoly・draw を
    -- 千回以上）や球体・図形ワイプ（頂点の表を何千個も作ってから描く）が 30万を超えるため。
    -- 描かずに回り続ける文は今どおり 30万で止める（止まらない文で毎コマ重くならないように）。
    hook_count, hook_allowed = 0, drawing_scripts[id] and 7 or 1
    limit(function()
        hook_count = hook_count + 1
        if hook_count >= hook_allowed then over_limit = true; error(LIMIT_MESSAGE, 0) end
    end, "", 300000)
    local ok, reason = pcall(chunk)
    limit()
    if not ok then return {problem = tostring(reason), logs = logs, mes_text = mes_text, chunk_at = chunk_at} end
    -- 画素：文の最後に、obj に書いた所があれば差分を出す（写さずにそのまま渡す。tmp・cache は後で読まれないので出さない）。
    if pany and popen[0] and popen[0] > 0 and pixel_pending(0) == 1 then px_emit(0, true) end
    -- frm（3d）：書いた所があれば差分を出す（描く順は段階2h の「frm への書き込み→draw」のまま、物の出力の上に重ねる）。
    if pany and popen[1] and popen[1] > 0 and pixel_pending(1) == 1 then px_emit(1, true) end
    -- 描く命令の設定の表（cfg）と obj の写し（snap）は、前の命令と同じ表なら false にして渡す。
    -- Godot へ渡す時に表は命令ごとに作り直されるので、draw を千回呼ぶ文では同じ表を千回作ることになり重い。
    -- Godot 側（_finish_list）は false を「前と同じ」として読む。
    local prev_cfg, prev_snap
    for i = 1, n_entries do
        local e = list[i]
        local kind = e[1]
        if kind == "d" or kind == "p" or kind == "q" then
            if e[2] == prev_cfg then e[2] = false else prev_cfg = e[2] end
            if kind == "d" then
                if e[3] == prev_snap then e[3] = false else prev_snap = e[3] end
            end
        end
    end
    local result = {problem = "", mes_text = mes_text, chunk_at = chunk_at, effects = effects, list = list, logs = logs, obj_changed = obj_changed,
        effect_all = effect_all, reads_frame = reads_frame, option_draw_state = opts.draw_state and true or false, drew_frm = drew_frm,
        anchors = anchors, anchor_over = anchor_over, sounds = sounds}
    for _, name in ipairs({"ox", "oy", "oz", "rx", "ry", "rz", "zoom", "alpha", "cx", "cy", "cz", "sx", "sy"}) do
        local value = tonumber(o[name])
        if value == nil or value ~= value or value == huge or value == -huge then
            return {problem = "obj." .. name .. " が数ではありません", logs = logs}
        end
        result[name] = value
    end
    local aspect = tonumber(o.aspect)
    if aspect ~= nil and aspect == aspect and aspect ~= base_aspect then result.aspect = aspect end
    if cam_written then result.camera_param = cam_now end
    return result
end
"""

static var _vm = null
static var _compiled := {}


# 物の値 pose に、スクリプト制御 item の文を掛ける。age・length は秒、seed は物ごとの乱数の種。
# context は物の帯の情報（省いてよい）：start＝帯の開始秒、layer＝帯の段（1 から）、filters＝帯に付いている効果の並び。
# 文が obj.effect・obj.draw で足したフィルタ効果の段を返す（物のフィルタ効果の並びのこの位置に入る）。
# obj.setanchor の点は pose["script_anchors"] に足す（band＝単独の効果帯の id、order＝context["script_order"]）。
# obj.draw などの段は最後に付く（段の filter_name は Render.TITLE）。
static func apply(item: Dictionary, pose: Dictionary, age: float, length: float, seed: int, context: Dictionary = {}) -> Array:
	var options: Variant = item.get("filter_options", {})
	var source := str(options.get("スクリプト", "")) if options is Dictionary else ""
	if source.strip_edges().is_empty():
		return []
	var values := values_of(pose, age, length, seed, context)
	if item.has("script_values"):
		values["script_values"] = item["script_values"]
	_begin_audio(context)
	var result := run(source, values)
	ScriptAudio.finish()
	if not result.get("problem", "").is_empty():
		return []
	var anchors: Array = result.get("anchors", [])
	if not anchors.is_empty():
		for anchor: Dictionary in anchors:
			anchor["band"] = str(item.get("band", ""))
			anchor["order"] = int(context.get("script_order", 0))
		# 前のスクリプト制御の分に足す（並びは新しく作る）。
		pose["script_anchors"] = pose.get("script_anchors", []) + anchors
	var extra := []
	for call: Variant in _list(result.get("effects", [])):
		var filter := effect_item(_list(call))
		if not filter.is_empty():
			extra.append(filter)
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
	# obj.draw などで frm に描いた文は、描画リストを描く1つの段にする（描くのは cutscene_script_render.gd）。
	# 位置の差は最後の値を物に掛けた後の拡大率で割るので、pose の更新の後に作る。
	var stage := Render.make_stage(result, float(pose.get("scale", 1.0)), float(pose.get("z", 0.0)))
	if not stage.is_empty():
		extra.append(stage)
		pose.script_blend = Render.blend_key(str(stage.script_draw.blend))
	return extra


# カメラ制御の帯に付けたスクリプト制御（#2673 段階6g）。camera は cutscene_camera_control.gd の state の途中の値
# （eye・target・up・roll・focal）で、文が obj.setoption("camera_param", …) で書き戻した分だけ書き換える。
# scene は {"shot", "layer", "length"}（空でよい）。文の誤り・命令数の上限では何も変えない。
static func apply_camera(item: Dictionary, camera: Dictionary, track: Dictionary, age: float, seed: int,
		scene: Dictionary) -> void:
	var options: Variant = item.get("filter_options", {})
	var source := str(options.get("スクリプト", "")) if options is Dictionary else ""
	if source.strip_edges().is_empty():
		return
	var eye: Vector3 = camera.eye
	var target: Vector3 = camera.target
	var up: Vector3 = camera.up
	# Lua に渡す辞書なので鍵は文字。上の向きは、文の中では y の符号が反対（既定 0,1,0）。
	var now := {"x": eye.x, "y": eye.y, "z": eye.z, "tx": target.x, "ty": target.y, "tz": target.z,
		"ux": up.x, "uy": -up.y, "uz": up.z, "rx": 0.0, "ry": 0.0, "rz": float(camera.roll), "d": float(camera.focal)}
	var start := float(track.get("start", 0.0))
	var context := {"start": start, "layer": int(scene.get("layer", 0)), "filters": track.get("attached_effects", []),
		"options": {"camera_param": now, "frame_key": "%d|%s" % [roundi((start + age) * 10000.0), str(track.get("id", ""))]}}
	if scene.get("shot") is Dictionary:
		context["shot"] = scene.get("shot")
	# 文の obj.x・obj.y は 0（values_of は画面の中心を原点にする）。
	var values := values_of({"x": SCREEN.x * 0.5, "y": SCREEN.y * 0.5}, age, float(scene.get("length", 0.0)), seed, context)
	if item.has("script_values"):
		values["script_values"] = item["script_values"]
	_begin_audio(context)
	var result := run(source, values)
	ScriptAudio.finish()
	var problem := str(result.get("problem", ""))
	if not problem.is_empty():
		_log_once(_camera_problems, "カメラ制御のスクリプト：" + problem, "@error")
		return
	var written: Variant = result.get("camera_param")
	if not written is Dictionary:
		return
	if float(written.get("rx", 0.0)) != 0.0 or float(written.get("ry", 0.0)) != 0.0:
		_log_once(_camera_problems, "カメラの rx・ry は使いません（目標点 tx・ty・tz で向きを変えてください）", "@warn")
	camera.eye = _camera_point(written, ["x", "y", "z"])
	camera.target = _camera_point(written, ["tx", "ty", "tz"])
	var turned := _camera_point(written, ["ux", "uy", "uz"])
	turned.y = -turned.y
	if turned.length() > 1e-6:
		camera.up = turned
	camera.roll = clampf(float(written.get("rz", camera.roll)), -CAMERA_LIMIT, CAMERA_LIMIT)
	var lens := float(written.get("d", camera.focal))
	if lens > 0.0:
		# 焦点距離は 1 以上（0 に近いと後ろのカメラ効果で無限大や NaN になるため）。
		camera.focal = clampf(lens, 1.0, CAMERA_LIMIT)


# 大きすぎる数は Vector3（単精度）で無限になるので、範囲に収める。
const CAMERA_LIMIT := 10000000.0


static func _camera_point(values: Dictionary, keys: Array) -> Vector3:
	var point := Vector3.ZERO
	for i in 3:
		point[i] = clampf(float(values.get(keys[i], 0.0)), -CAMERA_LIMIT, CAMERA_LIMIT)
	return point


# 自作の場面切替の文（#2673 段階6f）。obj は前の場面の絵（画面の大きさ、中央）、framebuffer は後の場面の絵。
# 返す値は {"script_draw"（後の場面の上に描く中身。cutscene_script_render.gd）, "effects"（前の場面に掛けるフィルタ効果）}。
# 文の誤りは空の辞書を返して、ログを1回出す。
static func apply_scene(item: Dictionary, age: float, length: float, seed: int, context: Dictionary) -> Dictionary:
	var options: Variant = item.get("filter_options", {})
	var source := str(options.get("スクリプト", "")) if options is Dictionary else ""
	context["size"] = SCREEN
	var result := {}
	if not source.strip_edges().is_empty():
		var values := values_of({"x": SCREEN.x * 0.5, "y": SCREEN.y * 0.5}, age, length, seed, context)
		if item.has("script_values"):
			values["script_values"] = item["script_values"]
		_begin_audio(context)
		result = run(source, values)
		ScriptAudio.finish()
		var problem := str(result.get("problem", ""))
		if not problem.is_empty():
			_log_scene_problem(problem)
			return {}
	var effects := []
	for call: Variant in _list(result.get("effects", [])):
		var filter := effect_item(_list(call))
		if not filter.is_empty():
			effects.append(filter)
	return {"script_draw": _scene_draw(result), "effects": effects}


# 場面切替の描く中身。文が frm に描いていなくて画像も替えていなければ、前の場面を1回描く。
# 物の出力が無いので、最後の obj の位置・拡大・回転・不透明度は draw 1回ごとの値に足し込む。
static func _scene_draw(result: Dictionary) -> Dictionary:
	var stage := Render.make_stage(result, 1.0)
	if stage.is_empty():
		var given := result.duplicate()
		given["draw_state"] = true
		given["list"] = (result.get("list", []) as Array) + [{"op": "draw", "to": "frm", "img": 0,
			"v": [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0], "d": {}}]
		stage = Render.make_stage(given, 1.0)
	var data: Dictionary = stage.script_draw
	for place: Dictionary in data.places:
		for pair: Array in [["ox", "ox"], ["oy", "oy"], ["oz", "oz"], ["rx", "rx"], ["ry", "ry"], ["rz", "rz"]]:
			place[pair[0]] = float(place[pair[0]]) + float(result.get(pair[1], 0.0))
		place["zoom"] = float(place.zoom) * maxf(float(result.get("zoom", 1.0)), 0.0)
		place["alpha"] = float(place.alpha) * clampf(float(result.get("alpha", 1.0)), 0.0, 1.0)
	return data


# 同じ内容の誤りは1回だけ出す（下見は同じコマを何度も採時する）。
static var _scene_problems := {}


static func _log_scene_problem(problem: String) -> void:
	_log_once(_scene_problems, "シーンチェンジのスクリプト：" + problem, "@error")


static var _camera_problems := {}


static func _log_once(seen: Dictionary, text: String, level: String) -> void:
	if not seen.has(text) and seen.size() < 100:
		seen[text] = true
		_print_line(level, text)


# getaudio の audiobuffer 用に、今の場面と場面の時刻を渡す。frame_key（「時刻×10000|帯の id」）の時刻は
# 帯の start ＋ キーの基準からの秒数なので、分割した帯でもそろうように start を引いてキーの基準を足す。
# 作品か帯が分からなければ渡さない（audiobuffer は全部 0 になる）。
static func _begin_audio(context: Dictionary) -> void:
	var shot: Variant = context.get("shot")
	var options: Variant = context.get("options")
	if not shot is Dictionary or not options is Dictionary:
		return
	var key := str(options.get("frame_key", ""))
	var cut := key.find("|")
	if cut < 0:
		return
	var id := key.substr(cut + 1)
	for track: Variant in shot.get("tracks", []):
		if track is Dictionary and str(track.get("id", "")) == id:
			var start := float(track.get("start", 0.0))
			ScriptAudio.begin(shot, float(key.substr(0, cut).to_int()) / 10000.0 - start + float(track.get("key_start", start)))
			return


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
	return ScriptEffects.item_of(call)


# ---- 描画リスト（Lua が記録した描く命令の並び）を、Godot で扱いやすい形に整える（#2673 段階2a） ----
# Lua は絵を作らず、命令を並べて返すだけ。ここでは数の検査・形の見分け・呼んだ時の値の差の計算をする。
# 結果に入れるもの：list＝命令の並び（op は load・clear・copy・draw・poly・effect）、draw_state（frm に描いた
# か setoption で真にしたか）、obj_changed（物の画像を差し替えたか）、effect_all（obj.effect() を引数なしで呼んだか）、
# blend（最後に使った合成モード）、draws（今の「写し」の段が使う、frm に描く draw の8つの値の並び）。
const DRAW_NUMBER_KEYS := ["ox", "oy", "oz", "rx", "ry", "rz", "cx", "cy", "cz", "zoom", "alpha"]
const DRAW_COPY_LIMIT := 256
# drawpoly の1頂点あたりの数 → [色つきか, 法線つきか]。
const POLY_STRIDES := {5: [false, false], 8: [false, true], 7: [true, false], 10: [true, true]}


static func _finish_list(result: Dictionary) -> void:
	var ops := []
	var blend := "none"
	var copies := []
	var drew := false
	# Lua は前の命令と同じ cfg・snap を false にして渡す（DRIVER の最後）。ここで前の値に戻す。
	var last_cfg: Variant = {}
	var last_snapshot: Variant = null
	var last_d := {}
	var last_common := {}
	# 最後の obj の値（draw の差を作る元）。命令ごとに辞書を引かないよう先に数にしておく。
	var last_values := PackedFloat64Array()
	for i in DRAW_NUMBER_KEYS.size():
		var key: String = DRAW_NUMBER_KEYS[i]
		last_values.append(_num(result.get(key), 1.0 if key == "zoom" or key == "alpha" else 0.0))
	for entry: Variant in _list(result.get("list", [])):
		var op: Dictionary = {}
		if entry is Dictionary and entry.has("op"):
			op = _plain_op(entry)
		else:
			var code: Variant = _at(entry, 1)
			if entry is Array and (code == "d" or code == "p" or code == "q") and (entry as Array).size() >= 3:
				var items: Array = entry
				if items[1] is Dictionary:
					last_cfg = items[1]
					last_common = {}
				else:
					items[1] = last_cfg
				if code == "d":
					if items[2] is Array or items[2] is Dictionary:
						last_snapshot = items[2]
						last_d = _draw_shift(last_snapshot, last_values)
					if last_common.is_empty():
						last_common = _common(last_cfg, "clip")
					op = _draw_op_fast(items, last_d, last_common)
					code = ""
			if code == "d":
				op = _draw_op(entry, result)
			elif code == "p":
				op = _poly_op(entry)
			elif code == "q":
				op = _quad_batch_op(entry)
		if op.is_empty():
			continue
		ops.append(op)
		var kind := str(op.op)
		# frm への copybuffer と、色つきの clearbuffer("frm") も「frm に描いた」ことにする（#2673 2h）。
		if (kind == "copy" and str(op.get("dst")) == "frm") or (kind == "clear" and str(op.get("buf")) == "frm" and op.has("color")):
			drew = true
		# frm への画素の差分（#2673 3d）も「frm に描いた」ことにする。
		if (kind == "pixels" or kind == "shader") and str(op.get("buf")) == "frm":
			drew = true
		if (kind == "draw" or kind == "poly") and op.to == "frm":
			blend = str(op.blend)
			drew = true
			if kind == "draw" and copies.size() < DRAW_COPY_LIMIT:
				copies.append(op.v)
	result["list"] = ops
	result["draws"] = copies
	result["draw_state"] = bool(result.get("option_draw_state", false)) or drew
	result["obj_changed"] = bool(result.get("obj_changed", false))
	result["effect_all"] = bool(result.get("effect_all", false))
	result["blend"] = blend


# 配列か「1 からの番号を鍵にした辞書」の、i 番目（1 から）。無ければ null。
static func _at(value: Variant, i: int) -> Variant:
	if value is Array:
		return value[i - 1] if i >= 1 and i <= value.size() else null
	if value is Dictionary:
		return value.get(i, value.get(float(i)))
	return null


# 数なら float、数に読める文字ならそれ、それ以外は既定値。
static func _num(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		return float(value)
	if value is String and value.is_valid_float():
		return value.to_float()
	return fallback


# load・clear・copy・effect のように、名前つきの表で来た命令を、型をそろえて写す。
static func _plain_op(entry: Dictionary) -> Dictionary:
	var op := {}
	for key: Variant in entry:
		op[str(key)] = entry[key]
	var kind := str(op.get("op"))
	if kind == "effect":
		return _effect_op(op)
	if kind == "load":
		op["args"] = _list(op.get("args", []))
	if kind == "shader":
		var inputs := []
		for entry_of: Variant in _list(op.get("res", [])):
			var input := {}
			for key: Variant in entry_of:
				input[str(key)] = entry_of[key]
			for key: String in ["w", "h", "img"]:
				if input.has(key):
					input[key] = int(_num(input[key], 0.0))
			inputs.append(input)
		op["res"] = inputs
	for key: String in ["w", "h", "img", "color", "pic", "prev", "n", "job"]:
		if op.has(key):
			op[key] = int(_num(op[key], 0.0))
	return op


# 途中の effect の命令：call から item（帯の効果と同じ形）を作る。item が空なら前の画像をそのまま通す素通し。
# t・len は時間で動く効果だけに残す（止まった効果の命令に毎コマ変わる時刻が入らないように）。
static func _effect_op(entry: Dictionary) -> Dictionary:
	var op := {"op": "effect", "prev": int(_num(entry.get("prev"), 0.0)), "img": int(_num(entry.get("img"), 0.0)),
		"w0": int(_num(entry.get("w0"), 0.0)), "h0": int(_num(entry.get("h0"), 0.0))}
	var item := ScriptEffects.item_of(_list(entry.get("call", [])))
	if item.is_empty():
		return op
	op["item"] = item
	op["w"] = int(_num(entry.get("w"), 0.0))
	op["h"] = int(_num(entry.get("h"), 0.0))
	var timed := ScriptEffects.timed(item)
	op["t"] = _num(entry.get("t"), 0.0) if timed else 0.0
	op["len"] = _num(entry.get("len"), 0.0) if timed else 0.0
	return op


# 描く設定の表 cfg から、命令に共通の項目を作る。
static func _common(cfg: Variant, default_sampler: String) -> Dictionary:
	var c: Dictionary = cfg if cfg is Dictionary else {}
	return {"to": str(c.get("to", "frm")), "img": int(_num(c.get("img"), 0.0)), "blend": str(c.get("blend", "none")),
		"sampler": str(c.get("sampler", default_sampler)), "billboard": int(_num(c.get("billboard"), 0.0)),
		"culling": bool(c.get("culling", false))}


# draw の命令：v＝[ox, oy, oz, zoom, alpha, rx, ry, rz]、d＝呼んだ時の obj の値と最後の値の差（zoom・alpha は比）。
static func _draw_op(entry: Variant, result: Dictionary) -> Dictionary:
	var op := _common(_at(entry, 2), "clip")
	var fallback := [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0]
	var v := []
	for i in 8:
		v.append(_num(_at(entry, 4 + i), fallback[i]))
	var snapshot: Variant = _at(entry, 3)
	var d := {}
	for i in DRAW_NUMBER_KEYS.size():
		var key: String = DRAW_NUMBER_KEYS[i]
		var ratio := key == "zoom" or key == "alpha"
		var before := _num(_at(snapshot, i + 1), 1.0 if ratio else 0.0)
		var last := _num(result.get(key), 1.0 if ratio else 0.0)
		if ratio:
			d[key] = before / last if last != 0.0 else 1.0
		else:
			d[key] = before - last
	op["op"] = "draw"
	op["v"] = v
	op["d"] = d
	return op


# draw の d（呼んだ時の obj の値と最後の値の差。zoom・alpha は比）。last は DRAW_NUMBER_KEYS の順の最後の値。
static func _draw_shift(snapshot: Variant, last: PackedFloat64Array) -> Dictionary:
	var d := {}
	for i in DRAW_NUMBER_KEYS.size():
		var key: String = DRAW_NUMBER_KEYS[i]
		var ratio := key == "zoom" or key == "alpha"
		var raw: Variant = snapshot[i] if snapshot is Array and i < (snapshot as Array).size() else _at(snapshot, i + 1)
		var before := float(raw) if raw is float or raw is int else _num(raw, 1.0 if ratio else 0.0)
		if ratio:
			d[key] = before / last[i] if last[i] != 0.0 else 1.0
		else:
			d[key] = before - last[i]
	return d


# 配列で来た draw の命令（ふつうの形）。d は同じ写しの命令どうしで同じ辞書を使う（描き手は読むだけ）。
static func _draw_op_fast(items: Array, d: Dictionary, common: Dictionary) -> Dictionary:
	var op := common.duplicate()
	var v := [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0]
	var size := items.size()
	for i in 8:
		if 3 + i < size:
			var value: Variant = items[3 + i]
			if value is float or value is int:
				v[i] = float(value)
			elif value is String and value.is_valid_float():
				v[i] = value.to_float()
	op["op"] = "draw"
	op["v"] = v
	op["d"] = d
	return op


# drawpoly の命令。form：1＝引数で1枚、2＝四角形の表の並び、3＝頂点の表の並び。
# data は頂点ごとに stride 個の数（位置3＋UV2、法線つきは＋3、色つきは位置3＋色4（＋法線3））の平らな並び。
# 形が違う表が混ざっていたら最初の形だけ使い、頂点数で割り切れない余りは捨てる。
static func _poly_op(entry: Variant) -> Dictionary:
	var op := _common(_at(entry, 2), "clamp")
	op["op"] = "poly"
	var rows: Variant = _at(entry, 3)
	var width := _num(_at(entry, 4), 0.0)
	var height := _num(_at(entry, 5), 0.0)
	# 呼んだ時の物の画像の大きさ。描き手が UV（画素）を 0〜1 の位置に直すのに使う（0 なら物の範囲の大きさで代用）。
	op["w"] = width
	op["h"] = height
	var data := PackedFloat64Array()
	if not (rows is Array or rows is Dictionary):
		# 形1：x0,y0,z0, … x3,y3,z3[, u0,v0, … u3,v3][, alpha]
		# 星・雪のように1つの文で何千回も呼ばれるので、配列で来た時（ふつうの形）は添字で直接読む。
		var tail := PackedFloat64Array()
		if entry is Array:
			var items: Array = entry
			for index in range(5, items.size()):
				var value: Variant = items[index]
				if value == null:
					break
				tail.append(float(value) if value is float or value is int else _num(value, 0.0))
		else:
			var i := 6
			while true:
				var value: Variant = _at(entry, i)
				if value == null:
					break
				tail.append(_num(value, 0.0))
				i += 1
		var size := tail.size()
		if size < 12:
			return {}
		var alpha := 1.0
		# UV を省いたか（省いたら描き手は画像全体を使う。画像の大きさがまだ分からなくても動くように）。
		var own_uv := size >= 20
		op["uv_default"] = not own_uv
		if own_uv:
			if size >= 21:
				alpha = tail[20]
		elif size >= 13:
			alpha = tail[12]
		var uv := PackedFloat64Array([0.0, 0.0, width, 0.0, width, height, 0.0, height])
		data.resize(20)
		for corner in 4:
			var at := corner * 5
			data[at] = tail[corner * 3]
			data[at + 1] = tail[corner * 3 + 1]
			data[at + 2] = tail[corner * 3 + 2]
			data[at + 3] = tail[12 + corner * 2] if own_uv else uv[corner * 2]
			data[at + 4] = tail[13 + corner * 2] if own_uv else uv[corner * 2 + 1]
		op.merge({"form": 1, "n": 4, "count": 1, "stride": 5, "color": false, "normal": false, "uv_unit": "pixel",
			"data": data, "alpha": alpha}, true)
		return op
	var lines := _list(rows)
	if lines.is_empty():
		return {}
	var first_size := _list(lines[0]).size()
	var tail_1: Variant = _at(entry, 6)
	var tail_2: Variant = _at(entry, 7)
	var form := 3
	var stride := 0
	var group := 4
	var alpha_value: Variant = tail_2
	if first_size in [20, 32, 28, 40]:
		form = 2
		stride = first_size / 4
		alpha_value = tail_1
	elif POLY_STRIDES.has(first_size):
		stride = first_size
		group = 3 if _num(tail_1, 4.0) == 3.0 else 4
	else:
		return {}
	var kept := 0
	for line: Variant in lines:
		var numbers := _list(line)
		if numbers.size() != first_size:
			continue
		if form == 2:
			# 中身は Lua 側で数（数に読める文字）だけと確かめてある。数だけの行（ふつう）は1行まとめて数の並びにする
			# （球体の 2500 行でも速い）。max が数でなければ文字が混ざっているので、1つずつ読む。
			var top: Variant = numbers.max()
			if top is float or top is int:
				data.append_array(PackedFloat64Array(numbers))
			else:
				for value: Variant in numbers:
					data.append(_num(value, 0.0))
		else:
			for value: Variant in numbers:
				data.append(_num(value, 0.0))
		kept += 1
	var count := kept if form == 2 else kept / group
	if form == 3:
		data.resize(count * group * stride)
	var flags: Array = POLY_STRIDES[stride]
	op.merge({"form": form, "n": 4 if form == 2 else group, "count": count, "stride": stride, "color": flags[0],
		"normal": flags[1], "uv_unit": "pixel" if form == 2 else "unit", "data": data,
		"alpha": _num(alpha_value, 1.0)}, true)
	# 四角形の表の1行は「頂点4つの位置 → 4つの UV（か色）→ 4つの法線」の順（AviUtl2 の説明書）で、頂点ごとの並びではない。
	# 描き手はこの印を見て、1行の中の番号を数え直す。
	if form == 2:
		op["layout"] = "rows"
	return op


# 引数の形の drawpoly を続けて呼んだ分をまとめた束（Lua 側の "q"）。data は UV つきの四角形を頂点ごとに並べた数
# （1枚 20 個。layout の印は無く、形1と同じ並び）、alphas は1枚ごとの透明度。
static func _quad_batch_op(entry: Variant) -> Dictionary:
	if not entry is Array or (entry as Array).size() < 6:
		return {}
	var items: Array = entry
	var data := PackedFloat64Array(items[4]) if items[4] is Array else PackedFloat64Array()
	var alphas := PackedFloat64Array(items[5]) if items[5] is Array else PackedFloat64Array()
	var count := mini(data.size() / 20, alphas.size())
	if count <= 0:
		return {}
	data.resize(count * 20)
	alphas.resize(count)
	var op := _common(items[1], "clamp")
	op.merge({"op": "poly", "w": _num(items[2], 0.0), "h": _num(items[3], 0.0), "form": 2, "n": 4, "count": count,
		"stride": 5, "color": false, "normal": false, "uv_unit": "pixel", "data": data, "alpha": 1.0, "alphas": alphas,
		"uv_default": false}, true)
	# 1回だけの呼び出しは、前と同じ形1の命令にする（透明度は alpha に入れる）。
	if count == 1:
		op["form"] = 1
		op["alpha"] = alphas[0]
		op.erase("alphas")
	return op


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
# obj.frame・obj.framerate はシーンのフレームレート、obj.screen_w・obj.screen_h はシーンの解像度で数える
# （context.shot が無ければ 60 と 1920×1080）。
static func values_of(pose: Dictionary, age: float, length: float, seed: int, context: Dictionary = {}) -> Dictionary:
	var scene: Variant = context.get("shot", {})
	var rate := SceneValues.rate(scene) if scene is Dictionary else FPS
	var screen := SceneValues.size(scene) if scene is Dictionary else SCREEN
	var frame := floori(age * rate + 1e-6)
	var total := floori(length * rate + 1e-6)
	var first := floori(float(context.get("start", 0.0)) * rate + 1e-6)
	var size: Vector2 = context.get("size", Vector2.ZERO)
	var values := {"x": float(pose.get("x", 0.0)) - SCREEN.x * 0.5, "y": float(pose.get("y", 0.0)) - SCREEN.y * 0.5,
		"z": float(pose.get("z", 0.0)), "aspect": clampf(float(pose.get("aspect", 0.0)), -100.0, 100.0) / 100.0,
		"time": age, "totaltime": length, "frame": frame, "totalframe": total, "framerate": rate,
		"layer": int(context.get("layer", 0)), "index": 0, "num": 1,
		"w": int(size.x), "h": int(size.y), "screen_w": screen.x, "screen_h": screen.y,
		"track0": 0.0, "track1": 0.0, "track2": 0.0, "track3": 0.0, "check0": false, "seed": posmod(seed, 1000000),
		"frame_s": first, "frame_e": first + maxi(total - 1, 0)}
	if context.get("filters") is Array:
		values["filters"] = filter_table(context.filters)
	# getoption("enable_camera") などに答える、帯の見出しの値（文字の鍵で入れる）。
	if context.get("options") is Dictionary:
		var options: Dictionary = _with_stage(context.options, context.get("shot"))
		# 物の鍵（コマが進んでも変わらない物ごとの名前）：frame_key の「|」の後ろの帯の id＋「#」＋スクリプト制御の順番。
		# 画素の読み戻しの記憶の鍵になる。frame_key が無いときは作らない（空の文字として扱う）。Lua に渡す辞書なので鍵は String。
		var frame_key := str(options.get("frame_key", ""))
		var cut := frame_key.find("|")
		if cut >= 0:
			options = options.duplicate()
			options["object_key"] = "%s#%d" % [frame_key.substr(cut + 1), int(context.get("script_order", 0))]
		values["option_values"] = options
	return values


# ---- ほかの段の物（#2673 段階2i） ----
# スクリプト制御の load("layer")・load("before") は、「自分の段」と「今物がいる段」を作品の帯から知る。
# 作品（shot）は context.shot に入れて渡される（Canvas ごと・作品ごとの値で、共有の静的変数は使わない）。
const STAGE_SKIP_KINDS := ["audio", "camera", "camera_shake", "camera_control", "time_control_object", "group_control", "audio_group_control"]


# options に layer_self・layers_live が無ければ、frame_key（「時刻×10000|物の番号」）と作品の帯から作る。
# Lua に渡す辞書なので、鍵は必ず String（dict.key と書かない）。
static func _with_stage(options: Dictionary, shot: Variant) -> Dictionary:
	var key := str(options.get("frame_key", ""))
	if options.has("layers_live") or key.is_empty() or not shot is Dictionary:
		return options
	var cut := key.find("|")
	if cut < 0:
		return options
	var at := float(key.substr(0, cut).to_int()) / 10000.0
	var id := key.substr(cut + 1)
	var result := options.duplicate()
	var live: Array = []
	var own := 0
	for track: Variant in shot.get("tracks", []):
		if not track is Dictionary or str(track.get("kind", "")) in STAGE_SKIP_KINDS or str(track.get("kind", "")) in Filters.KINDS:
			continue
		var layer := Layers.of(shot, track)
		if str(track.get("id", "")) == id:
			own = layer
		if at >= float(track.get("start", 0.0)) - 0.0005 and at <= float(track.get("end", 0.0)) + 0.0005 and not live.has(layer):
			live.append(layer)
	result["layer_self"] = own
	result["layers_live"] = live
	return result


# Lua の仮想機械を用意し、文を命令に直す（同じ文は覚えておく）。使えない・文の書き方の誤りなら、その説明を返す（正常なら空）。
static func _compile_problem(source: String) -> String:
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return "Luaを起動できません。"
		_vm = ClassDB.instantiate("LuaAPI")
		# 図形ワイプ（AviUtl2 の標準のシーンチェンジ）は四角形の表を 5000 個ほど作るので、8 MiB では足りない。
		_vm.memory_limit = 32 * 1024 * 1024
		_vm.bind_libraries(["base", "math", "string", "table", "debug", "os"])
		# 大きさを測る道具（段階2e）。Lua はファイルに触らず、この関数に聞く。
		_vm.push_variant("asset_measure", Callable(Assets, "measure"))
		# obj.effect の道の分け方（段階4b）。
		_vm.push_variant("effect_of", Callable(ScriptEffects, "lua_effect"))
		# require・obj.module（段階6a）。
		_vm.push_variant("script_module", Callable(ScriptRequire, "read"))
		_vm.push_variant("script_module_note", Callable(ScriptRequire, "module_missing"))
		# obj.getaudio（段階6b）。
		_vm.push_variant("script_audio", Callable(ScriptAudio, "read"))
		# obj.pixelshader（段階6d）。
		_vm.push_variant("script_shader", Callable(ScriptShader, "request"))
		# obj.computeshader（段階6e）。
		_vm.push_variant("script_compute", Callable(load("res://scripts/strategy/cutscene_script_control.gd"), "_compute_request"))
		# 画素の関数（段階3a）。画素は Godot 側が持ち、Lua は Callable で読み書きする。VM を作る時に1回だけ渡す。
		for name: String in ["pixel_open", "pixel_read", "pixel_put", "pixel_copy", "pixel_snapshot", "pixel_pending",
				"pixel_drop", "pixel_clone", "pixel_warn", "pixel_data_get", "pixel_data_put", "pixel_outline"]:
			_vm.push_variant(name, Callable(Pixels, name))
		var status = _vm.do_string(DRIVER)
		if not _vm.function_exists("run_script_control"):
			_vm = null
			return _problem(status)
	var id := hash(source)
	if not _compiled.has(id):
		var compiled = _vm.call_function("compile_script_control", [id, source])
		_compiled[id] = compiled if compiled is String else _problem(compiled)
	return String(_compiled[id])


# 文を動かした結果（problem が空なら ox などの値を持つ）。Lua が使えないときは problem を返す。
# 文の頭書き（保存した値 values["script_values"] か既定値）と、print の行（Godot のログへ出す）もここで扱う。
static func run(source: String, values: Dictionary) -> Dictionary:
	# 制作中は、読む前に今の作品のフォルダへ合わせる（段階6a）。
	ScriptRoot.sync()
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return {"problem": "スクリプトの上限は64 KiBです。"}
	# 複数登録の文（@名前）は、選んだ区切り（script_values の "@"）の文だけを動かす。
	var saved: Variant = values.get("script_values")
	var selected := ""
	if saved is Dictionary and saved.get("@") is String:
		selected = saved.get("@")
	var parsed := Header.parse(source, selected)
	var body := str(parsed.body)
	var failed := _compile_problem(body)
	if not failed.is_empty():
		return {"problem": failed}
	var id := hash(body)
	var given := values.duplicate()
	# 保存した値の入れ物そのものは Lua へ渡さず、区切りの置き場の値を型と範囲を確かめて使う。
	given.erase("script_values")
	var stored := Header.stored_of(saved, str(parsed.block))
	var header := Header.resolve(parsed, stored)
	# 辞書の鍵は文字（String）にする。ドット書きの代入は StringName になり、Lua へ渡せない。
	given["input"] = ScriptInput.current()
	given["vars"] = header.vars
	given["track_vars"] = header.track_vars
	given.merge(header.old, true)
	if body.contains("setanchor"):
		given["anchor_info"] = _anchor_info(parsed, header, stored)
	if not given.has("clock"):
		given["clock"] = float(Time.get_ticks_msec()) / 1000.0
	# 画素の係：文の間だけ記憶を持つ（Lua が誤りになっても finish は必ず呼ぶ）。物の鍵は values の option_values["object_key"]。
	var shown: Variant = given.get("option_values", {})
	var frame_key := ""
	var object_key := ""
	var sound_object := ""
	if shown is Dictionary:
		frame_key = str(shown.get("frame_key", ""))
		object_key = str(shown.get("object_key", ""))
		# 効果音の「1回だけ」を見分ける物の id（本文の <?…?> は frame_key を持たないので sound_object）。
		sound_object = str(shown.get("sound_object", frame_key.substr(frame_key.find("|") + 1)))
	Pixels.begin(object_key, null, frame_key.substr(0, maxi(frame_key.find("|"), 0)))
	ScriptShader.begin(body, object_key, frame_key)
	_compute_body = body
	_compute_object = object_key
	var result = _vm.call_function("run_script_control", [id, given])
	var jobs := ScriptShader.finish()
	_compute_body = ""
	var pixels := Pixels.finish()
	if not result is Dictionary:
		return {"problem": _problem(result)}
	for line: Variant in _list(result.get("logs", [])):
		if line is Dictionary:
			_print_line(str(line.get("level", "@info")), str(line.get("text", "")))
	if str(result.get("problem", "")).is_empty():
		ScriptSound.collect(_list(result.get("sounds", [])), sound_object)
		_finish_list(result)
		result["anchors"] = _anchor_records(result.get("anchors", []), str(parsed.block))
		if bool(result.get("anchor_over", false)):
			_log_anchor_over(object_key if not object_key.is_empty() else str(id))
		# 読み戻しの命令に物の鍵を付ける（描き手が店の記憶の鍵を作る）。鍵は文字（String）で書く。
		for op: Variant in _list(result.get("list", [])):
			if op is Dictionary and str(op.get("op")) == "readback":
				op["key"] = object_key
		# シェーダーの命令に、掛ける Shader と定数を付ける。
		for op: Variant in _list(result.get("list", [])):
			if op is Dictionary and str(op.get("op")) == "shader":
				var job := int(op.get("job", 0))
				if job >= 1 and job <= jobs.size():
					op["run"] = jobs[job - 1]
		if not pixels.is_empty():
			_attach_pixels(result, pixels)
	return result


# ---- obj.computeshader（#2673 段階6e） ----
# 今動かしている文の本文と物の鍵（知らせる文を選ぶため）。
static var _compute_body := ""
static var _compute_object := ""


# Lua の obj.computeshader が呼ぶ。引数と結果は ScriptShader.request と同じ。
# 同じ名前の shader@ が無い（無い名前・HLSL だけ）時は、書き直し方を知らせて 0。ほかの判断は request に任せる。
static func _compute_request(name: String, sampler: String, constants: Variant, w: float, h: float) -> int:
	if ScriptShader.enabled():
		var checked := ScriptShader.lookup(_compute_body, name)
		if checked.get("kind", "") in ["missing", "hlsl"]:
			var text := "compute は1画素ずつの shader@ に書き直してください：" + name.left(64)
			ScriptShader.report("%s（%s）" % [text, _compute_object.get_slice("#", 0)] if not _compute_object.is_empty() else text)
			return 0
	return ScriptShader.request(name, sampler, constants, w, h)


# obj.setanchor に渡す値（#2673 段階5e）。legacy＝旧形式のつまみ track0〜2、tracks＝--track@（どちらも [名前, 今の値] の並び）、
# saved＝保存した値のうち「数の並びの表」の文字（名前 → 数の並び）。Lua に渡すので鍵は String。
static func _anchor_info(parsed: Dictionary, header: Dictionary, stored: Dictionary) -> Dictionary:
	var legacy := []
	for i in 3:
		var name := "track%d" % i
		if not header.old.has(name):
			break
		legacy.append([name, header.old[name]])
	var tracks := []
	for item: Dictionary in parsed.items:
		if str(item.type) == "track" and not item.has("legacy") and header.track_vars.has(item.name):
			tracks.append([item.name, header.track_vars[item.name]])
	var saved := {}
	for name: String in stored:
		var numbers := _anchor_numbers(stored[name])
		if not numbers.is_empty():
			saved[name] = numbers
	return {"legacy": legacy, "tracks": tracks, "saved": saved}


# "{1,2,…}" の形の文字を数の並びにする（64 点 × 3 まで）。ほかの形は空。
static func _anchor_numbers(value: Variant) -> Array:
	if not value is String or value.length() > 8192 or not value.strip_edges().begins_with("{"):
		return []
	var read := Header.read_literal(value)
	if not read.ok or not read.value is Dictionary or read.value.size() > 192:
		return []
	var numbers := []
	for i in range(1, read.value.size() + 1):
		var number: Variant = read.value.get(i)
		if not (number is int or number is float) or not is_finite(float(number)):
			return []
		numbers.append(number)
	return numbers


# Lua の点の記録を型のそろった辞書にする。color は Color か null（指定なし）。block は選んでいる区切りの名前。
static func _anchor_records(raw: Variant, block: String) -> Array:
	var records := []
	for entry: Variant in _list(raw):
		if not entry is Dictionary:
			continue
		var color: Variant = null
		if entry.has("color"):
			var packed := int(_num(entry.get("color"), 0.0))
			color = Color8((packed >> 16) & 255, (packed >> 8) & 255, packed & 255,
				(packed >> 24) & 255 if bool(entry.get("rgba", false)) else 255)
		var points := []
		for value: Variant in _list(entry.get("points", [])):
			points.append(_num(value, 0.0))
		var keys := []
		for value: Variant in _list(entry.get("keys", [])):
			keys.append(str(value))
		var mesh := []
		for value: Variant in _list(entry.get("mesh", [])):
			mesh.append(int(_num(value, 1.0)))
		var offset := []
		for value: Variant in _list(entry.get("offset", [])):
			offset.append(_num(value, 0.0))
		records.append({"block": block, "name": str(entry.get("name", "")), "keys": keys,
			"source": str(entry.get("source", "fixed")), "stride": int(_num(entry.get("stride"), 2.0)), "points": points,
			"line": str(entry.get("line", "")), "mesh": mesh, "inout": bool(entry.get("inout", false)), "color": color,
			"screen": bool(entry.get("screen", false)), "small": bool(entry.get("small", false)), "offset": offset,
			"snap": bool(entry.get("snap", false)), "target": bool(entry.get("target", false))})
	return records


# 点が上限を超えた知らせは、物ごとに1回だけ出す。
static var _anchor_logged := {}


static func _log_anchor_over(key: String) -> void:
	if _anchor_logged.has(key) or _anchor_logged.size() > 256:
		return
	_anchor_logged[key] = true
	push_warning("[スクリプト制御] obj.setanchor は1回で 64 点、1つの文で 16 回・256 点までです。")


# 画素の差分を結果に載せる（#2673 段階3a）。pixels ops に hash を足し、result["pixels"] に {hash → {image, mask, w, h}} を入れる。
# 1コマの枠を超えた文は、差分を載せず "pixels" の命令も外す（外した命令が作る物の画像は、その前の画像に戻す）。
static func _attach_pixels(result: Dictionary, fin: Dictionary) -> void:
	var pics: Dictionary = fin.pics
	var dims: Dictionary = fin.dims
	var kept := []
	var again := {}
	for op: Dictionary in result.list:
		if str(op.op) == "pixels":
			var pic := int(op.get("pic", 0))
			if bool(fin.get("over", false)) or not pics.has(pic):
				if op.has("img"):
					again[int(op.img)] = int(again.get(int(op.get("prev", 0)), int(op.get("prev", 0))))
				continue
			op["hash"] = pics[pic]
			op["w"] = dims[pic][0]
			op["h"] = dims[pic][1]
		elif (str(op.op) == "draw" or str(op.op) == "poly") and again.has(int(op.get("img", 0))):
			op["img"] = again[int(op.img)]
		elif str(op.op) == "shader":
			if again.has(int(op.get("prev", 0))):
				op["prev"] = again[int(op.prev)]
			for input: Dictionary in op.get("res", []):
				if again.has(int(input.get("img", 0))):
					input["img"] = again[int(input.img)]
		kept.append(op)
	result["list"] = kept
	if not bool(fin.get("over", false)) and not fin.tables.is_empty():
		result["pixels"] = fin.tables


# ---- テキストの物の本文の <?…?>（#2673 段階2g） ----
# 本文の <?文?> を Lua の文として動かし、mes(文字) で足した文字に置き換える。
# 1つの本文の全部のかたまりを、上から順に1回の実行で動かす（変数は共有）。誤りのかたまり以降は空にしてログを出す（止めない）。
# 文は作品の作者が書く Lua なので、スクリプト制御と同じ囲い（環境の分離・命令数の上限・safe_pcall）で動かす。
const TEXT_CHUNK_LIMIT := 64
static var _text_logged := {}


static func expand_text(body: String, values: Dictionary) -> String:
	if not body.contains("<?") or body.to_utf8_buffer().size() > SOURCE_LIMIT:
		return body
	# 本文を「そのままの文字」と「かたまり（文）」に分ける。?> が無い <? は文字のまま。
	var pieces: Array = []
	var codes: Array[String] = []
	var at := 0
	while codes.size() < TEXT_CHUNK_LIMIT:
		var open := body.find("<?", at)
		if open < 0:
			break
		var close := body.find("?>", open + 2)
		if close < 0:
			break
		pieces.append(body.substr(at, open - at))
		codes.append(body.substr(open + 2, close - open - 2))
		pieces.append(codes.size() - 1)
		at = close + 2
	pieces.append(body.substr(at))
	if codes.is_empty():
		return body
	# 書き方の誤りのかたまりを見つけ、その手前までを動かす。
	var good := 0
	for code: String in codes:
		if not _compile_problem(code).is_empty():
			_log_text_problem(body, "かたまり%d の書き方に誤りがあります。" % (good + 1))
			break
		good += 1
	var outputs := _run_chunks(codes.slice(0, good), values, body)
	var text := ""
	for piece: Variant in pieces:
		if piece is int:
			text += str(outputs.get(int(piece), ""))
		else:
			text += str(piece)
	return text


# 先頭から good 個のかたまりを1回で動かし、かたまり番号（0 から）→ 足した文字 の辞書を返す。
static func _run_chunks(codes: Array, values: Dictionary, body: String) -> Dictionary:
	var outputs := {}
	if codes.is_empty():
		return outputs
	# まず「そのまま並べる」（かたまりの間で local も共有できる）。並べて書き方の誤りになるとき（return など）は do…end で囲む。
	var source := ""
	for i in codes.size():
		source += "__chunk(%d)\n%s\n" % [i + 1, codes[i]]
	if not _compile_problem(source).is_empty():
		source = ""
		for i in codes.size():
			source += "__chunk(%d)\ndo\n%s\nend\n" % [i + 1, codes[i]]
	# 本文の <?…?> の中では画素の関数は何もしない（option_values の no_pixels を Lua が見る）。
	var given := values.duplicate()
	var shown: Variant = given.get("option_values", {})
	var marked: Dictionary = (shown as Dictionary).duplicate() if shown is Dictionary else {}
	marked["no_pixels"] = true
	given["option_values"] = marked
	var result := run(source, given)
	var kept := codes.size()
	if not str(result.get("problem", "")).is_empty():
		# 誤りのかたまり（動かしていた番号）とそれ以降は空にする。
		kept = maxi(int(result.get("chunk_at", 0)) - 1, 0)
		_log_text_problem(body, str(result.problem))
	var written: Variant = result.get("mes_text", {})
	if written is Dictionary:
		for i in kept:
			outputs[i] = str(written.get(str(i + 1), ""))
	return outputs


# 同じ本文の誤りは1回だけログに出す（毎コマ呼ばれるため）。
static func _log_text_problem(body: String, reason: String) -> void:
	var key := hash(body)
	if _text_logged.has(key) or _text_logged.size() > 256:
		return
	_text_logged[key] = true
	push_warning("[スクリプト制御] 本文の <?…?>：" + reason)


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


# ---- 頭書き（--track@ など）。読むのは cutscene_script_header.gd ----
# 既定値だけの結果：vars＝変数名→既定値、track_vars＝--track@ の変数名→数、old＝旧形式の track0〜3・check0〜3 の値。
static func parse_header(source: String) -> Dictionary:
	return Header.resolve(Header.parse(source), {})


static func read_literal(text: String) -> Dictionary:
	return Header.read_literal(text)


static func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "スクリプト制御を実行できませんでした。"
