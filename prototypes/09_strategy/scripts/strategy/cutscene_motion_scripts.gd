# トラックバー移動スクリプト（AviUtl2 の *.tra2）を読んで、移動方法として動かす（#1563）。
# 置き場所：作品のフォルダの scripts/*.tra2（同じ名前なら作品の方。無ければ同梱の res://data/strategy/scripts/）。
# 文は Lua で、1コマ・1項目ごとに呼んで、返した数をその時刻の値にする。使える道具は obj.getpoint と
# math・string・table・基本の関数だけ（AviUtl2 の説明書「トラックバー移動スクリプトでは通常のオブジェクト関係の
# 変数や関数は使用出来ません」に合わせた）。ファイル・OS には触れない。
# 頭書き：--twopoint（中間点を無視）・--speed:加速,減速・--param:…（数・/check・/select、複数可）・--timecontrol。
# @名前 の行で区切ると、1つのファイルで複数の移動方法を登録できる（無ければファイル名が名前）。
# キーの形：[時刻, 値, "script", {"name": 名前, "params": [数…], "accel": 真偽, "decel": 真偽}]。
# 設定は同じスクリプトが続く中間点のまとまり（run）の最初のキーのものを使う。
# 【未確認】AviUtl2 で区間ごとに違う移動方法を混ぜた時の obj.getpoint の数え方。ここでは同じスクリプトが続く
# まとまりを1本のトラックバーとみなす（全体を1つのスクリプトにした時は AviUtl2 と同じになる）。
extends RefCounted

const Assets := preload("cutscene_script_assets.gd")
const ScriptRoot := preload("cutscene_script_root.gd")
const TimeCurve := preload("cutscene_time_curve.gd")

const FOLDER := "scripts"
const EXTENSION := "tra2"
const FILE_LIMIT := 64 * 1024
const FILE_COUNT_LIMIT := 256
const NAME_LIMIT := 64
const PARAM_LIMIT := 16
const PARAM_RANGE := 1000000.0
# 1回の呼び出しで動かせる命令の数。値を1つ返すだけの文には十分で、止まらない文でも毎コマ重くならない量。
const INSTRUCTION_LIMIT := 200000
# 【未確認】AviUtl2 のシーンのフレームレートで数える所。演出の移動方法の「コマ」と同じ 60 にしている。
const FRAMES_PER_SECOND := 60.0
# 関連トラック（obj.getpoint("link") と、相対位置付きの obj.getpoint）の組。
const LINKS := [["x", "y", "z"], ["rot_x", "rot_y", "rot_z"]]

const DRIVER := r"""
local sethook = debug.sethook
local floor, unpack, tonumber_raw, type_of = math.floor, table.unpack, tonumber, type
local timecontrol_at = timecontrol_at
local LIMIT = "移動方法スクリプトの命令数が上限を超えました。"
local ctx
local compiled = {}

local function point_of(list, i)
    local n = #list
    if n == 0 then return 0 end
    i = floor(tonumber_raw(i) or 0)
    if i < 0 then i = 0 elseif i >= n then i = n - 1 end
    return list[i + 1]
end

local function getpoint(target, option, option2)
    local c = ctx
    if c == nil then return nil end
    if type_of(target) == "number" then
        local offset = floor(tonumber_raw(option) or 0)
        if offset ~= 0 then
            local lane = c.related[c.link_index + offset + 1]
            if lane == nil then return 0 end
            return point_of(lane, target)
        end
        return point_of(c.points, target)
    end
    if target == "index" then return c.index
    elseif target == "num" then return c.num
    elseif target == "time" then
        if option ~= nil then return point_of(c.times, option) end
        return c.time
    elseif target == "accelerate" then return c.accel
    elseif target == "decelerate" then return c.decel
    elseif target == "param" then return unpack(c.params)
    elseif target == "link" then return c.link_index, c.link_num
    elseif target == "timecontrol" then
        local tc = c.timecontrol
        if option2 ~= nil then tc = timecontrol_at(tonumber_raw(option2) or c.time) end
        if option == "index" then return tc[1] elseif option == "time" then return tc[2] elseif option == "value" then return tc[3] end
        return nil
    elseif target == "frame_s" then return c.frame_s
    elseif target == "frame_e" then return c.frame_e
    elseif target == "framerate" then return c.framerate
    elseif target == "multi_object" then
        if option == "num" then return 1 end
        return 0
    elseif target == "default" then return c.default
    end
    return nil
end

local function copy(source)
    local result = {}
    for k, v in pairs(source) do result[k] = v end
    return result
end

local safe = {
    math = copy(math), string = copy(string), table = copy(table),
    tonumber = tonumber, tostring = tostring, type = type, pairs = pairs, ipairs = ipairs,
    select = select, next = next, pcall = pcall, error = error, assert = assert,
    unpack = table.unpack, setmetatable = setmetatable, rawget = rawget, rawset = rawset,
    rawequal = rawequal, rawlen = rawlen, print = function() end,
}
-- 乱数は毎回同じ並びから始める（下見のたびに値が変わらないように）。
math.randomseed(0)

function compile_motion_script(key, name, source)
    local env = setmetatable({obj = {getpoint = getpoint}}, {__index = safe})
    local chunk, problem = load(source, "=" .. name, "t", env)
    if not chunk then return tostring(problem) end
    compiled[key] = chunk
    return ""
end

-- 値は並べて渡す（Godot の辞書を表に直すより軽い）。表は使い回す。
local shared = {}
function run_motion_script(key, points, times, related, params, index, num, now, default, accel, decel,
        link_index, link_num, timecontrol, frame_s, frame_e, framerate)
    local chunk = compiled[key]
    if chunk == nil then return "翻訳されていません。" end
    local c = shared
    c.points, c.times, c.related, c.params, c.index, c.num, c.time, c.default = points, times, related, params, index, num, now, default
    c.accel, c.decel, c.link_index, c.link_num, c.timecontrol = accel, decel, link_index, link_num, timecontrol
    c.frame_s, c.frame_e, c.framerate = frame_s, frame_e, framerate
    ctx = c
    sethook(function() error(LIMIT, 0) end, "", INSTRUCTION_LIMIT)
    local ok, value = pcall(chunk)
    sethook()
    ctx = nil
    if not ok then return tostring(value) end
    value = tonumber_raw(value)
    if value == nil or value ~= value or value == math.huge or value == -math.huge then
        return "数を返していません。"
    end
    return {value}
end
"""

static var _related_call := RegEx.create_from_string("getpoint\\s*\\([^,()]*,")
static var _vm: Object = null
static var _vm_failed := false
# 翻訳した文（鍵 → "" か誤りの文）。
static var _compiled := {}
# 見つけたスクリプト（名前 → 項目）と、並び。1コマに1回だけフォルダを見直す。
static var _found := {}
static var _order: Array[Dictionary] = []
static var _frame := -1
static var _root := ""
static var _stamps := {}
# 誤りのログは「名前と誤り」ごとに1回。
static var _logged := {}
# timecontrol_at が読む、今動かしている文の場面。
static var _context := {}


# 今使えるスクリプトの並び（メニューに出す順）。
static func entries() -> Array[Dictionary]:
	_refresh()
	return _order


static func find(name: String) -> Dictionary:
	_refresh()
	return _found.get(name, {})


# 次の呼び出しで必ずフォルダを読み直す（試験と、ファイルを書いた直後に使う）。
static func clear() -> void:
	_frame = -1
	_root = ""
	_stamps.clear()


# キーに書く設定の既定値。
static func default_settings(entry: Dictionary) -> Dictionary:
	var values := []
	for param: Dictionary in entry.get("params", []):
		values.append(param.value)
	var speed: Variant = entry.get("speed")
	if not speed is Array:
		speed = [false, false]
	return {"name": String(entry.name), "params": values, "accel": bool(speed[0]), "decel": bool(speed[1])}


static func valid_settings(settings: Variant) -> String:
	if not settings is Dictionary:
		return "移動方法スクリプトの設定が正しくありません。"
	for field: Variant in settings:
		if field not in ["name", "params", "accel", "decel"]:
			return "移動方法スクリプトの設定が正しくありません。"
	var name: Variant = settings.get("name")
	if not name is String or name.is_empty() or name.length() > NAME_LIMIT:
		return "移動方法スクリプトの名前が正しくありません。"
	var params: Variant = settings.get("params", [])
	if not params is Array or params.size() > PARAM_LIMIT:
		return "移動方法スクリプトの設定値が正しくありません。"
	for value: Variant in params:
		if not (value is float or value is int) or not is_finite(float(value)) or absf(float(value)) > PARAM_RANGE:
			return "移動方法スクリプトの設定値が範囲外です。"
	for flag: String in ["accel", "decel"]:
		if settings.has(flag) and not settings[flag] is bool:
			return "加速・減速の設定が正しくありません。"
	return ""


# ---- 読み込み ----

static func _refresh() -> void:
	var now := Engine.get_process_frames()
	if now == _frame:
		return
	_frame = now
	ScriptRoot.sync()
	var folders := [Assets.root.path_join(FOLDER)]
	if Assets.root != Assets.BUNDLED_ROOT:
		folders.append(Assets.BUNDLED_ROOT.path_join(FOLDER))
	var stamps := {}
	var files: Array[String] = []
	for folder: String in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		var names := Array(DirAccess.get_files_at(folder))
		names.sort()
		for file: String in names:
			if file.get_extension().to_lower() != EXTENSION or files.size() >= FILE_COUNT_LIMIT:
				continue
			var path := folder.path_join(file)
			files.append(path)
			stamps[path] = FileAccess.get_modified_time(path)
	var root_key := "|".join(folders)
	if root_key == _root and stamps == _stamps:
		return
	_root = root_key
	_stamps = stamps
	_found.clear()
	_order.clear()
	for path: String in files:
		for entry: Dictionary in parse(_read(path), path.get_file().get_basename()):
			if not _found.has(entry.name):
				entry["path"] = path
				_found[entry.name] = entry
				_order.append(entry)


static func _read(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > FILE_LIMIT:
		return ""
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if bytes.find(0) >= 0 or (not bytes.is_empty() and bytes[0] == 27):
		return ""
	if bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF:
		bytes = bytes.slice(3)
	return bytes.get_string_from_utf8()


# ファイルの中身を、登録する移動方法の並びにする。@名前 の行が無ければ、ファイル全体を base の名前で1つ。
static func parse(text: String, base: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var lines := text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var blocks := []
	var current: Array = []
	var name := ""
	var named := false
	for line: String in lines:
		if line.begins_with("@"):
			if named:
				blocks.append([name, current])
			named = true
			name = line.substr(1).strip_edges()
			current = []
			continue
		current.append(line)
	if named:
		blocks.append([name, current])
	else:
		blocks.append([base, current])
	for block: Array in blocks:
		var label := String(block[0])
		if label.is_empty() or label.length() > NAME_LIMIT:
			continue
		var entry := _header(block[1])
		entry["name"] = label
		entry["source"] = "\n".join(block[1])
		entry["key"] = "%s|%s" % [label, String(entry.source).md5_text()]
		# 時間制御の計算は重いので、文に書いてある時だけする。
		entry["uses_timecontrol"] = String(entry.source).contains("timecontrol")
		# 関連トラックを読むのは、2つ目の引数を付けた obj.getpoint がある時だけ（"link" も同じ）。
		entry["uses_related"] = String(entry.source).contains("link") or _related_call.search(String(entry.source)) != null
		result.append(entry)
	return result


static func _header(lines: Array) -> Dictionary:
	var entry := {"twopoint": false, "speed": null, "params": [], "timecontrol": false}
	for raw: String in lines:
		var line := raw.strip_edges()
		if line == "--twopoint":
			entry.twopoint = true
		elif line == "--timecontrol":
			entry.timecontrol = true
		elif line.begins_with("--speed:"):
			var parts := line.substr(8).split(",")
			entry.speed = [parts.size() > 0 and parts[0].strip_edges().to_int() != 0,
				parts.size() > 1 and parts[1].strip_edges().to_int() != 0]
		elif line.begins_with("--param:") and entry.params.size() < PARAM_LIMIT:
			var param := _param(line.substr(8))
			if not param.is_empty():
				entry.params.append(param)
	return entry


# --param:初期値 / 項目名,初期値 / 項目名/check,初期値 / 項目名/select/選択肢=値/…,初期値
static func _param(text: String) -> Dictionary:
	var comma := text.rfind(",")
	var head := text.substr(0, comma).strip_edges() if comma >= 0 else ""
	var value_text := text.substr(comma + 1).strip_edges() if comma >= 0 else text.strip_edges()
	if not value_text.is_valid_float():
		return {}
	var value := clampf(value_text.to_float(), -PARAM_RANGE, PARAM_RANGE)
	var parts := head.split("/")
	var param := {"label": parts[0] if not parts[0].is_empty() else "設定値", "kind": "number", "value": value, "choices": []}
	if parts.size() >= 2 and parts[1] == "check":
		param.kind = "check"
		param.value = 1.0 if value != 0.0 else 0.0
	elif parts.size() >= 2 and parts[1] == "select":
		param.kind = "select"
		for i in range(2, parts.size()):
			var pair := parts[i].split("=")
			if pair.size() == 2 and pair[1].strip_edges().is_valid_float():
				param.choices.append([pair[0].strip_edges(), pair[1].strip_edges().to_float()])
	return param


# ---- 実行 ----

# keys の index 番目の区間で、時刻 time の値を返す。使えない・誤りなら null（呼ぶ側が直線にする）。
# run は同じスクリプトが続くまとまり（最初と最後のキーの番号）。
static func evaluate(keys: Array, run: Vector2i, index: int, time: float, lanes: Dictionary, channel: String, track: Dictionary) -> Variant:
	var head: Array = keys[run.x]
	var settings: Variant = head[3] if head.size() >= 4 else null
	if not settings is Dictionary:
		return null
	var name := str(settings.get("name", ""))
	var entry := find(name)
	if entry.is_empty():
		_note(name, "移動方法スクリプトが見つかりません。")
		return null
	var problem := _compile(entry)
	if not problem.is_empty():
		_note(name, problem)
		return null
	var picks: Array = [run.x, run.y] if entry.twopoint else range(run.x, run.y + 1)
	var points := PackedFloat64Array()
	var times := PackedFloat64Array()
	for at: int in picks:
		if keys[at][1] is String:
			return null
		points.append(float(keys[at][1]))
		times.append(float(keys[at][0]))
	var first: Array = keys[index]
	var last: Array = keys[index + 1]
	var u := clampf((time - float(first[0])) / maxf(0.0001, float(last[0]) - float(first[0])), 0.0, 1.0)
	var place := float(index - run.x) + u
	if entry.twopoint:
		place = clampf((time - times[0]) / maxf(0.0001, times[1] - times[0]), 0.0, 1.0)
	var link := _link(channel)
	var related := []
	if entry.uses_related:
		for name_in_group: String in link[2]:
			related.append(points if name_in_group == channel else _related_points(lanes.get(name_in_group), times, track, name_in_group))
	var params: Array = settings.get("params", [])
	var start := float(track.get("start", 0.0))
	var finish := float(track.get("end", start))
	_context = {"keys": keys, "run": run, "track": track, "channel": channel, "count": picks.size()}
	var frame_s := roundi(start * FRAMES_PER_SECOND)
	var result: Variant = _vm.call_function("run_motion_script", [entry.key, points, times, related, params,
		place, picks.size(), time, lerpf(float(first[1]), float(last[1]), u),
		settings.get("accel", false) == true, settings.get("decel", false) == true, link[0], link[1],
		timecontrol_at(time) if entry.uses_timecontrol else [place, time, 0.0],
		frame_s, maxi(frame_s, roundi(finish * FRAMES_PER_SECOND) - 1), FRAMES_PER_SECOND])
	_context = {}
	if result is Array and not result.is_empty():
		return float(result[0])
	if result is Dictionary and result.has(1):
		return float(result[1])
	_note(name, str(result))
	return null


# 時間制御を反映した [区間での位置, 時間, 時間位置(0〜1)]。時刻は物の始まりからの秒。
static func timecontrol_at(time: float) -> Array:
	if _context.is_empty():
		return [0.0, time, 0.0]
	var track: Dictionary = _context.track
	var keys: Array = _context.keys
	var run: Vector2i = _context.run
	var length := TimeCurve.span(track, keys)
	var points := TimeCurve.resolve(track, _context.channel)
	var progress := TimeCurve.progress(points, time / length)
	var from := TimeCurve.progress(points, float(keys[run.x][0]) / length)
	var to := TimeCurve.progress(points, float(keys[run.y][0]) / length)
	var whole := 0.0 if absf(to - from) < 0.000001 else clampf((progress - from) / (to - from), 0.0, 1.0)
	return [whole * float(int(_context.count) - 1), progress * length, progress]


# [自分の番号, 組の数, 組の項目名]。組に入らない項目は単独（0, 1）。
static func _link(channel: String) -> Array:
	for group: Array in LINKS:
		var at := group.find(channel)
		if at >= 0:
			return [at, group.size(), group]
	return [0, 1, [channel]]


# 関連トラックの、自分の点と同じ時刻の値。キーが無ければ物の値（動かない）。
static func _related_points(lane: Variant, times: PackedFloat64Array, track: Dictionary, name: String) -> PackedFloat64Array:
	var values := PackedFloat64Array()
	if not lane is Array or lane.is_empty():
		var fixed: Variant = track.get("properties", {}).get(name, 0.0)
		values.append(float(fixed) if fixed is float or fixed is int else 0.0)
		return values
	for at: float in times:
		values.append(_lane_value(lane, at))
	return values


static func _lane_value(lane: Array, at: float) -> float:
	if lane[0][1] is String:
		return 0.0
	if at <= float(lane[0][0]):
		return float(lane[0][1])
	for i in lane.size() - 1:
		var b: Array = lane[i + 1]
		if at <= float(b[0]):
			var a: Array = lane[i]
			if b[1] is String:
				return float(a[1])
			var span := maxf(0.0001, float(b[0]) - float(a[0]))
			return lerpf(float(a[1]), float(b[1]), clampf((at - float(a[0])) / span, 0.0, 1.0))
	var tail: Variant = lane.back()[1]
	return float(tail) if not tail is String else 0.0


static func _compile(entry: Dictionary) -> String:
	if _vm == null:
		if _vm_failed or not ClassDB.class_exists("LuaAPI"):
			_vm_failed = true
			return "Luaを起動できません。"
		_vm = ClassDB.instantiate("LuaAPI")
		_vm.memory_limit = 16 * 1024 * 1024
		_vm.bind_libraries(["base", "math", "string", "table", "debug"])
		_vm.push_variant("timecontrol_at", Callable(load("res://scripts/strategy/cutscene_motion_scripts.gd"), "timecontrol_at"))
		_vm.push_variant("INSTRUCTION_LIMIT", INSTRUCTION_LIMIT)
		_vm.do_string(DRIVER)
		if not _vm.function_exists("run_motion_script"):
			_vm = null
			_vm_failed = true
			return "Luaを起動できません。"
		_compiled.clear()
	var key := String(entry.key)
	if not _compiled.has(key):
		var result: Variant = _vm.call_function("compile_motion_script", [key, String(entry.name), String(entry.source)])
		_compiled[key] = result if result is String else str(result)
	return String(_compiled[key])


static func _note(name: String, problem: String) -> void:
	var id := name + "\n" + problem
	if _logged.has(id):
		return
	if _logged.size() > 256:
		_logged.clear()
	_logged[id] = true
	push_warning("移動方法スクリプト「%s」：%s（直線移動で代わりに動かします）" % [name, problem])
