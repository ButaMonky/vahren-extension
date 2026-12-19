# 「スクリプト制御」（AviUtl2 のアニメーション効果）。物に付けた Lua の文を、その時刻の物の値（obj）で動かし、
# 文が変えた obj の値（ox・oy・oz・rx・ry・rz・zoom・alpha・aspect・cx・cy・cz）を物の値に重ねる。
# AviUtl2 の obj のうち、物の値と時刻（x・y・z・time・frame など）と obj.rand・obj.getvalue・obj.effect・obj.draw を用意する。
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
local scripts = {}
local floor = math.floor

local function noop() end

local library = {
    math = math, string = string, table = table,
    pairs = pairs, ipairs = ipairs, next = next, select = select, type = type,
    tostring = tostring, tonumber = tonumber, pcall = pcall, error = error, assert = assert,
    unpack = table.unpack, print = noop,
}

function compile_script_control(id, source)
    local chunk, problem = load(source, "@スクリプト制御", "t", {})
    if not chunk then return problem end
    scripts[id] = chunk
    return ""
end

function run_script_control(id, values)
    local chunk = scripts[id]
    if not chunk then return {problem = "スクリプト制御の文が登録されていません"} end
    local o = {}
    for key, value in pairs(values) do o[key] = value end
    o.ox, o.oy, o.oz, o.rx, o.ry, o.rz = 0, 0, 0, 0, 0, 0
    o.zoom, o.alpha, o.cx, o.cy, o.cz = 1, 1, 0, 0, 0
    local base_aspect = o.aspect
    -- 決まった乱数（同じ種と同じコマなら同じ値）。種を省くと物ごとの種、コマを省くと今のコマ。
    function o.rand(low, high, seed, frame)
        low = floor(tonumber(low) or 0)
        high = floor(tonumber(high) or 0)
        if high < low then low, high = high, low end
        local s = floor(tonumber(seed) or values.seed)
        local f = floor(tonumber(frame) or values.frame)
        local x = (s * 1103515245 + f * 12345 + 2531011) % 2147483648
        x = (x * 1103515245 + 12345) % 2147483648
        return low + x % (high - low + 1)
    end
    function o.getvalue(name)
        return values[name]
    end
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
    for _, name in ipairs({"drawpoly", "load", "setoption", "getoption", "copybuffer", "setfont",
            "pixeloption", "getpixel", "putpixel", "copypixel", "getpixeldata", "putpixeldata", "setanchor",
            "getaudio", "interpolation", "clearbuffer", "filter"}) do
        o[name] = noop
    end
    local environment = setmetatable({obj = o}, {__index = library, __metatable = false})
    set_environment(chunk, 1, environment)
    limit(function() error("スクリプト制御の命令数が多すぎます") end, "", 100000)
    local ok, reason = pcall(chunk)
    limit()
    if not ok then return {problem = tostring(reason)} end
    local result = {problem = "", effects = effects, draws = draws}
    for _, name in ipairs({"ox", "oy", "oz", "rx", "ry", "rz", "zoom", "alpha", "cx", "cy", "cz"}) do
        local value = tonumber(o[name])
        if value == nil or value ~= value or value == math.huge or value == -math.huge then
            return {problem = "obj." .. name .. " が数ではありません"}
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


# 物の値 pose に、スクリプト制御 item の文を掛ける。age・length は秒、seed は物ごとの乱数の種。
# 文が obj.effect・obj.draw で足したフィルタ効果の段を返す（物のフィルタ効果の並びのこの位置に入る）。
static func apply(item: Dictionary, pose: Dictionary, age: float, length: float, seed: int) -> Array:
	var options: Variant = item.get("filter_options", {})
	var source := str(options.get("スクリプト", "")) if options is Dictionary else ""
	if source.strip_edges().is_empty():
		return []
	var result := run(source, values_of(pose, age, length, seed))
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
	return extra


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


# 文に渡す obj の値。位置は AviUtl2 と同じく画面の中心が原点。
static func values_of(pose: Dictionary, age: float, length: float, seed: int) -> Dictionary:
	var frame := floori(age * FPS + 1e-6)
	return {"x": float(pose.get("x", 0.0)) - SCREEN.x * 0.5, "y": float(pose.get("y", 0.0)) - SCREEN.y * 0.5,
		"z": float(pose.get("z", 0.0)), "aspect": clampf(float(pose.get("aspect", 0.0)), -100.0, 100.0) / 100.0,
		"time": age, "totaltime": length, "frame": frame, "totalframe": floori(length * FPS + 1e-6), "framerate": FPS,
		"layer": 0, "index": 0, "num": 1, "w": 0, "h": 0, "screen_w": SCREEN.x, "screen_h": SCREEN.y,
		"track0": 0.0, "track1": 0.0, "track2": 0.0, "track3": 0.0, "check0": false, "seed": posmod(seed, 1000000)}


# 文を動かした結果（problem が空なら ox などの値を持つ）。Lua が使えないときは problem を返す。
static func run(source: String, values: Dictionary) -> Dictionary:
	if source.to_utf8_buffer().size() > SOURCE_LIMIT:
		return {"problem": "スクリプトの上限は64 KiBです。"}
	if _vm == null:
		if not ClassDB.class_exists("LuaAPI"):
			return {"problem": "Luaを起動できません。"}
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 8 * 1024 * 1024
		_vm.bind_libraries(["base", "math", "string", "table", "debug"])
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
	var result = _vm.call_function("run_script_control", [id, values])
	return result if result is Dictionary else {"problem": _problem(result)}


static func _problem(result: Variant) -> String:
	if result is Object and result.get("message") != null:
		return str(result.message)
	return "スクリプト制御を実行できませんでした。"
