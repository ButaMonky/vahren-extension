# スクリプト制御の「読む・計算する」関数（#2673 段階1）を確かめる試験。画面なしで ScriptControl.run / apply を呼ぶ。
# rand・getvalue・getinfo・getoption・getpoint・interpolation・RGB/HSV・ビット演算・print・global・bit・
# sx/sy の戻し方・頭書き（--track@ など）を調べる。
# 段階2a：setoption・getoption の本物の値、描画リスト（draw・drawpoly・clearbuffer・copybuffer・load の記録）、
# 見出しの値（カメラ制御の対象）、Canvas.present での global の掃除を調べる（描くことはまだしない）。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Motion := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")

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
	_stage2a_options()
	_stage2a_list()
	_stage2a_limits()
	_stage2a_global_and_heading()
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


# ---- 段階2a ----

# 描画リストの op の並び（"draw,poly" のように）。
func _ops(result: Dictionary) -> String:
	var names := []
	for op: Dictionary in result.get("list", []):
		names.append(str(op.op))
	return ",".join(names)


func _ox(source: String) -> Variant:
	var result := _go(source)
	if not str(result.get("problem", "x")).is_empty():
		print("  誤り: ", source, " → ", result.get("problem"))
		return null
	return result


func _stage2a_options() -> void:
	# 1：drawtarget・blend と、何もしなければ段階1の値
	var r := _go("obj.setoption('drawtarget','tempbuffer',100,50); obj.ox = (obj.getoption('drawtarget') == 'tempbuffer') and 1 or 0")
	_check(int(r.get("ox", 0)) == 1, "2a setoption drawtarget → tempbuffer")
	r = _go("obj.setoption('blend','add'); obj.ox = (obj.getoption('blend') == 'add') and 1 or 0")
	_check(int(r.get("ox", 0)) == 1, "2a setoption blend add")
	r = _go("obj.ox = obj.getoption('blend') + obj.getoption('billboard') + (obj.getoption('culling') and 100 or 0)"
		+ " + (obj.getoption('drawtarget') == 'framebuffer' and 1000 or 0)")
	_check(int(r.get("ox", 0)) == 1000, "2a 何もしなければ段階1の値（blend 0・billboard 0・culling 偽・framebuffer）")
	r = _go("obj.setoption('billboard', 3); obj.setoption('culling', 1); obj.ox = obj.getoption('billboard') * 10 + obj.getoption('culling')")
	_check(int(r.get("ox", 0)) == 31, "2a billboard・culling の値が読める")
	r = _go("obj.setoption('camera_param', {x = 5}); obj.ox = obj.getoption('camera_param').x")
	_check(int(r.get("ox", 0)) == 5, "2a camera_param の表が読める")
	r = _go("obj.setoption('なにか', 1); obj.setoption('camera_focus', 1); obj.ox = 1")
	_check(str(r.get("problem", "x")).is_empty(), "2a 知らない名前・camera_focus は何もしない")
	# 次の文では既定に戻る
	r = _go("obj.ox = obj.getoption('blend')")
	_check(int(r.get("ox", 1)) == 0, "2a 設定は文ごとに既定へ戻る")
	# 2：draw_state
	r = _go("obj.setoption('draw_state', true); obj.ox = obj.getoption('draw_state') and 1 or 0")
	_check(int(r.get("ox", 0)) == 1 and r.get("draw_state") == true, "2a draw_state が getoption と結果に出る")
	r = _go("obj.ox = obj.getoption('draw_state') and 1 or 0")
	_check(int(r.get("ox", 1)) == 0 and r.get("draw_state") == false, "2a 何もしなければ draw_state は偽")
	r = _go("obj.draw(); obj.ox = obj.getoption('draw_state') and 1 or 0")
	_check(int(r.get("ox", 0)) == 1 and r.get("draw_state") == true, "2a frm に描くと draw_state が真")
	r = _go("obj.setoption('drawtarget','tempbuffer',10,10); obj.draw(); obj.ox = obj.getoption('draw_state') and 1 or 0")
	_check(int(r.get("ox", 1)) == 0 and r.get("draw_state") == false, "2a tmp にだけ描いたときは draw_state は偽")


func _stage2a_list() -> void:
	# 3：draw 2回・clearbuffer・copybuffer・setoption(tmp)
	var r := _go("obj.draw(1, 2, 3, 0.5, 0.25, 10, 20, 30); obj.draw()")
	var list: Array = r.get("list", [])
	_check(_ops(r) == "draw,draw", "2a draw 2回の op の並び: " + _ops(r))
	if list.size() == 2:
		_check(list[0].v == [1.0, 2.0, 3.0, 0.5, 0.25, 10.0, 20.0, 30.0] and list[1].v == [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0],
			"2a draw の引数と省いた値")
		_check(list[0].to == "frm" and list[0].sampler == "clip" and list[0].blend == "none", "2a draw の描く先・サンプラー・合成の既定")
	r = _go("obj.setoption('drawtarget','tempbuffer',100,50); obj.setoption('blend', 3); obj.setoption('sampler','loop'); obj.draw()")
	list = r.get("list", [])
	_check(_ops(r) == "clear,draw", "2a tmp の大きさ指定は clear の op: " + _ops(r))
	if list.size() == 2:
		_check(list[0].buf == "tmp" and list[0].w == 100 and list[0].h == 50, "2a clear の tmp と大きさ")
		_check(list[1].to == "tmp" and list[1].blend == "mul" and list[1].sampler == "loop", "2a draw の to・blend（旧形式の数 3 は mul）・sampler")
	r = _go("obj.clearbuffer('obj', 50, 40, 0xff0000); obj.copybuffer('cache:a', 'object'); obj.copybuffer('tempbuffer', 'cache:a')")
	list = r.get("list", [])
	_check(_ops(r) == "clear,copy,copy", "2a clearbuffer・copybuffer の op: " + _ops(r))
	if list.size() == 3:
		_check(list[0].buf == "obj" and list[0].w == 50 and list[0].h == 40 and list[0].color == 0xff0000, "2a clear の中身")
		_check(list[1].dst == "cache:a" and list[1].src == "obj" and list[2].dst == "tmp" and list[2].src == "cache:a",
			"2a copy の先と元（長い名前は短い名前に）")
	_check(r.get("obj_changed") == true, "2a 物の画像を差し替えると obj_changed")
	r = _go("obj.ox = 5")
	_check(_ops(r) == "" and r.get("obj_changed") == false and r.get("effect_all") == false, "2a 何も描かない文は list が空")
	r = _go("obj.effect(); obj.ox = 1")
	_check(r.get("effect_all") == true, "2a obj.effect() で effect_all")
	r = _go("local a = obj.copybuffer('foo', 'obj'); obj.ox = a and 1 or 0")
	_check(int(r.get("ox", 1)) == 0, "2a 知らない名前の copybuffer は false")
	r = _go("obj.load('figure', '円', 0xffffff, 80); obj.draw()")
	list = r.get("list", [])
	_check(_ops(r) == "load,draw" and list[0].kind == "figure" and list[0].w == 80 and list[0].img == 1 and list[1].img == 1,
		"2a load figure と、その後の draw の画像番号")
	# 段階2e：image: は作品のフォルダの中の読める画像だけ。試験で一時フォルダに PNG を作って、そこを作品のフォルダにする。
	var assets := load("res://scripts/strategy/cutscene_script_assets.gd")
	var old_root: String = assets.root
	var folder := "user://api-image-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var tiny := Image.create(4, 3, false, Image.FORMAT_RGBA8)
	tiny.save_png(folder.path_join("a.png"))
	assets.root = folder
	r = _go("obj.copybuffer('obj', 'image:a.png')")
	_check(_ops(r) == "load,copy" and r.list[0].kind == "image" and r.list[1].img == r.list[0].img, "2a image: は load の op を先に出す")
	assets.root = old_root
	DirAccess.remove_absolute(folder.path_join("a.png"))
	DirAccess.remove_absolute(folder)
	# 悪い入力：行の長さが不揃い・循環する表・関数を渡しても止まらず、変な物を Godot へ渡さない
	r = _go("local a = {0,0,0,0,0}\nobj.drawpoly({a, a, a, a, {0,0,0}, a, a, a})")
	_check(str(r.get("problem", "")).is_empty() and r.get("list", []).size() == 1, "2a drawpoly 不揃いの行は手前の4つだけ使う")
	r = _go("local t = {}\nt[1] = t\nobj.drawpoly({t, t, t, t})\nobj.draw(t, print, t)")
	_check(str(r.get("problem", "")).is_empty(), "2a 循環する表・関数を渡しても誤りにならない")
	r = _go("local f = function() end\nlocal row = {f,0,0,0,0}\nobj.drawpoly({row,row,row,row})")
	_check(str(r.get("problem", "")).is_empty() and r.get("list", []).is_empty(), "2a 数でない値の行は使わない")
	# drawpoly の4つの形
	r = _go("obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0)")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].form == 1 and list[0].n == 4 and list[0].data.size() == 20 and list[0].uv_unit == "pixel",
		"2a drawpoly 形1（引数で1枚、UV 省略）")
	r = _go("obj.drawpoly(0,0,0, 1,0,0, 1,1,0, 0,1,0, 0,0, 9,0, 9,9, 0,9, 0.5)")
	list = r.get("list", [])
	_check(list.size() == 1 and absf(float(list[0].alpha) - 0.5) < 1e-9 and list[0].data[3] == 0.0 and list[0].data[8] == 9.0,
		"2a drawpoly 形1（UV と透明度つき）")
	var row20 := "{" + ",".join(range(20).map(func(i: int) -> String: return str(i))) + "}"
	r = _go("obj.drawpoly({" + row20 + "," + row20 + "}, 0.5)")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].form == 2 and list[0].n == 4 and list[0].count == 2 and list[0].stride == 5
			and list[0].data.size() == 40 and not list[0].color, "2a drawpoly 形2（四角形の表・20個）")
	var row28 := "{" + ",".join(range(28).map(func(i: int) -> String: return str(i))) + "}"
	r = _go("obj.drawpoly({" + row28 + "})")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].form == 2 and list[0].color and list[0].stride == 7, "2a drawpoly 四角形の表・28個は色つき")
	var row32 := "{" + ",".join(range(32).map(func(i: int) -> String: return str(i))) + "}"
	r = _go("obj.drawpoly({" + row32 + "})")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].normal and list[0].stride == 8, "2a drawpoly 四角形の表・32個は法線つき")
	var row40 := "{" + ",".join(range(40).map(func(i: int) -> String: return str(i))) + "}"
	r = _go("obj.drawpoly({" + row40 + "})")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].color and list[0].normal and list[0].stride == 10, "2a drawpoly 四角形の表・40個は色と法線")
	var vertices := "{0,0,0,0,0},{1,0,0,1,0},{1,1,0,1,1},{0,1,0,0,1},{9,9,0,0,0}"
	r = _go("obj.drawpoly({" + vertices + "})")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].form == 3 and list[0].n == 4 and list[0].count == 1 and list[0].data.size() == 20 and list[0].uv_unit == "unit",
		"2a drawpoly 形3（頂点の表）：割り切れない余りは捨てる")
	r = _go("obj.drawpoly({" + vertices + "}, 3, 0.25)")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].n == 3 and list[0].count == 1 and list[0].data.size() == 15 and absf(float(list[0].alpha) - 0.25) < 1e-9,
		"2a drawpoly 形3：三角形（頂点数 3）と透明度。余りは捨てる")
	var colored := "{0,0,0,1,0,0,1},{1,0,0,1,0,0,1},{1,1,0,1,0,0,1},{0,1,0,1,0,0,1}"
	r = _go("obj.drawpoly({" + colored + "})")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].form == 3 and list[0].color and list[0].stride == 7 and list[0].data.size() == 28, "2a drawpoly 色つきの頂点（7個）")
	# 混ざった形は最初の形だけ
	r = _go("obj.drawpoly({{0,0,0,0,0},{1,2,3},{1,0,0,1,0},{1,1,0,1,1},{0,1,0,0,1}})")
	list = r.get("list", [])
	_check(list.size() == 1 and list[0].count == 1 and list[0].data.size() == 20, "2a 混ざった形は最初の形だけ使う")
	r = _go("obj.drawpoly({{1,2,3}})")
	_check(_ops(r) == "" and str(r.get("problem", "x")).is_empty(), "2a 知らない形は捨てて誤りにしない")


func _stage2a_limits() -> void:
	# 4：上限
	var r := _go("for i = 1, 5000 do obj.draw() end")
	_check(str(r.get("problem", "x")).is_empty() and r.get("list", []).size() == 4096, "2a draw 5000 回で 4096 個（誤りにならない）: %s" % r.get("problem"))
	r = _go("local q = {" + ",".join(range(20).map(func(i: int) -> String: return str(i))) + "}\nlocal t = {}\nfor i = 1, 20000 do t[i] = q end\nobj.drawpoly(t)")
	var list: Array = r.get("list", [])
	_check(str(r.get("problem", "x")).is_empty() and list.size() == 1 and list[0].count == 16384,
		"2a 四角形 20000 個で 16384 個（誤りにならない）: %s" % r.get("problem"))
	r = _go("obj.ox = 1")
	_check(str(r.get("problem", "x")).is_empty(), "2a 上限のあとも次の文は動く")
	# cache の名前は 16 個まで
	r = _go("local n = 0\nfor i = 1, 20 do if obj.copybuffer('cache:' .. i, 'obj') then n = n + 1 end end\nobj.ox = n")
	_check(int(r.get("ox", 0)) == 16, "2a cache の名前は 16 個まで")
	# 5：呼んだ時の値と最後の値の差
	r = _go("obj.ox=-300; obj.draw(); obj.ox=300; obj.draw()")
	list = r.get("list", [])
	_check(list.size() == 2 and absf(float(list[0].d.ox) + 600.0) < 1e-9 and absf(float(list[1].d.ox)) < 1e-9,
		"2a 呼んだ時の値との差 d.ox（-600 と 0）")
	r = _go("obj.zoom = 0.5; obj.draw(); obj.zoom = 2; obj.alpha = 0.5; obj.draw()")
	list = r.get("list", [])
	_check(list.size() == 2 and absf(float(list[0].d.zoom) - 0.25) < 1e-9 and absf(float(list[1].d.zoom) - 1.0) < 1e-9
			and absf(float(list[0].d.alpha) - 2.0) < 1e-9, "2a zoom・alpha は比")
	# 命令数の上限は今までどおり働く（pcall でも逃げられない）
	r = _go("repeat pcall(function() obj.draw(); while true do end end) until false")
	_check(not str(r.get("problem", "")).is_empty(), "2a 描く命令のあとでも命令数の上限で止まる")
	# 呼び出し元（apply）の写しの段は今までどおり
	var item := _script_item("obj.draw(100, 0)")
	var pose := {"x": 960.0, "y": 540.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	var extra: Array = ScriptControl.apply(item, pose, 1.0, 4.0, 7)
	_check(extra.size() == 1 and extra[0].has("script_draw") and extra[0].filter_name == "スクリプト制御(描画)", "2b apply は描画の段を返す")


func _stage2a_global_and_heading() -> void:
	# 6：Canvas.present で global を空にする
	_go("global.a = 1")
	var kept := _go("obj.ox = (global.a == '1') and 1 or 0")
	_check(int(kept.get("ox", 0)) == 1, "2a global が次の文に残る（前提）")
	var canvas := Canvas.new()
	canvas.present({"duration": 1.0, "tracks": []})
	var cleared := _go("obj.ox = (global.a == nil) and 1 or 0")
	_check(int(cleared.get("ox", 0)) == 1, "2a Canvas.present のあと global.a は nil")
	canvas.free()
	# 7：帯の見出しの「カメラ制御の対象」
	var script := _script_item("obj.ox = (obj.getoption('enable_camera') and 1 or 0) + (obj.getoption('clipping_upper_object') and 10 or 0)")
	var pose := {"x": 0.0, "y": 0.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	var track := {"id": "t", "start": 0.0, "end": 2.0, "layer": 0, "attached_effects": [script], "heading": {"camera": false}}
	Motion.apply("image", track, pose, 0.5, 2.0)
	_check(_near(float(pose.x), 0.0), "2a カメラ制御の対象を切った帯で enable_camera は偽 x=%s" % pose.x)
	pose = {"x": 0.0, "y": 0.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	track.erase("heading")
	Motion.apply("image", track, pose, 0.5, 2.0)
	_check(_near(float(pose.x), 1.0), "2a 既定の帯で enable_camera は真 x=%s" % pose.x)
	pose = {"x": 0.0, "y": 0.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
	track["heading"] = {"upper": true}
	Motion.apply("image", track, pose, 0.5, 2.0)
	_check(_near(float(pose.x), 11.0), "2a 上のオブジェクトでクリッピングが入った帯で clipping_upper_object は真 x=%s" % pose.x)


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
