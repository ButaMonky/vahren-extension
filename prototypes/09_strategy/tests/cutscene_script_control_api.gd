# スクリプト制御の「読む・計算する」関数（#2673 段階1）を確かめる試験。画面なしで ScriptControl.run / apply を呼ぶ。
# rand・getvalue・getinfo・getoption・getpoint・interpolation・RGB/HSV・ビット演算・print・global・bit・
# sx/sy の戻し方・頭書き（--track@ など）を調べる。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Motion := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rand()
	_getvalue()
	_info()
	_interpolation()
	_color_and_bits()
	_print_and_global()
	_legacy()
	_axes()
	_header()
	_manual_example()
	_band_context()
	_finish()


# 文 source を動かす。values は物の値（省くと seed 7・時刻 1 秒/4 秒）。
func _go(source: String, context: Dictionary = {}, seed := 7, age := 1.0) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, age, 4.0, seed, context)
	return ScriptControl.run(source, values)


# 式 expr の数を obj.ox に入れて読む。誤りなら NAN。
func _num(expr: String, context: Dictionary = {}, seed := 7) -> float:
	var result := _go("obj.ox = " + expr, context, seed)
	if not str(result.get("problem", "x")).is_empty():
		print("  誤り: ", expr, " → ", result.get("problem"))
		return NAN
	return float(result.ox)


# 式 cond が真なら 1、偽なら 0。
func _flag(cond: String, context: Dictionary = {}) -> int:
	return int(_num("((" + cond + ") and 1 or 0)", context))


func _near(a: float, b: float, eps := 1e-6) -> bool:
	return not is_nan(a) and absf(a - b) <= eps


func _rand() -> void:
	_check(_num("obj.rand(0, 1000000, 5, 3)") == _num("obj.rand(0, 1000000, 5, 3)"), "rand：同じ種・コマで同じ")
	_check(_num("obj.rand(0, 1000000, 5, 3)") != _num("obj.rand(0, 1000000, 5, 4)"), "rand：コマが違えば違う")
	_check(_num("obj.rand(0, 1000000, 5, 3)", {}, 7) != _num("obj.rand(0, 1000000, 5, 3)", {}, 8), "rand：種が正なら物ごとに違う")
	_check(_num("obj.rand(0, 1000000, -5, 3)", {}, 7) == _num("obj.rand(0, 1000000, -5, 3)", {}, 8), "rand：種が負なら全部の物で同じ")
	_check(_num("obj.rand(0, 1000000)", {}, 7) != _num("obj.rand(0, 1000000)", {}, 8), "rand：種を省くと物ごとの値")
	var inside := true
	for i in 20:
		var v := _num("obj.rand(3, 9, %d, %d)" % [i, i * 5])
		inside = inside and v >= 3.0 and v <= 9.0
	_check(inside, "rand：範囲の中に収まる")
	_check(_num("rand(0, 1000000, 5, 3)") == _num("obj.rand(0, 1000000, 5, 3)"), "rand：obj. を省いても呼べる")
	var ok := true
	for i in 30:
		var f := _num("obj.rand1(%d, %d)" % [i, i])
		ok = ok and f >= 0.0 and f < 1.0
	_check(ok, "rand1：0 以上 1 未満")
	_check(_num("rand1(2, 3)") == _num("obj.rand1(2, 3)") and _num("obj.rand1(2, 3)") != _num("obj.rand1(2, 4)"), "rand1：同じ種・コマで同じ、obj. 省略可")
	_check(_num("obj.rand1(-2, 3)", {}, 7) == _num("obj.rand1(-2, 3)", {}, 8), "rand1：負の種は全部の物で同じ")


func _getvalue() -> void:
	_check(_flag("obj.getvalue(0) == obj.track0"), "getvalue：0〜3 は track0〜3")
	_check(_flag("obj.getvalue('zoom') == 100"), "getvalue：zoom は 100")
	_check(_flag("obj.getvalue('unknown_name') == nil"), "getvalue：知らない名前は nil")
	_check(_flag("obj.getvalue('time') == obj.time and obj.getvalue('frame_e') == obj.frame_e"), "getvalue：time・frame_e")
	_check(_num("select('#', obj.getvalue('pos'))") == 3.0, "getvalue：pos は3つの値")
	_check(_flag("obj.getvalue('x') == obj.x and obj.getvalue('sx') == 1 and obj.getvalue('alpha') == 1"), "getvalue：x・sx・alpha")
	_check(_num("select(2, obj.getvalue('scale'))") == 100.0, "getvalue：scale は百分率の3つ組")
	_check(_flag("obj.getvalue('scenechange') == 0"), "getvalue：scenechange は 0")
	_check(_flag("obj.getvalue('layer3') == true and obj.getvalue('layer4') == false", {"layer": 3}), "getvalue：layerN は自分の段だけ true")
	_check(_flag("obj.getvalue('layer3.x') == obj.x and obj.getvalue('layer4.x') == nil", {"layer": 3}), "getvalue：layerN.x")
	_check(_flag("obj.getvalue('track.vx') == nil"), "getvalue：頭書きの無い track.名前 は nil")
	# 効果の項目
	var blur := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(blur, "ぼかし")
	blur.properties.filter_11_01 = 30.0
	var blur2 := blur.duplicate(true)
	blur2.properties.filter_11_01 = 55.0
	var context := {"filters": [blur, blur2], "layer": 2}
	_check(_num("obj.getvalue('ぼかし', '範囲')", context) == 30.0, "getvalue：効果名と項目名")
	_check(_num("obj.getvalue('ぼかし:1', '範囲')", context) == 55.0, "getvalue：同名の2つ目")
	_check(_flag("obj.getvalue('ぼかし:2', '範囲') == nil and obj.getvalue('ぼかし', '無い項目') == nil", context), "getvalue：無ければ nil")
	_check(_num("obj.getvalue(2, 'ぼかし', '範囲')", context) == 30.0, "getvalue：段つきの形（自分の段）")
	_check(_flag("obj.getvalue(5, 'ぼかし', '範囲') == nil", context), "getvalue：別の段は nil")


func _info() -> void:
	_check(_flag("obj.getinfo('script_path') == '' and obj.getinfo('filter') == false"), "getinfo：script_path・filter")
	_check(_flag("obj.getinfo('origin_scene_id') == 0 and obj.getinfo('reference_frame') == false"), "getinfo：origin_scene_id・reference_frame")
	_check(_flag("obj.getinfo('rendering_id') == 0 and obj.getinfo('saving') == false"), "getinfo：rendering_id・saving")
	_check(_num("select('#', obj.getinfo('image_max'))") == 2.0 and _num("obj.getinfo('image_max')") == 4096.0, "getinfo：image_max")
	_check(_num("obj.getinfo('frame_max')") == 240.0 and _num("obj.getinfo('layer_max')") == 100.0, "getinfo：frame_max・layer_max")
	_check(_flag("select(2, obj.getinfo('bpm')) == 4 and obj.getinfo('bpm') == 120"), "getinfo：bpm")
	_check(_flag("obj.getinfo('bpm_list')[1].tempo == 120 and obj.getinfo('bpm_list')[1].beat == 4"), "getinfo：bpm_list")
	_check(_flag("obj.getinfo('clock') > 0 and obj.getinfo('script_time') >= 0 and obj.getinfo('version') == 1"), "getinfo：clock・script_time・version")
	_check(_flag("obj.getinfo('xyz') == nil"), "getinfo：知らない名前は nil")
	var expect := {"track_mode": "0", "section_num": "1", "script_name": "''", "gui": "false", "camera_mode": "0",
		"multi_object": "false", "blend": "0", "culling": "false", "billboard": "0", "drawtarget": "'framebuffer'",
		"draw_state": "false", "enable_group": "false", "enable_camera": "false", "clipping_object": "false",
		"clipping_upper_object": "false", "group_info": "nil", "camera_focus": "nil"}
	var all := true
	for key: String in expect:
		if _flag("obj.getoption('%s') == %s" % [key, expect[key]]) != 1:
			all = false
			print("  getoption が違う: ", key)
	_check(all, "getoption：既定値")
	_check(_flag("type(obj.getoption('camera_param')) == 'table' and obj.getoption('camera_param').z ~= nil"), "getoption：camera_param は表")
	_check(_flag("obj.getpoint('index') == 0 and obj.getpoint('num') == 2 and obj.getpoint('time') == obj.time"), "getpoint：index・num・time")
	_check(_flag("obj.getpoint('accelerate') == false and obj.getpoint('decelerate') == false and obj.getpoint('param') == nil"), "getpoint：accelerate・param")
	_check(_flag("select(2, obj.getpoint('link')) == 1 and obj.getpoint('link') == 0"), "getpoint：link")
	_check(_flag("obj.getpoint('frame_s') == obj.frame_s and obj.getpoint('frame_e') == obj.frame_e and obj.getpoint('framerate') == obj.framerate"), "getpoint：frame_s・frame_e・framerate")
	_check(_flag("obj.getpoint('multi_object', 'index') == obj.index and obj.getpoint('multi_object', 'num') == obj.num"), "getpoint：multi_object")
	_check(_flag("obj.getpoint(1) == 0 and obj.getpoint('timecontrol') == 0 and obj.getpoint('default') == 0"), "getpoint：整数・timecontrol・default")
	_check(_flag("obj.setoption('x', 1) == nil and obj.setanchor('a') == nil and select('#', obj.data()) == 2"), "setoption・setanchor・data：何もしない")
	# obj のそのほかの読み取り用の値
	var context := {"start": 2.0, "layer": 4}
	_check(_num("obj.frame_s", context) == 120.0 and _num("obj.frame_e", context) == 120.0 + 239.0, "obj.frame_s・frame_e は帯の開始から")
	_check(_flag("obj.layer == 4 and obj.effect_layer == 4 and obj.originframe == obj.frame_s + obj.frame", context), "obj.layer・effect_layer・originframe")
	_check(_flag("obj.sx == 1 and obj.sy == 1 and obj.sz == 1 and obj.effect_id == 0 and obj.scene_id == 0 and obj.id == obj.seed"), "obj.sx・sy・sz・id・scene_id")
	_check(_flag("obj.layer == 0 and obj.frame_s == 0 and obj.frame_e == obj.totalframe - 1"), "帯の情報が無いときの既定")


func _interpolation() -> void:
	_check(_num("obj.interpolation(0, 1, 2, 3, 4)") == 2.0 and _num("obj.interpolation(1, 1, 2, 3, 4)") == 3.0, "interpolation：1次元で t=0 が p1、t=1 が p2")
	_check(_near(_num("obj.interpolation(0.5, 0, 10, 20, 30)"), 15.0), "interpolation：等間隔の中点")
	_check(_flag("select('#', obj.interpolation(0.3, 0,0, 1,2, 3,4, 6,8)) == 2"), "interpolation：2次元は2つ返す")
	_check(_num("select(2, obj.interpolation(0, 0,0, 1,2, 3,4, 6,8))") == 2.0 and _num("select(2, obj.interpolation(1, 0,0, 1,2, 3,4, 6,8))") == 4.0, "interpolation：2次元の端")
	_check(_num("select(3, obj.interpolation(0, 0,0,0, 1,2,3, 4,5,6, 9,9,9))") == 3.0 and _num("select(3, obj.interpolation(1, 0,0,0, 1,2,3, 4,5,6, 9,9,9))") == 6.0, "interpolation：3次元の端")
	_check(_flag("obj.interpolation(0.5, 1, 2, 3) == nil"), "interpolation：数が合わなければ nil")


func _color_and_bits() -> void:
	_check(_num("RGB(255, 128, 0)") == float(0xff8000), "RGB：3つ → 色の整数")
	_check(_num("select(2, RGB(0xff8000))") == 128.0 and _num("select('#', RGB(0xff8000))") == 3.0 and _num("RGB(0xff8000)") == 255.0, "RGB：色 → r,g,b")
	# 時間の割合 1/4 で、黒 → (200,100,40) の色
	_check(_num("RGB(0, 0, 0, 200, 100, 40)") == float((50 << 16) | (25 << 8) | 10), "RGB：6つ → 時間の割合で混ぜる")
	_check(_num("HSV(0, 100, 100)") == float(0xff0000) and _num("HSV(120, 100, 100)") == float(0x00ff00), "HSV：3つ → 色の整数")
	_check(_near(_num("HSV(0x00ff00)"), 120.0, 0.01) and _near(_num("select(2, HSV(0x00ff00))"), 100.0, 0.01), "HSV：色 → h,s,v")
	_check(_num("HSV(0, 0, 100, 0, 0, 0)") == float((191 << 16) | (191 << 8) | 191), "HSV：6つ → 時間の割合で混ぜる")
	_check(_num("OR(5, 2)") == 7.0 and _num("AND(7, 2)") == 2.0 and _num("XOR(5, 1)") == 4.0, "OR・AND・XOR")
	_check(_num("SHIFT(1, 3)") == 8.0 and _num("SHIFT(16, -2)") == 4.0 and _num("SHIFT(-8, -1)") == -4.0, "SHIFT：左・右・負の右（算術）")
	_check(_num("SHIFT(1, 31)") == -2147483648.0 and _num("OR(0xffffffff, 0)") == -1.0, "ビット演算は 32 ビット（符号つき）")
	_check(_near(_num("select(1, rotation(1, 0, 0, 1, 0, 0, 0, 0, 1, 90))"), 0.0, 1e-9) and _near(_num("select(2, rotation(1, 0, 0, 1, 0, 0, 0, 0, 1, 90))"), 1.0, 1e-9), "rotation：90度（点 (1,0) → (0,1)）")
	_check(_num("select('#', rotation(1, 0, 0, 1, 0, 0, 0, 0, 1, 90))") == 8.0, "rotation：8つ返す")
	_check(_near(_num("select(1, rotation(1, 0, 0, 1, 0, 0, 0, 0, 2, 0))"), 2.0, 1e-9), "rotation：拡大")
	# bit ライブラリ
	_check(_num("bit.band(12, 10)") == 8.0 and _num("bit.bor(12, 10)") == 14.0 and _num("bit.bxor(12, 10)") == 6.0, "bit：band・bor・bxor")
	_check(_num("bit.lshift(1, 4)") == 16.0 and _num("bit.rshift(256, 4)") == 16.0 and _num("bit.bnot(0)") == -1.0, "bit：lshift・rshift・bnot")
	_check(_num("bit.arshift(-16, 2)") == -4.0 and _num("bit.rshift(-1, 28)") == 15.0 and _num("bit.tobit(0xffffffff)") == -1.0, "bit：arshift・rshift・tobit")
	_check(_num("math.pow(2, 10)") == 1024.0, "math.pow")
	_check(_num("table.getn({4, 5, 6})") == 3.0 and _flag("loadstring == nil"), "table.getn・loadstring は無い")
	_check(_num("unpack({4, 5, 6})") == 4.0, "unpack")


func _print_and_global() -> void:
	var result := _go("print('こんにちは', 3, nil, {}, print)\ndebug_print('@warn', 'ひとこと')\nprint('@error', 'これは警告')\nobj.ox = 1")
	_check(result.get("problem", "x") == "" and float(result.ox) == 1.0, "print：誤りにならない")
	var lines: Array = ScriptControl._list(result.get("logs", []))
	_check(lines.size() == 3 and str(lines[0].text) == "こんにちは 3 nil table " and lines[1].level == "@warn" and lines[2].level == "@error",
		"print：行と水準が集まる %s" % [lines])
	result = _go("for i = 1, 150 do print(i) end")
	_check(ScriptControl._list(result.get("logs", [])).size() == 100, "print：100 行まで")
	ScriptControl.clear_global()
	_go("global.score = 42\nglobal.flag = true\nglobal.n = nil")
	_check(_flag("global.score == '42' and global.flag == 'true'"), "global：別の文と共有され、文字列になる")
	_check(_flag("global.missing == nil"), "global：無い鍵は nil")
	ScriptControl.clear_global()
	_check(_flag("global.score == nil"), "global：clear_global で空に戻る")
	_check(_flag("getmetatable == nil and setmetatable == nil"), "metatable を触る関数は無い")


# LuaJIT 向けの短い文の例と、math の持ち込みが次の文に残らないこと。
func _legacy() -> void:
	_go("math.hacked = 1\ntable.hacked = 1")
	_check(_flag("math.hacked == nil and table.hacked == nil"), "文が math・table を書き換えても次の文には残らない")
	_check(_num("2 ^ 3") == 8.0, "累乗")


func _axes() -> void:
	var pose := {"scale": 1.0, "aspect": 0.0}
	ScriptControl.scale_axes(pose, 2.0, 1.0)
	_check(_near(pose.scale, 2.0) and _near(pose.aspect, -50.0), "scale_axes：sx=2 で scale 2・aspect -50")
	pose = {"scale": 1.0, "aspect": 0.0}
	ScriptControl.scale_axes(pose, 1.0, 3.0)
	_check(_near(pose.scale, 3.0) and _near(pose.aspect, 100.0 * (1.0 - 1.0 / 3.0)), "scale_axes：sy=3")
	# 元の縦横比つき：aspect 50（幅が半分）の物に sx=2 → 幅が元に戻る。
	pose = {"scale": 1.0, "aspect": 50.0}
	ScriptControl.scale_axes(pose, 2.0, 1.0)
	_check(_near(pose.scale, 1.0) and _near(pose.aspect, 0.0), "scale_axes：もとの縦横比に掛ける")
	pose = {"scale": 1.0, "aspect": 0.0}
	ScriptControl.scale_axes(pose, 1.0, 1.0)
	_check(pose.scale == 1.0 and pose.aspect == 0.0, "scale_axes：1,1 は何もしない")
	# apply 経由：sx=2 で横だけ 2 倍（描くときの伸び = 幅 2・高さ 1）
	pose = {"x": 960.0, "y": 540.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	var item := _script_item("obj.sx = 2")
	ScriptControl.apply(item, pose, 0.5, 2.0, 1)
	var aspect := float(pose.aspect) / 100.0
	var stretch := Vector2(1.0 - maxf(aspect, 0.0), 1.0 + minf(aspect, 0.0)) * float(pose.scale)
	_check(_near(stretch.x, 2.0) and _near(stretch.y, 1.0), "apply：sx=2 で横だけ2倍 %s" % stretch)
	pose = {"x": 960.0, "y": 540.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	ScriptControl.apply(_script_item("obj.sx = 2\nobj.sy = 2\nobj.zoom = 0.5"), pose, 0.5, 2.0, 1)
	_check(_near(pose.scale, 1.0) and _near(pose.aspect, 0.0), "apply：sx・sy・zoom の組み合わせ")
	var bad := _go("obj.sx = 'x'")
	_check(not str(bad.get("problem", "")).is_empty(), "sx が数でなければ誤り")


func _header() -> void:
	var head := "--track@vx:速度,-10,10,3\n"
	var result := _go(head + "obj.ox = vx")
	_check(float(result.get("ox", -1)) == 3.0, "頭書き：--track@vx の既定値が vx に入る")
	result = _go(head + "obj.ox = obj.getvalue('track.vx')")
	_check(float(result.get("ox", -1)) == 3.0, "頭書き：getvalue('track.vx')")
	result = _go("--track0:幅,0,100,25,1\n--track1:高さ,0,100,12\n--check0:有効,1\nobj.ox = obj.track0\nobj.oy = obj.track1\nobj.oz = obj.check0 and 1 or 0")
	_check(float(result.get("ox", -1)) == 25.0 and float(result.get("oy", -1)) == 12.0 and float(result.get("oz", -1)) == 1.0, "頭書き：旧形式の --track0:・--check0:")
	result = _go("--check@a:A,1\n--check@b:B,true\n--check@c:C,false\nobj.ox = a\nobj.oy = b and 1 or 0\nobj.oz = c and 1 or 0\nobj.rx = (type(a) == 'number') and 1 or 0")
	_check(float(result.get("ox", -1)) == 1.0 and float(result.get("oy", -1)) == 1.0 and float(result.get("oz", -1)) == 0.0 and float(result.get("rx", -1)) == 1.0,
		"頭書き：--check@ は 0/1 なら数、true/false なら真偽")
	result = _go("--color@col:色,0xff8800\n--file@f:画像\n--select@sel:種類=2,A=1,B=2,C=3\nobj.ox = col\nobj.oy = sel\nobj.oz = (f == '') and 1 or 0")
	_check(float(result.get("ox", -1)) == float(0xff8800) and float(result.get("oy", -1)) == 2.0 and float(result.get("oz", -1)) == 1.0, "頭書き：--color@・--file@・--select@")
	result = _go("--value@pts:点,{ {1, 2}, {x = 3, y = 4}, 'a' }\n--value@word:文字,'hi'\n--value@num:数,-2.5\n"
		+ "obj.ox = pts[1][2]\nobj.oy = pts[2].y\nobj.oz = (pts[3] == 'a' and word == 'hi') and num or 0")
	_check(float(result.get("ox", -1)) == 2.0 and float(result.get("oy", -1)) == 4.0 and float(result.get("oz", 0)) == -2.5, "頭書き：--value@ の表・文字・数")
	result = _go("--value@bad:悪い,os.exit()\nobj.ox = (bad == nil) and 1 or 0")
	_check(float(result.get("ox", -1)) == 1.0, "頭書き：--value@ の関数呼び出しは実行しない（読み飛ばす）")
	result = _go("--dialog:速さ,sp=0.5;使う/chk,use=1;名前,nm=\"abc\";\nobj.ox = sp\nobj.oy = use\nobj.oz = (nm == 'abc') and 1 or 0")
	_check(float(result.get("ox", -1)) == 0.5 and float(result.get("oy", -1)) == 1.0 and float(result.get("oz", -1)) == 1.0, "頭書き：--dialog:")
	result = _go("--trackgroup@g:組\n--font@f:書体\n--figure@fg:図形\n--text@t:文字\n--data@d:データ\n--param:x=1\n--information:説明\n"
		+ "--label:ラベル\n--filter\n--type@ty:種類\n--version:1\n--hide@h:隠す\n--group:グループ\n--separator:区切り\n--pixelshader@p:ps\n--computeshader@c:cs\n"
		+ "-- ふつうの注釈\nobj.ox = 9")
	_check(float(result.get("ox", -1)) == 9.0, "頭書き：知らない頭書きは読み飛ばす")
	result = _go("obj.ox = 1\n--track@late:遅い,0,1,1\nobj.oy = (late == nil) and 1 or 0")
	_check(float(result.get("oy", -1)) == 1.0, "頭書き：本体の途中の行は頭書きにしない")
	_check(ScriptControl.read_literal("{1, 2").ok == false and ScriptControl.read_literal("1 2").ok == false and ScriptControl.read_literal("{a={b={c=1}}}").ok,
		"read_literal：壊れた表は読めない・入れ子は読める")
	_check(ScriptControl.read_literal("{{{{{{{{{{1}}}}}}}}}}").ok == false, "read_literal：深すぎる表は読まない")


func _manual_example() -> void:
	var source := "--track@vx:速度,-10,10,3\n--check@on:有効,1\n--color@col:色,0xffffff\n"
	source += "if on == 1 then obj.ox = obj.ox + vx * obj.time end\nobj.oy = obj.rand(-5, 5, 1, obj.frame) * 0 + 2"
	var result := _go(source)
	_check(result.get("problem", "x") == "" and float(result.ox) == 3.0 and float(result.oy) == 2.0, "説明書のような短い文（頭書きつき）がそのまま動く")
	var pose := {"x": 960.0, "y": 540.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	ScriptControl.apply(_script_item(source), pose, 1.0, 4.0, 1)
	_check(_near(float(pose.x), 963.0) and _near(float(pose.y), 542.0), "apply でも同じ（x に vx*time が足される）")
	# 命令数の上限・誤りは今のまま
	_check(not str(_go("while true do end").get("problem", "")).is_empty(), "無限ループは命令数の上限で止まる")
	_check(not str(_go("repeat pcall(function() while true do end end) until false").get("problem", "")).is_empty(),
		"pcall の中の無限ループも上限で止まる")
	_check(not str(_go("obj.ox = ").get("problem", "")).is_empty(), "文法の誤りは誤りのまま")
	# 同じ入力なら同じ結果
	var a := _go("obj.ox = obj.rand(0, 99999, 3, 5) + obj.rand1(1, 1)")
	var b := _go("obj.ox = obj.rand(0, 99999, 3, 5) + obj.rand1(1, 1)")
	_check(a.ox == b.ox, "同じ入力なら同じ結果")


# 物の帯の情報（開始秒・段・付いている効果）が、効果をかける入口から文へ渡る。
func _band_context() -> void:
	var blur := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(blur, "ぼかし")
	blur.properties.filter_11_01 = 12.0
	var script := _script_item("obj.ox = obj.layer * 100 + obj.frame_s + obj.getvalue('ぼかし', '範囲')")
	var track := {"id": "t", "start": 1.0, "end": 3.0, "layer": 2, "attached_effects": [blur, script]}
	var pose := {"x": 960.0, "y": 540.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	Motion.apply("image", track, pose, 0.5, 2.0)
	_check(_near(float(pose.x), 960.0 + 300.0 + 60.0 + 12.0), "効果の入口から、帯の段・開始・付いている効果が渡る x=%s" % pose.x)


# スクリプト制御の効果1つ（帯に付ける形）。
func _script_item(source: String) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "スクリプト制御")
	item.filter_options["スクリプト"] = source
	return item


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
