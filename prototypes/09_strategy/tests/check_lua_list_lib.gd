# #1535 段階Q1：配列の小関数（scripts/lua_list_lib.gd）を、素の LuaAPI の VM に入れて確かめる。
#   既存の VM には入れない。乱数は「決まった列を返す偽の rand_index」で渡す。
#   1 pick_random 2 take・filter・count・contains・union・except 3 sort_by（安定・desc・誤り）
#   4 引数の非破壊・配列でない値・4097 件・nil・random_int 5 命令数の上限の下で大きな列が通る
#   6 rand_index が無い呼び所 7 api の名前が既存の Lua と重ならない
# 使い方：godot --headless --path . --script res://tests/check_lua_list_lib.gd
extends SceneTree

const Lib := preload("res://scripts/lua_list_lib.gd")
const INSTRUCTION_LIMIT := 10000

# どの試験でも使う Lua の入れ物。run(code) は Lua の本文を命令数の上限つきで動かし、返した値を文字にして返す。
const DRIVER := r"""
local src, sort_order, rand_index, limit = ...
local api = {}
local chunk, problem = load(src, "@lua_list_lib", "t")
if not chunk then error(problem) end
chunk(api, sort_order, rand_index)
local env = setmetatable({}, {__index = function(_, k)
    local v = api[k]
    if v ~= nil then return v end
    return _G[k]
end})
local function ser(v)
    local t = type(v)
    if t == "table" then
        local parts = {}
        for i = 1, #v do parts[i] = ser(v[i]) end
        return "{" .. table_concat(parts) .. "}"
    elseif t == "number" then
        if v ~= v then return "nan" end
        if v % 1 == 0 then return tostring(v | 0) end
        return tostring(v)
    elseif t == "string" then
        return v
    end
    return tostring(v)
end
function table_concat(parts)
    local s = ""
    for i = 1, #parts do s = s .. (i > 1 and "," or "") .. parts[i] end
    return s
end
-- setup は上限なしで先に動かし（下ごしらえ）、code だけ上限つきで動かす。
function run(code, setup)
    if setup ~= nil and setup ~= "" then
        local g, ge = load(setup, "@setup", "t", env)
        if not g then return "COMPILE:" .. tostring(ge) end
        g()
    end
    local f, e = load(code, "@test", "t", env)
    if not f then return "COMPILE:" .. tostring(e) end
    debug.sethook(function() error("命令数が多すぎます") end, "", limit)
    local ok, r = pcall(f)
    debug.sethook()
    if not ok then return "ERR:" .. tostring(r) end
    return ser(r)
end
function api_names()
    local names = {}
    for k in pairs(api) do names[#names + 1] = k end
    return names
end
"""

var passed := 0
var failed := 0
# 偽の rand_index：決まった列を順に返す。呼ばれた count も覚える。
var _seq: Array = []
var _pos := 0
var _asked: Array = []


func fake_rand(count: int) -> int:
	_asked.append(count)
	var v: int = _seq[_pos] if _pos < _seq.size() else 0
	_pos += 1
	return v


func _initialize() -> void:
	if not _check(ClassDB.class_exists("LuaAPI"), "Lua が使える"):
		quit(1)
		return
	var vm := _new_vm(true)
	_pick_random(vm)
	_small_functions(vm)
	_sort_by(vm)
	_arguments(vm)
	_budget(vm)
	_without_random()
	_names(vm)
	print("配列の小関数の Lua　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _new_vm(with_random: bool, limit := INSTRUCTION_LIMIT) -> Object:
	var vm: Object = ClassDB.instantiate("LuaAPI")
	vm.bind_libraries(["base", "debug"])
	var rand: Variant = Callable(self, "fake_rand") if with_random else null
	var loaded: Variant = vm.do_string(DRIVER, [Lib.SOURCE, Callable(Lib, "sort_order"), rand, limit])
	if not vm.function_exists("run"):
		print("  ドライバが読めません：", loaded)
	return vm


func _run(vm: Object, code: String, setup := "") -> String:
	var r: Variant = vm.call_function("run", [code, setup])
	return r if r is String else "VM:" + str(r)


func _is(vm: Object, code: String, expected: String, label: String, setup := "") -> void:
	var got := _run(vm, code, setup)
	if not _check(got == expected, label):
		print("    期待 ", expected, " ／ 実際 ", got)


# 誤りは「ERR:」で始まり、本文に part を含む。
func _fails(vm: Object, code: String, part: String, label: String, setup := "") -> void:
	var got := _run(vm, code, setup)
	if not _check(got.begins_with("ERR:") and got.contains(part), label):
		print("    期待 ERR…", part, " ／ 実際 ", got)


func _set_seq(seq: Array) -> void:
	_seq = seq
	_pos = 0
	_asked = []


# 1 pick_random
func _pick_random(vm: Object) -> void:
	_set_seq([])
	_is(vm, "return pick_random({5,6,7}, 3)", "{5,6,7}", "n が件数と同じなら元の順の写し")
	_is(vm, "return pick_random({5,6,7}, 9)", "{5,6,7}", "n が件数より大きければ元の順の写し")
	_check(_asked.is_empty(), "n >= 件数は rand_index を呼ばない")
	_is(vm, "return pick_random({}, 1)", "{}", "空の列から1つ")
	_is(vm, "return pick_random({5,6,7}, 0)", "{}", "n = 0 は空")
	_check(_asked.is_empty(), "n = 0 は rand_index を呼ばない")
	# 偽の列 [2, 0]：i=1 は 1+2=3 番と入れ替え → 30、i=2 は 2+0=2 番 → 20。
	_set_seq([2, 0])
	_is(vm, "return pick_random({10,20,30,40}, 2)", "{30,20}", "部分的なフィッシャー–イェーツ（偽の列 2, 0）")
	_check(_asked == [4, 3], "rand_index の引数は 件数-i+1（4, 3）：%s" % [_asked])
	_set_seq([2, 0])
	_is(vm, "return pick_random({10,20,30,40}, 2)", "{30,20}", "同じ偽の列なら同じ結果")
	_set_seq([0, 1, 1])
	_is(vm, "local r = pick_random({1,2,3,4,5}, 3) local seen = {} for _, v in ipairs(r) do seen[v] = true end local c = 0 for _ in pairs(seen) do c = c + 1 end return {#r, c}",
			"{3,3}", "選んだ3つは重ならない")
	_set_seq([1])
	_is(vm, "return pick_random({7,8,9})", "{8}", "n 省略は 1 個")
	_fails(vm, "return pick_random({1,2,3}, -1)", "0以上の整数", "n が負は誤り")
	_fails(vm, "return pick_random({1,2,3}, 1.5)", "0以上の整数", "n が小数は誤り")
	_fails(vm, "return pick_random({1,2,3}, 'a')", "0以上の整数", "n が文字は誤り")
	_set_seq([5])
	_fails(vm, "return pick_random({1,2,3}, 1)", "乱数の値", "rand_index が範囲外を返したら誤り")


# 2 take・filter・count・contains・union・except
func _small_functions(vm: Object) -> void:
	_is(vm, "return take({1,2,3,4}, 2)", "{1,2}", "take は先頭から n 個")
	_is(vm, "return take({1,2}, 5)", "{1,2}", "take は件数を超えたら全部")
	_is(vm, "return take({1,2}, 0)", "{}", "take 0 は空")
	_fails(vm, "return take({1,2}, -1)", "0以上の整数", "take の n が負は誤り")
	_is(vm, "return filter({1,2,3,4,5,6}, function(x) return x % 2 == 0 end)", "{2,4,6}", "filter は真の要素だけ元の順")
	_is(vm, "return filter({1,2,3}, function(x) if x == 2 then return false end return 0 end)", "{1,3}",
			"filter は nil・false だけ偽（0 は真）")
	_fails(vm, "return filter({1,2}, 5)", "関数", "filter の fn が関数でないと誤り")
	_is(vm, "return count({4,5,6})", "3", "count は要素の数")
	_is(vm, "return count({4,5,6}, function(x) return x > 4 end)", "2", "count は真を返した数")
	_is(vm, "return {contains({'a','b'}, 'b'), contains({'a','b'}, 'c'), contains({1,2}, 2.0)}", "{true,false,true}",
			"contains は == で比べる")
	_is(vm, "return union({'a','b','a'}, {'b','c','c','d'})", "{a,b,c,d}", "union は a の順・重なりを除き b の未出を続ける")
	_is(vm, "return union({3,1}, {1,2})", "{3,1,2}", "union（整数）")
	_is(vm, "return except({'a','b','a','c'}, {'b'})", "{a,a,c}", "except は a の順・a の中の重なりはそのまま")
	_is(vm, "return except({1,2,3}, {})", "{1,2,3}", "except（b が空）")
	_fails(vm, "return union({{}}, {1})", "文字か整数", "union の要素が表は誤り")
	_fails(vm, "return except({1.5}, {1})", "文字か整数", "except の要素が小数は誤り")
	_fails(vm, "return union({1}, {true})", "文字か整数", "union の b の要素が真偽値は誤り")


# 3 sort_by
func _sort_by(vm: Object) -> void:
	_is(vm, "return sort_by({3,1,2}, function(x) return x end)", "{1,2,3}", "sort_by 昇順（省略）")
	_is(vm, "return sort_by({3,1,2}, function(x) return x end, 'asc')", "{1,2,3}", "sort_by asc")
	_is(vm, "return sort_by({3,1,2}, function(x) return x end, 'desc')", "{3,2,1}", "sort_by desc")
	_is(vm, "return sort_by({'b','c','a'}, function(x) return x end)", "{a,b,c}", "sort_by 文字")
	_is(vm, "return sort_by({'a','B','b','A'}, function(x) return x end)", "{A,B,a,b}", "文字はバイト順")
	# 同じ値は元の順（安定）。キーは長さ。
	_is(vm, "return sort_by({'ccc','a','bb','d','ee','f'}, function(x) return #x end)", "{a,d,f,bb,ee,ccc}", "安定（昇順）")
	_is(vm, "return sort_by({'ccc','a','bb','d','ee','f'}, function(x) return #x end, 'desc')", "{ccc,bb,ee,a,d,f}",
			"安定（desc でも同じ値は元の順）")
	_is(vm, "return sort_by({}, function(x) return x end)", "{}", "空の列")
	_is(vm, "return sort_by({2, 1.5, -3}, function(x) return x end)", "{-3,1.5,2}", "小数・負")
	_fails(vm, "return sort_by({1,2}, function(x) return nil end)", "数か文字", "fn が nil を返したら誤り")
	_fails(vm, "return sort_by({1,2}, function(x) if x == 2 then return 'a' end return 1 end)", "どちらか", "数と文字の混在は誤り")
	_fails(vm, "return sort_by({1,2}, function(x) return 0/0 end)", "NaN", "NaN は誤り")
	_fails(vm, "return sort_by({1,2}, function(x) return {} end)", "数か文字", "表を返したら誤り")
	_fails(vm, "return sort_by({1,2}, function(x) return x end, 'up')", "asc", "order が違えば誤り")
	# 要素は表でもよい（キーだけが数か文字）。
	_is(vm, "local r = sort_by({{n=2},{n=1}}, function(p) return p.n end) return {r[1].n, r[2].n}", "{1,2}", "要素が表でも並べ替えられる")
	# sort_order 単体
	_check(Lib.sort_order([2.0, 1.0, 2.0, 1.0], false) == [2, 4, 1, 3], "sort_order（安定・昇順）")
	_check(Lib.sort_order([2.0, 1.0, 2.0, 1.0], true) == [1, 3, 2, 4], "sort_order（安定・降順）")
	_check(Lib.sort_order([1.0, "a"], false) is String, "sort_order は混在で String")
	_check(Lib.sort_order([NAN], false) is String, "sort_order は NaN で String")
	_check(Lib.sort_order([1.0, null], false) is String, "sort_order は null で String")


# 4 引数が書き換わらない・配列でない値・件数の上限・random_int
func _arguments(vm: Object) -> void:
	_is(vm, """
local a = {3,1,2}
local b = {2,9}
local sa = {4,5,6}
local copies = {pick_random(a, 2), take(a, 2), filter(a, function(x) return x > 1 end), sort_by(a, function(x) return x end),
    union(a, b), except(a, b), pick_random(a, 3)}
local same = (a[1] == 3 and a[2] == 1 and a[3] == 2 and #a == 3 and b[1] == 2 and b[2] == 9 and #b == 2)
local fresh = (copies[7] ~= a and copies[2] ~= a and copies[4] ~= a)
return {same, fresh}
""", "{true,true}", "引数の配列が書き換わらず、いつも新しい配列を返す")
	var message := "配列 {...} を渡してください（4096件まで）"
	for call in ["take(%s, 1)", "count(%s)", "contains(%s, 1)", "union(%s, {})", "except({}, %s)", "pick_random(%s, 1)",
			"filter(%s, function() return true end)", "sort_by(%s, function(x) return x end)"]:
		_fails(vm, "return " + (call % "5"), message, call % "5" + " は配列でないと誤り")
		_fails(vm, "return " + (call % "nil"), message, call % "nil" + " は nil で誤り")
	_fails(vm, "return take({1,nil,3}, 1)", message, "隙間のある表は誤り")
	_fails(vm, "return take({1,2,x=3}, 1)", message, "名前つきの欄がある表は誤り")
	_fails(vm, "return take({1,2,[5]=3}, 1)", message, "番号が飛んだ表は誤り")
	var build := "t = {} for i = 1, %d do t[i] = i end"
	# 配列の確認だけで 1 要素 3 命令かかるので、4096 件の試験は命令数の上限を大きくした VM で行う。
	var big := _new_vm(true, 1000000)
	_is(big, "return count(take(t, 4096))", "4096", "4096 件は通る", build % 4096)
	_fails(big, "return take(t, 1)", message, "4097 件は誤り", build % 4097)
	# random_int
	_set_seq([0, 6, 3])
	_is(vm, "return {random_int(1, 7), random_int(1, 7), random_int(-2, 5)}", "{1,7,1}", "random_int は a〜b の整数（偽の列）")
	_check(_asked == [7, 7, 8], "random_int は rand_index(b-a+1) を呼ぶ：%s" % [_asked])
	_set_seq([0])
	_is(vm, "return random_int(4, 4)", "4", "random_int a = b")
	_set_seq([])
	_fails(vm, "return random_int(5, 4)", "a <= b", "random_int は a > b で誤り")
	_fails(vm, "return random_int(1.5, 4)", "整数", "random_int の小数は誤り")
	_fails(vm, "return random_int(1)", "整数", "random_int の引数不足は誤り")
	_check(_asked.is_empty(), "誤りのときは乱数を引かない")


# 5 命令数：上限 10000 の下で大きな列が通る（列の組み立ては上限の外で先にやる）。
#   並べ替えの本体は GDScript 側なので、Lua が使うのは「fn を呼んで集める」「結果を並べ直す」「配列の確認」の繰り返しだけ。
#   それでも1要素あたり sort_by で約15命令・filter で約13命令かかり、上限 10000 に収まるのは千件に届かない（報告参照）。
func _budget(vm: Object) -> void:
	var n := 700
	var setup := "t = {} for i = 1, %d do t[i] = (i * 7919) %% %d end" % [n, n + 1]
	_is(vm, "local r = sort_by(t, function(x) return x end) return {#r, r[1], r[2], r[#r - 1], r[#r]}",
			"{%d,1,2,%d,%d}" % [n, n - 1, n], "%d 件の sort_by が上限 %d の下で通る" % [n, INSTRUCTION_LIMIT], setup)
	_is(vm, "return #filter(t, function(x) return x % 2 == 0 end) > 0", "true", "%d 件の filter が通る" % n, setup)
	_is(vm, "return count(t, function(x) return x > 5 end) > 0", "true", "%d 件の count が通る" % n, setup)
	# 上限を超える量は、ちゃんと止まる（上限が効いている）。
	_fails(vm, "return sort_by(t, function(x) return x end)", "命令数", "4000 件の sort_by は上限で止まる",
			"t = {} for i = 1, 4000 do t[i] = i end")


# 6 rand_index を渡さない呼び所
func _without_random() -> void:
	var vm := _new_vm(false)
	_fails(vm, "return pick_random({1,2,3}, 1)", "ここでは乱数を使えません", "rand_index 無しの pick_random(n < 件数) は誤り")
	_fails(vm, "return random_int(1, 6)", "ここでは乱数を使えません", "rand_index 無しの random_int は誤り")
	_is(vm, "return pick_random({1,2,3}, 3)", "{1,2,3}", "rand_index 無しでも n >= 件数は通る")
	_is(vm, "return pick_random({1,2,3}, 0)", "{}", "rand_index 無しでも n = 0 は通る")
	_is(vm, "return {take({1,2,3}, 2)[2], count({1}), contains({1}, 1), sort_by({2,1}, function(x) return x end)[1]}", "{2,1,true,1}",
			"乱数を使わない関数は rand_index 無しで通る")


# 7 api の名前が今の Lua の api と重ならない
func _names(vm: Object) -> void:
	var names: Array = []
	var got: Variant = vm.call_function("api_names", [])
	if got is Array:
		for v in got:
			names.append(str(v))
	elif got is Dictionary:
		for v in got.values():
			names.append(str(v))
	names.sort()
	_check(names == ["contains", "count", "except", "filter", "pick_random", "random_int", "sort_by", "take", "union"],
			"追加する名前は9つだけ：%s" % [names])
	var re := RegEx.new()
	re.compile("api\\.(\\w+)\\s*=|function\\s+api\\.(\\w+)|api\\[\"(\\w+)\"\\]|\"(\\w+)\"\\s*[,}]")
	var existing := {}
	for path in ["res://scripts/skill_hit_lua.gd", "res://scripts/gimmick_trigger.gd", "res://scripts/skill_cast_lua.gd",
			"res://scripts/target_pick_lua.gd", "res://scripts/effect_period_lua.gd"]:
		var text := FileAccess.get_file_as_string(path)
		for m in RegEx.create_from_string("(?:function\\s+api\\.|api\\.)(\\w+)\\s*(?:=|\\()").search_all(text):
			existing[m.get_string(1)] = path
	_check(existing.size() > 20, "既存の api の名前を読めた（%d 個）" % existing.size())
	var clash: Array = []
	for name in names:
		if existing.has(name):
			clash.append("%s（%s）" % [name, existing[name]])
	_check(clash.is_empty(), "既存の api と名前が重ならない：%s" % [clash])


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok
