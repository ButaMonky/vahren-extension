# obj.setanchor（画面なし）：点の座標を文の変数に入れ、下見の点の記録を pose.script_anchors に残す（#2673 段階5e）。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Motion := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

const TITLE := "スクリプト制御"
const POS := "--value@pos:座標,{}\n"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	_table_variable()
	_priority()
	_sliders()
	_fixed()
	_options()
	_apply()
	_limits()
	_manual_like()
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _run(source: String, saved: Variant = null, size := Vector2(200, 100)) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 1.0, 4.0, 7, {"size": size})
	if saved != null:
		values["script_values"] = saved
	var result := ScriptControl.run(source, values)
	if not str(result.get("problem", "x")).is_empty():
		print("文の誤り: ", result.get("problem"))
	return result


# 文の式の値（tostring）が expected になるかを確かめる。
func _lua(source: String, expression: String, expected: String, label: String, saved: Variant = null,
		size := Vector2(200, 100)) -> Dictionary:
	var code := "%s\nlocal got = tostring(%s)\nif got == %s then obj.ox = 1 else print(got) end" % [source,
		expression, var_to_str(expected)]
	var result := _run(code, saved, size)
	_check(str(result.get("problem", "x")).is_empty() and float(result.get("ox", 0.0)) == 1.0, label)
	return result


func _anchors(source: String, saved: Variant = null, size := Vector2(200, 100)) -> Array:
	return _run(source, saved, size).get("anchors", [])


func _table_variable() -> void:
	var source := POS + "local n = obj.setanchor('pos', 3, 'loop')"
	var join := "n .. '/' .. #pos .. '/' .. (pos[1]+pos[2]+pos[3]+pos[4]+pos[5]+pos[6] < 1e9 and 'ok' or '')"
	var result := _lua(source, join, "3/6/ok", "pos[1]〜pos[6] を読めて戻り値 3")
	var anchors: Array = result.get("anchors", [])
	_check(anchors.size() == 1, "記録は1件 %s" % [anchors])
	if anchors.size() == 1:
		var a: Dictionary = anchors[0]
		_check(a.name == "pos" and a.keys == ["pos"] and a.source == "table" and a.stride == 2 and a.points.size() == 6
			and a.line == "loop" and a.block == "" and a.color == null and a.mesh.is_empty(), "記録の中身 %s" % a)


func _priority() -> void:
	var call := "obj.setanchor('pos', 2, {5,6,7,8})"
	var join := "table.concat(pos, ',')"
	_lua(POS + "pos = {1,2,3,4}\n" + call, join, "10,20,30,40", "保存した値が先",
		{"pos": "{10,20,30,40}"})
	_lua("pos = {1,2,3,4}\n" + call, join, "10,20,30,40", "頭書きに無い名前の保存した値", {"pos": "{10,20,30,40}"})
	_lua("pos = {1,2,3,4}\n" + call, join, "1,2,3,4", "個数の合わない保存は使わない", {"pos": "{10,20}"})
	_lua("pos = {1,2,3,4}\n" + call, join, "1,2,3,4", "数でない保存は使わない", {"pos": "{10,20,30,'a'}"})
	_lua("pos = {1,2,3,4}\n" + call, join, "1,2,3,4", "変数の値が引数より先")
	_lua("pos = {1,2}\n" + call, join, "5,6,7,8", "個数が合わなければ引数の座標")
	_lua(POS + "obj.setanchor('pos', 1)", join, "0,0", "1個は中心")
	_lua(POS + "local n = obj.setanchor(string.rep(' ', 300) .. 'a,b', 2)", "n", "0", "長すぎる名前は何もせず 0")
	_lua(POS + "local n = obj.setanchor('pos', 2, 'color', 1e300)", "n", "2", "整数にできない色でも誤りにしない")
	# 短い辺の半分 = 50。上から時計回り。
	_lua(POS + "obj.setanchor('pos', 4)", join, "0.0,-50.0,50.0,0.0,0.0,50.0,-50.0,0.0", "4個は円の上",
		null, Vector2(100, 100))
	_lua(POS + "obj.setanchor('pos', 2)", "pos[2]", "-150.0", "半径は短い辺の半分", null, Vector2(400, 300))
	_lua(POS + "obj.setanchor('pos', 2)", "pos[2]", "-50.0", "半径は最小 50", null, Vector2(20, 20))
	_lua(POS + "obj.setanchor('pos', 2, 'xyz')", "#pos .. ',' .. pos[3] .. ',' .. pos[6]", "6,0,0", "3D は z=0")


func _sliders() -> void:
	var head := "--track@x:X,-100,100,10\n--track@y:Y,-100,100,20\n--track@z:Z,-100,100,30\n"
	var a := _anchors(head + "obj.setanchor('x,y', 0)")
	_check(a.size() == 1 and a[0].keys == ["x", "y"] and a[0].stride == 2 and a[0].points == [10.0, 20.0]
		and a[0].source == "sliders", "x,y %s" % [a])
	a = _anchors(head + "obj.setanchor('x,y,z', 1)", {"y": 55.0})
	_check(a.size() == 1 and a[0].keys == ["x", "y", "z"] and a[0].stride == 3 and a[0].points == [10.0, 55.0, 30.0],
		"x,y,z と保存した値 %s" % [a])
	_lua(head + "local n = obj.setanchor('x,y', 1)", "n", "1", "つまみの戻り値は 1")
	_check(_anchors(head + "obj.setanchor('x,none', 1)").is_empty(), "無い名前は出さない")
	var old := "--track0:A,0,100,1\n--track1:B,0,100,2\n--track2:C,0,100,3\n"
	a = _anchors(old + head + "obj.setanchor('track', 0, 'line')")
	_check(a.size() == 1 and a[0].keys == ["track0", "track1"] and a[0].points == [1.0, 2.0] and a[0].name == "track"
		and a[0].line == "line", "track は旧形式 %s" % [a])
	a = _anchors(old + "obj.setanchor('track', 0, 'xyz')")
	_check(a.size() == 1 and a[0].keys == ["track0", "track1", "track2"] and a[0].stride == 3
		and a[0].points == [1.0, 2.0, 3.0], "track の xyz %s" % [a])
	a = _anchors(head + "obj.setanchor('track', 0)")
	_check(a.size() == 1 and a[0].keys == ["x", "y"] and a[0].points == [10.0, 20.0], "旧形式が無ければ先頭から %s" % [a])
	a = _anchors(head + "obj.setanchor('track', 0, 'xyz')")
	_check(a.size() == 1 and a[0].keys == ["x", "y", "z"], "旧形式が無い xyz")
	_check(_anchors("obj.setanchor('track', 0)").is_empty(), "つまみが無ければ何もしない")


func _fixed() -> void:
	var result := _lua("local t = {1,2,3,4,5,6}\nlocal n = obj.setanchor(t, 3, 'line')", "n", "3", "表を直接渡す")
	var a: Array = result.get("anchors", [])
	_check(a.size() == 1 and a[0].source == "fixed" and a[0].keys.is_empty() and a[0].points.size() == 6,
		"動かせない記録 %s" % [a])
	a = _anchors("obj.setanchor({1,2}, 1)\nobj.setanchor({3,4}, 1)")
	_check(a.size() == 2, "表を直接渡したものは別々に残る")
	a = _anchors(POS + "obj.setanchor('pos', 1)\nobj.setanchor('pos', 2)")
	_check(a.size() == 1 and a[0].points.size() == 4, "同じ名前は最後の1回 %s" % [a])


func _options() -> void:
	var a := _anchors(POS + """obj.setanchor('pos', 2, 'mesh', 3, 4, 'color', 0x112233, 'xyz', 'offset', 5, 6,
'screen', 'small', 'inout', 'snap', 'target', 'unknown', 'star')""")
	_check(a.size() == 1, "オプション付き")
	if a.size() == 1:
		var r: Dictionary = a[0]
		_check(r.mesh == [3, 4] and r.color == Color8(0x11, 0x22, 0x33) and r.stride == 3 and r.points.size() == 6
			and r.offset == [5.0, 6.0, 0.0] and r.screen and r.small and r.inout and r.snap and r.target
			and r.line == "star", "読み方 %s" % r)
	a = _anchors(POS + "obj.setanchor('pos', 1, 'rgba', 0x80112233, 'offset.xyz', 1, 2, 3, 'arm')")
	_check(a.size() == 1 and a[0].color == Color8(0x11, 0x22, 0x33, 0x80) and a[0].offset == [1.0, 2.0, 3.0]
		and a[0].line == "arm" and not a[0].screen and a[0].stride == 2, "rgba と offset.xyz %s" % [a])


func _item(source: String, saved: Variant = null) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	if saved != null:
		item["script_values"] = saved
	return item


func _apply() -> void:
	var first := _item(POS + "obj.setanchor('pos', 1)\nobj.ox = 1")
	var off := _item(POS + "obj.setanchor('pos', 1)")
	off.enabled = false
	var second := _item("@甲\nobj.ox = 0\n@乙\nobj.setanchor('p', 1)", {"@": "乙"})
	var band := _item(POS + "obj.setanchor('pos', 2)", {"pos": "{1,2,3,4}"})
	band.merge({"id": "band", "start": 0.0, "end": 4.0, "layer": 2}, true)
	var track := {"id": "word", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 540.0, "text": "霧"}, "attached_effects": [first, off, second]}
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [track, band]}
	var found := Cuts._band_effects(shot, 1.0, 4.0, {}, [])
	var pose := {"x": 960.0, "y": 540.0}
	Motion.apply("text", track, pose, 1.0, 4.0, found.get("word", []), shot)
	var a: Array = pose.get("script_anchors", [])
	var seen := a.map(func(r: Dictionary) -> Array: return [r.band, r.order, r.name, r.block])
	_check(seen == [["", 0, "pos", ""], ["", 1, "p", "乙"], ["band", 2, "pos", ""]], "band と order %s" % [seen])
	_check(a.size() == 3 and a[2].points == [1.0, 2.0, 3.0, 4.0], "単独の効果帯の保存した座標")
	var plain := {"x": 960.0, "y": 540.0}
	ScriptControl.apply(_item("obj.ox = 1"), plain, 1.0, 4.0, 7)
	_check(not plain.has("script_anchors"), "使わない文は鍵を足さない")


func _limits() -> void:
	_lua(POS + "local n = obj.setanchor('pos', 100)", "n .. ',' .. #pos", "64,128", "1回は 64 点")
	var a := _anchors("local n = 0\nfor i = 1, 20 do n = n + obj.setanchor('p' .. i, 1) end")
	_check(a.size() == 16, "16 回まで %d" % a.size())
	_lua("local n = 0\nfor i = 1, 6 do n = n + obj.setanchor('p' .. i, 60) end", "n", "256", "合計 256 点")
	_lua("", "obj.setanchor('a')", "nil", "数が無ければ nil")
	_check(_anchors("obj.setanchor('a')").is_empty(), "数が無ければ記録しない")
	_lua("", "obj.setanchor('math', 1)", "0", "道具の名前は書き換えない")
	_lua("obj.setanchor('obj', 1)", "type(obj.setanchor)", "function", "obj は書き換えない")
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 1.0, 4.0, 7)
	var text := ScriptControl.expand_text("甲<?p = nil\nlocal r = obj.setanchor('p', 2)\nmes(tostring(r))\nmes(tostring(p))?>", values)
	_check(text == "甲nilnil", "本文の中では何もしない %s" % text)


# 説明書の使い方に似せた文（多角形の頂点を動かせるようにする）。
func _manual_like() -> void:
	var source := """--track@num:頂点の数,3,8,4,1
--value@corner:頂点,{}
local count = obj.setanchor("corner", num, "loop")
local sum = 0
for i = 0, count - 1 do
  sum = sum + corner[i * 2 + 1] + corner[i * 2 + 2]
end
obj.load("figure", "四角形", 0xffffff, 100)
obj.setanchor("corner", num, "loop", "color", 0xff0000)
obj.draw(sum * 0, 0)"""
	var result := _run(source)
	_check(str(result.get("problem", "x")).is_empty() and result.get("anchors", []).size() == 1
		and result.anchors[0].points.size() == 8, "似せた文が動く %s" % result.get("problem", ""))
	_check(_run("--track0:X,-100,100,0\n--track1:Y,-100,100,0\nobj.setanchor('track', 0, 'line')\nobj.ox = obj.track0",
		{"track0": 25.0}).get("ox") == 25.0, "旧形式の似せた文")
