# スクリプト制御の輪郭の座標（outline.get、#2673 段階7）。画面なし。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Pixels := preload("res://scripts/strategy/cutscene_script_pixels.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	Pixels.reset_for_tests()
	# 40×20 の透明な絵の中に、左上 (5,5) から 10×8 の四角を1つ。
	var one := "obj.clearbuffer('obj',40,20)\nfor y=5,12 do for x=5,14 do obj.putpixel(x,y,0xffffff,1) end end\n"
	var bounds := "local loops, n = outline.get()\nlocal l, t, r, b = 999, 999, -999, -999\n"\
		+ "for _, p in ipairs(loops[1] or {}) do l, t, r, b = math.min(l,p.x), math.min(t,p.y), math.max(r,p.x), math.max(b,p.y) end\n"
	var result := _lua(one + bounds + "obj.ox, obj.oy, obj.oz, obj.rx, obj.ry = l, t, r, b, n")
	_check(result.problem == "" and result.ry == 1.0 and result.ox == -15.0 and result.oy == -5.0 and result.oz == -5.0
		and result.rx == 3.0, "四角1つの輪郭は、中心を 0 にした角の座標 %s" % [result])
	result = _lua(one + "for y=2,4 do for x=30,33 do obj.putpixel(x,y,0xffffff,1) end end\nlocal _, n = outline.get()\nobj.ox = n")
	_check(result.problem == "" and result.ox == 2.0, "離れた2つは線が2本 %s" % [result])
	result = _lua("obj.clearbuffer('obj',40,20)\nlocal loops, n = outline.get()\nobj.ox, obj.oy = n, #loops")
	_check(result.problem == "" and result.ox == 0.0 and result.oy == 0.0, "透明だけの絵は線なし %s" % [result])
	result = _lua(one + "for y=5,12 do for x=5,14 do obj.putpixel(x,y,0xffffff,0.3) end end\n"
		+ "local _, a = outline.get()\nlocal _, b = outline.get(10)\nobj.ox, obj.oy = a, b")
	_check(result.problem == "" and result.ox == 0.0 and result.oy == 1.0, "しきい値より薄い所は入らない %s" % [result])
	result = _lua(one + "local n = 0\nfor i=1,6 do local _, c = outline.get()\n n = n + c end\nobj.ox = n")
	_check(result.problem == "" and result.ox == 4.0, "1回の文で4回まで %s" % [result])
	result = _lua(one + "local loops = outline.get('a', 'b')\nobj.ox = #loops")
	_check(result.problem == "" and result.ox == 1.0, "数でない引数は既定値 %s" % [result])
	# 点が多すぎる線があっても、後ろの小さい線は出る。
	var jagged := "obj.clearbuffer('obj',2400,60)\nfor x=0,2399 do obj.putpixel(x,0,0xffffff,1) end\n"\
		+ "for x=0,2399,2 do for y=1,6 do obj.putpixel(x,y,0xffffff,1) end end\n"\
		+ "for y=40,45 do for x=10,15 do obj.putpixel(x,y,0xffffff,1) end end\n"
	result = _lua(jagged + "local loops, n = outline.get(127, 0.5)\nobj.ox, obj.oy = n, #(loops[1] or {})")
	_check(result.problem == "" and result.ox == 1.0 and result.oy == 4.0, "入り切らない線は飛ばす %s" % [result])
	var disc := "obj.clearbuffer('obj',60,60)\nfor y=0,59 do for x=0,59 do if (x-30)^2+(y-30)^2<400 then obj.putpixel(x,y,0xffffff,1) end end end\n"
	result = _lua(disc + "local a = outline.get(127, 0.5)\nlocal b = outline.get(127, 8)\nobj.ox, obj.oy = #a[1], #b[1]")
	_check(result.problem == "" and result.oy < result.ox, "粗くすると点が減る %s" % [result])
	result = _lua("obj.clearbuffer('obj',2000,1100,0xffffff)\nlocal _, n = outline.get()\nobj.ox = n")
	_check(result.problem == "" and result.ox == 0.0, "1920×1080 より大きい絵は空 %s" % [result])
	_check(Pixels.open_count() == 0, "文が終われば記憶は空")
	Pixels.reset_for_tests()
	print("cutscene_script_s7_outline: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _lua(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"size": Vector2(40, 20), "script_order": 0})
	return ScriptControl.run(source, values)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
