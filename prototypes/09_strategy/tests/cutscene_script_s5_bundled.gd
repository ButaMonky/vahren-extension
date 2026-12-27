# AviUtl2 に付いてくる標準スクリプトの書き方がそのまま動くこと（#2673 段階5の仕上げ）。画面なし。
# 標準スクリプトそのものはリポジトリに入れないので、同じ書き方を自分で書いた短い文で調べる。
# 1 LuaJIT（AviUtl2 の既定）にあって Lua 5.4 に無い関数（math.atan2 など）
# 2 数の書き方（tostring(3.0) は "3"）
# 3 命令数の上限（描く文は 210万まで。描かない止まらない文は今どおり 30万）
# 4 引数の形の drawpoly を続けて呼んだ分は1つの命令にまとめ、四角形ごとの透明度を持つ
# 5 四角形の表の1行は「位置×4 → UV（色）×4 → 法線×4」の並び（AviUtl2 の説明書）
# 6 rotation の値、draw を何百回も呼んだ時の命令の値
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	_luajit_functions()
	_number_text()
	_limits()
	_quad_batches()
	_row_layout()
	_rotation_and_draws()
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _run(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 1.0, 4.0, 7, {"size": Vector2(200, 100)})
	return ScriptControl.run(source, values)


# 文の式が期待した文字になるか（tostring で比べる）。
func _lua(expression: String, expected: String, label: String) -> void:
	var r := _run("local got = tostring(%s)\nif got == %s then obj.ox = 1 else print(got) end" % [expression, var_to_str(expected)])
	_check(str(r.get("problem", "x")).is_empty() and float(r.get("ox", 0.0)) == 1.0, "%s %s" % [label, r.get("problem", "")])


func _polys(result: Dictionary) -> Array:
	return (result.get("list", []) as Array).filter(func(op: Dictionary) -> bool: return str(op.op) == "poly")


func _luajit_functions() -> void:
	_lua("math.floor(math.deg(math.atan2(1, -1)) + 0.5)", "135", "math.atan2(y, x)")
	_lua("math.floor(math.log10(1000) + 0.5)", "3", "math.log10")
	_lua("math.ldexp(0.75, 3)", "6", "math.ldexp")
	_lua("table.concat({math.frexp(6)}, ',')", "0.75,3", "math.frexp")
	_lua("table.concat({math.frexp(-0.1)}, ',')", "-0.8,-3", "math.frexp（負・小さい数）")
	_lua("table.concat({math.frexp(0)}, ',')", "0,0", "math.frexp(0)")
	_lua("math.floor(math.cosh(1) * 1000 + 0.5) .. ',' .. math.floor(math.sinh(1) * 1000 + 0.5)", "1543,1175", "math.cosh・sinh")
	_lua("math.tanh(50) .. ',' .. math.tanh(-50)", "1,-1", "math.tanh の端")
	_lua("math.frexp(1.7e308) > 0.9 and select(2, math.frexp(1.7e308))", "1024", "math.frexp（大きい数）")
	_lua("math.ldexp(2^60, -1080) > 0", "true", "math.ldexp（とても小さい数）")
	_lua("math.ldexp(0.5, 1024)", "8.9884656743116e+307", "math.ldexp（大きい数）")
	_lua("math.mod(7, 3)", "1", "math.mod")
	_lua("table.maxn({1, 2, [10] = 3})", "10", "table.maxn")
	_lua("math.pow(2, 10)", "1024", "math.pow（前からある）")
	# 文から書き換えても元の表は変わらない（読み取り専用のまま）。
	_lua("(function() math.atan2 = nil return type(math.atan2) end)()", "function", "math は書き換えられない")


func _number_text() -> void:
	_lua("3.0", "3", "tostring(3.0) は LuaJIT と同じ 3")
	_lua("2.5", "2.5", "小数はそのまま")
	_lua("1e15", "1e+15", "大きい数は指数の書き方")
	_lua("0.1 + 0.2", "0.3", "14桁で丸める（LuaJIT と同じ）")
	_lua("string.format('%s/%s', 4.0, 'a')", "4/a", "string.format の %s も同じ書き方")
	_lua("string.format('%d', 3.7)", "3", "%d に小数（前からある）")
	_lua("7 // 2", "3", "整数はそのまま")
	_lua("0/0", "nan", "nan はどの OS でも nan")
	_lua("-math.huge", "-inf", "無限大")
	_lua("select(2, pcall(tostring))", "bad argument #1 to 'tostring' (value expected)", "引数なしの tostring は誤り")
	# 文の中の .. と table.concat も同じ（Lua 本体の切り替え、tools/native/build_luaapi.sh）。
	_lua("'a' .. 3.0", "a3", ".. でつなぐ数")
	_lua("table.concat({1.0, 2.5, -0.0}, ',')", "1,2.5,-0", "table.concat の数")
	_lua("2 ^ 10 .. '/' .. 1e100", "1024/1e+100", ".. の大きい数")
	_lua("math.type(3.0) .. math.type(3)", "floatinteger", "数の型そのものは変えない")
	# ほかの Lua（戦闘・章のイベントなど）は今までどおり Lua 5.4 の書き方。
	var other: Object = ClassDB.instantiate("LuaAPI")
	other.bind_libraries(["base", "string", "table"])
	other.do_string("x = 'a' .. 3.0 .. tostring(2.0) .. table.concat({1.0}, ',')")
	_check(str(other.pull_variant("x")) == "a3.02.01.0", "ほかの Lua の VM は変わらない %s" % other.pull_variant("x"))
	# print・テキストに出る数も同じ。
	var r := _run("print(obj.track0, 1.5, 2 ^ 2)")
	var logs := ScriptControl._list(r.get("logs", []))
	_check(logs.size() == 1 and str(logs[0].text) == "0 1.5 4", "print の数 %s" % [logs])
	var values := ScriptControl.values_of({}, 0.0, 1.0, 0)
	var text := ScriptControl.expand_text("<?mes(10 / 2)?>", values)
	_check(text == "5", "本文の <?…?> の数 %s" % text)


func _limits() -> void:
	# 描く文は 210万命令まで（星・雪のように drawpoly を何千回も呼ぶ・球体のように頂点の表を作ってから描く）。
	var r := _run("local n = 0\nfor i = 1, 600000 do n = n + 1 end\nobj.drawpoly(0,0,0, 1,0,0, 1,1,0, 0,1,0)")
	_check(str(r.problem).is_empty(), "描く文は 30万命令を超えても動く %s" % r.problem)
	r = _run("while true do end\nobj.draw()")
	_check(str(r.problem).contains("命令数"), "描く文でも止まらない文は止める")
	r = _run("local n = 0\nfor i = 1, 400000 do n = n + 1 end")
	_check(str(r.problem).contains("命令数"), "描かない文は今どおり 30万で止める")
	r = _run("local s = obj.getoption('draw_state') -- drawing\nlocal n = 0\nfor i = 1, 400000 do n = n + 1 end")
	_check(str(r.problem).contains("命令数"), "draw_state などの名前だけでは上げない")
	# 球体（50×50 の四角形の表、1行 32 個）と同じ量の文が上限・記憶の上限で止まらない。
	r = _run("""local v = {}
for y = 0, 49 do
	for x = 0, 49 do
		local a, b = math.sin(x), math.cos(y)
		table.insert(v, {a,b,0, a+1,b,0, a+1,b+1,0, a,b+1,0, 0,0, 1,0, 1,1, 0,1, 0,0,1, 0,0,1, 0,0,1, 0,0,1})
	end
end
obj.drawpoly(v)""")
	var polys := _polys(r)
	_check(str(r.problem).is_empty() and polys.size() == 1 and int(polys[0].count) == 2500, "球体と同じ量の表 %s" % r.problem)
	# 図形ワイプ（約 5000 行の表）と同じ量でも記憶の上限で止まらない。
	r = _run("""local v = {}
for i = 1, 5400 do
	local x0,y0,x1,y1,x2,y2,x3,y3 = rotation(-10,-10, 10,-10, 10,10, -10,10, 1, i)
	table.insert(v, {x0,y0,0, x1,y1,0, x2,y2,0, x3,y3,0, 0,0, 9,0, 9,9, 0,9})
end
obj.drawpoly(v)""")
	_check(str(r.problem).is_empty() and _polys(r).size() == 1, "5400 行の表 %s" % r.problem)


func _quad_batches() -> void:
	# 星と同じ形：UV と透明度つきで 1500 回。1つの命令にまとまる。
	var r := _run("for i = 1, 1500 do obj.drawpoly(i,0,0, i+1,0,0, i+1,1,0, i,1,0, 0,0, 9,0, 9,9, 0,9, i / 1500) end")
	var polys := _polys(r)
	_check(polys.size() == 1 and int(polys[0].count) == 1500 and (polys[0].data as PackedFloat64Array).size() == 30000,
		"続けて呼んだ分は1つの命令 %s" % [polys.size()])
	if polys.size() == 1:
		var alphas: PackedFloat64Array = polys[0].alphas
		var data: PackedFloat64Array = polys[0].data
		_check(alphas.size() == 1500 and is_equal_approx(alphas[0], 1.0 / 1500.0) and is_equal_approx(alphas[1499], 1.0),
			"四角形ごとの透明度")
		# 頂点ごとに「位置3・UV2」の並び（2枚目の頂点1は x=3, u=9）。
		_check(data[20] == 2.0 and data[25] == 3.0 and data[28] == 9.0 and data[29] == 0.0, "頂点ごとの並び")
		_check(str(polys[0].uv_unit) == "pixel" and not bool(polys[0].uv_default), "UV は画像の画素")
	# 1回だけなら前と同じ形1。
	r = _run("obj.drawpoly(0,0,0, 1,0,0, 1,1,0, 0,1,0, 0,0, 9,0, 9,9, 0,9, 0.5)")
	polys = _polys(r)
	_check(polys.size() == 1 and int(polys[0].form) == 1 and is_equal_approx(float(polys[0].alpha), 0.5)
		and not polys[0].has("alphas"), "1回だけは形1")
	# 間に draw・設定の変更・UV の無い呼び出しがあれば分かれる（描く順を変えない）。
	var quad := "obj.drawpoly(0,0,0, 1,0,0, 1,1,0, 0,1,0, 0,0, 9,0, 9,9, 0,9)\n"
	r = _run(quad + quad + "obj.draw()\n" + quad + "obj.setoption('blend', 'add')\n" + quad + quad
		+ "obj.drawpoly(0,0,0, 1,0,0, 1,1,0, 0,1,0)\n" + quad)
	var kinds := []
	for op: Dictionary in r.list:
		kinds.append("%s%d" % [str(op.op), int(op.get("count", 1))])
	_check(kinds == ["poly2", "draw1", "poly1", "poly2", "poly1", "poly1"], "分かれる所 %s" % [kinds])
	_check(r.list.size() == 6 and str(r.list[3].blend) == "add" and str(r.list[0].blend) == "none", "設定はそれぞれの命令に付く")
	# 数でない値のある呼び出しは前の形（数でない所で切れる）。
	r = _run(quad + "obj.drawpoly(0,0,0, 1,0,0, 1,1,0, 0,1,0, 0,0, 9,0, 9,9, 0,'a')")
	polys = _polys(r)
	_check(polys.size() == 2 and bool(polys[1].uv_default), "UV が数でなければ前の形 %s" % [polys.size()])
	# 透明な四角形は描かない。描く四角形の透明度は四角形ごと。
	r = _run("obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 100,0, 100,100, 0,100, 0)\n"
		+ "obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 100,0, 100,100, 0,100, 0.25)")
	var batches := Render.poly_batches(_polys(r), Transform2D.IDENTITY, Vector2(1920, 1080), Rect2(-50, -50, 100, 100), 0.0)
	_check(batches.size() == 1 and (batches[0].points as PackedVector2Array).size() == 6
		and is_equal_approx((batches[0].colors as PackedColorArray)[0].a, 0.25), "透明な面は飛ばし、残りは 0.25")


func _row_layout() -> void:
	var surface := Vector2(1920, 1080)
	var rect := Rect2(-50, -50, 100, 100)
	# 同じ四角形を、引数の形と四角形の表で描くと、点と UV が同じ。
	var args := _run("obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,10, -50,50,10, 0,0, 100,0, 100,100, 0,100)")
	var table := _run("obj.drawpoly({{-50,-50,0, 50,-50,0, 50,50,10, -50,50,10, 0,0, 100,0, 100,100, 0,100}})")
	var a := Render.poly_batches(_polys(args), Transform2D.IDENTITY, surface, rect, 0.0)
	var b := Render.poly_batches(_polys(table), Transform2D.IDENTITY, surface, rect, 0.0)
	_check(a.size() == 1 and b.size() == 1 and a[0].points == b[0].points and a[0].uvs == b[0].uvs, "表の20個は位置×4・UV×4")
	# 32 個（法線つき）も同じ点。
	var normals := _run("obj.drawpoly({{-50,-50,0, 50,-50,0, 50,50,10, -50,50,10, 0,0, 100,0, 100,100, 0,100, 0,0,1, 0,0,1, 0,0,1, 0,0,1}})")
	var c := Render.poly_batches(_polys(normals), Transform2D.IDENTITY, surface, rect, 0.0)
	_check(c.size() == 1 and a[0].points == c[0].points and a[0].uvs == c[0].uvs, "表の32個は位置×4・UV×4・法線×4")
	# 28 個（色つき）：頂点ごとの色が「位置×4 の後の色×4」から読まれる。
	var colors := _run("obj.drawpoly({{-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 1,0,0,1, 0,1,0,1, 0,0,1,1, 1,1,1,1}})")
	var d := Render.poly_batches(_polys(colors), Transform2D.IDENTITY, surface, rect, 0.0)
	var got: PackedColorArray = d[0].colors if d.size() == 1 else PackedColorArray()
	_check(got.size() == 6 and got[0].is_equal_approx(Color(1, 0, 0, 1)) and got[1].is_equal_approx(Color(0, 1, 0, 1))
		and got[2].is_equal_approx(Color(0, 0, 1, 1)) and got[5].is_equal_approx(Color(1, 1, 1, 1)), "表の28個は位置×4・色×4 %s" % [got])
	# 数でない値の行は使わない（循環する表も Godot へ渡さない）。
	var bad := _run("local t = {}\nt[1] = t\nlocal r = {-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 1,0, 1,1, 0,1}\n"
		+ "local s = {-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 1,0, 1,1, 0,'x'}\nobj.drawpoly({r, s, t, r})")
	var bad_polys := _polys(bad)
	_check(str(bad.problem).is_empty() and bad_polys.size() == 1 and int(bad_polys[0].count) == 2, "数でない行は飛ばす")
	var named := _run("local r = {-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 1,0, 1,1, 0,1}\nlocal s = {-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 1,0, 1,1, 0,1}\n"
		+ "s.me = s\nobj.drawpoly({r, s, r})")
	var named_polys := _polys(named)
	_check(str(named.problem).is_empty() and named_polys.size() == 1 and int(named_polys[0].count) == 2, "名前の鍵のある行は飛ばす")
	var numeric := _run("obj.drawpoly({{'-50',-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 1,0, 1,1, 0,1}})")
	_check(_polys(numeric).size() == 1 and (_polys(numeric)[0].data as PackedFloat64Array)[0] == -50.0, "数に読める文字は使う")


func _rotation_and_draws() -> void:
	var round := "(function(...) local t = {...} for i = 1, #t do t[i] = tostring(math.floor(t[i] * 1000 + 0.5) / 1000) end return table.concat(t, ',') end)"
	_lua(round + "(rotation(10,0, 0,10, -10,0, 0,-10, 2, 90))", "0,20,-20,0,0,-20,20,0", "rotation（2倍・90度）")
	_lua("select('#', rotation(1,2,3,4,5,6,7,8))", "8", "rotation は8個返す")
	_lua(round + "(rotation(1,2,3,4,5,6,7,8))", "1,2,3,4,5,6,7,8", "倍率・角度を省くと元のまま")
	_lua(round + "(rotation(10,0, 0,0, 0,0, 0,0, 0.5, 30))", "4.33,2.5,0,0,0,0,0,0", "rotation（半分・30度）")
	# draw を何百回も呼んだ時：前と同じ設定・写しを使い回しても、各命令の値は呼んだ時のまま。
	var r := _run("for i = 1, 300 do obj.draw(i, 0, 0, 1, 1) end\nobj.ox = 5\nobj.draw(0, 0)\nobj.setoption('blend', 'add')\nobj.draw(1, 0)")
	var draws := (r.list as Array).filter(func(op: Dictionary) -> bool: return str(op.op) == "draw")
	_check(draws.size() == 302, "draw の命令の数 %d" % draws.size())
	if draws.size() == 302:
		_check(float(draws[0].v[0]) == 1.0 and float(draws[299].v[0]) == 300.0, "draw の引数")
		_check(is_equal_approx(float(draws[0].d.ox), -5.0) and is_equal_approx(float(draws[299].d.ox), -5.0)
			and is_equal_approx(float(draws[300].d.ox), 0.0), "呼んだ時の obj の値との差")
		_check(str(draws[299].blend) == "none" and str(draws[301].blend) == "add" and str(draws[300].to) == "frm",
			"設定は呼んだ時のもの")
		_check(draws[0].d != null and is_equal_approx(float(draws[0].d.zoom), 1.0), "倍率の比")
