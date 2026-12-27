# スクリプトの頭書き（--track@ など）の読み手 cutscene_script_header.gd を確かめる試験（#2673 段階5a）。画面なし。
extends SceneTree

const Header := preload("res://scripts/strategy/cutscene_script_header.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_new_kinds()
	_defaults()
	_legacy_forms()
	_comments()
	_blocks()
	_resolve_values()
	_broken()
	_color_lists()
	_hides()
	_types()
	_in_lua()
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


# 1行の頭書きの最初の項目。
func _first(line: String) -> Dictionary:
	var items: Array = Header.parse(line).items
	return {} if items.is_empty() else items[0]


func _has(item: Dictionary, expect: Dictionary) -> bool:
	for key: String in expect:
		if not item.has(key) or typeof(item[key]) != typeof(expect[key]) or item[key] != expect[key]:
			print("  違い: ", key, " 期待 ", expect[key], " 実際 ", item.get(key))
			return false
	return true


# 3.2 の表の各行。
func _new_kinds() -> void:
	_check(_has(_first("--track@vx:移動::X速度,-10,10,0.5,0.01,なし,0.5"), {"type": "track", "name": "vx", "label": "X速度",
		"min": -10.0, "max": 10.0, "default": 0.5, "step": 0.01, "zero": "なし"}), "track：全部の項目")
	_check(_has(_first("--track@a:A,0,100,5"), {"step": 1.0}) and _has(_first("--track@a:A,0,1,0.25"), {"step": 0.01}), "track：単位を省くと桁から")
	_check(Header.parse("--track@x:X,0,1,0\n--trackgroup@x,y,z:組").items.size() == 1, "trackgroup は項目を足さない")
	_check(_has(_first("--check@g:設定::重力,0"), {"type": "check", "label": "重力", "default": 0}), "check：0/1")
	_check(_has(_first("--check@s:速度,true"), {"default": true}), "check：真偽")
	_check(_has(_first("--checksection@c:区間,false,true"), {"type": "check", "default": false}), "checksection はチェック")
	_check(_has(_first("--color@col:図形色,0xff8800"), {"type": "color", "label": "図形色", "default": 0xff8800}), "color")
	var list := _first("--colorlist@list:基準色|中間色,0xffffff|0x888888,4,position")
	_check(_has(list, {"type": "colorlist", "label": "基準色", "count": 2, "max_count": 4}) and list.labels == ["基準色", "中間色"]
		and not list.has("fixed") and not list.has("alpha"), "colorlist")
	for kind: String in ["file", "folder"]:
		_check(_has(_first("--%s@p:場所::パス" % kind), {"type": kind, "label": "パス", "default": ""}), kind)
	_check(_has(_first("--font@f:フォント名,MS UI Gothic"), {"type": "font", "default": "MS UI Gothic"}), "font")
	_check(_has(_first("--figure@g:先端図形,三角形"), {"type": "figure", "default": "三角形"}), "figure")
	var select := _first("--select@d:方向::装飾=1,上=0,下=1,左=2")
	_check(_has(select, {"type": "select", "label": "装飾", "default": 1}) and select.choices.size() == 3
		and select.choices[2].label == "左" and select.choices[2].value == 2, "select")
	_check(_has(_first("--text@t:テキスト,あ,い"), {"type": "text", "default": "あ,い"}), "text はカンマごと既定")
	_check(_has(_first("--string@t:文字列,abc"), {"type": "string", "default": "abc"}), "string")
	_check(_has(_first("--value@n:数値,0"), {"type": "value", "label": "数値", "default": 0}), "value")
	var parsed: Dictionary = Header.parse("--group:座標,false\n--group\n--group@g:組\n--separator:線\n--separator@s:中心::線2\n--information:説明 1.0\n"
		+ "--label:あ\n--hidemenu\n--require:2003500\n--script:lua\n--filter\n--data@d:8\n--unknown@u:x")
	var items: Array = parsed.items
	_check(items.size() == 5 and _has(items[0], {"type": "group", "label": "座標", "open": false, "name": ""})
		and _has(items[1], {"type": "group_end"}) and _has(items[2], {"type": "group", "name": "g", "label": "組", "open": true})
		and _has(items[3], {"type": "separator", "label": "線"}) and _has(items[4], {"name": "s", "label": "線2"}), "group・separator・読み飛ばす行")
	_check(parsed.information == ["説明 1.0"], "information")


func _defaults() -> void:
	_check(_has(_first("--select@s:種類,A=5,B=7"), {"default": 5}), "select：既定を省くと最初の値")
	_check(_has(_first("--select@s:種類,A=x,B=y"), {"default": "x"}), "select：文字の値")
	var color := _first("--color@c:色,nil")
	_check(color.has("default") and color.default == null and color.undefined == true, "color：nil は未指定")
	_check(_has(_first("--color@c:色,0xffffffff,alpha|undefined"), {"default": 0xffffffff, "alpha": true, "undefined": true}), "color：alpha|undefined")
	_check(_has(_first("--text@t:文字,1行目\\n2行目\\tそのまま"), {"default": "1行目\n2行目\\tそのまま"}), "text：\\n だけ改行")
	_check(_has(_first("--string@t:文字,\"タブ\\tと\\\\nと\\\"引用\\\"\\n\""), {"default": "タブ\tと\\nと\"引用\"\n"}), "string：引用符の中の読み替え")
	var table := _first("--value@t:配列,{1, {2, 3}, x = 4}")
	_check(table.default is Dictionary and table.default[1] == 1 and table.default[2][2] == 3 and table.default["x"] == 4, "value：表")
	_check(not _first("--value@b:悪い,os.exit()").has("default") and not _first("--value@b:無し").has("default"), "value：読めなければ既定なし")


func _legacy_forms() -> void:
	var parsed: Dictionary = Header.parse("--track0:幅,0,100,25,1\n--track3:奥,0,10,2\n--check0:有効,1\n--check2:別,0\n--color:0x102030\n--file:\n"
		+ "--dialog:座標,local pos={0;150};使う/chk,local use=1;色/col,c=0xff0000;図形/fig,f=\"円\";書体/font,n=Arial;名前,nm=\"a;b\";\n--param:p=3;local q=\"z\";")
	var by := {}
	for item: Dictionary in parsed.items:
		by[item.name] = item
	_check(_has(by["track0"], {"type": "track", "label": "幅", "default": 25.0, "max": 100.0, "legacy": true})
		and _has(by["track3"], {"default": 2.0}), "旧 --track0:〜")
	_check(_has(by["check0"], {"type": "check", "default": true, "legacy": true}) and _has(by["check2"], {"default": false}), "旧 --check0:")
	_check(_has(by["color"], {"type": "color", "label": "色", "default": 0x102030}), "旧 --color:")
	_check(_has(by["file"], {"type": "file", "label": "ファイル", "default": ""}), "旧 --file:")
	_check(by["pos"].type == "value" and by["pos"].default[2] == 150 and by["pos"].label == "座標", "dialog：local 付きの表")
	_check(_has(by["use"], {"type": "check", "label": "使う", "default": 1}), "dialog：/chk")
	_check(_has(by["c"], {"type": "color", "default": 0xff0000}), "dialog：/col")
	_check(_has(by["f"], {"type": "figure", "default": "円"}) and _has(by["n"], {"type": "font", "default": "Arial"}), "dialog：/fig・/font")
	_check(_has(by["nm"], {"type": "value", "default": "a;b"}), "dialog：文字の中の ;")
	_check(_has(by["p"], {"type": "param", "default": 3}) and _has(by["q"], {"default": "z"}), "param")
	var quoted := {}
	for item: Dictionary in Header.parse("--dialog:Bob's size,a=1;width,w=2;").items:
		quoted[item.name] = item
	_check(quoted.has("a") and quoted.has("w") and _has(quoted["a"], {"default": 1}) and _has(quoted["w"], {"default": 2}),
		"dialog：項目名の ' で区切りを失わない")
	var values: Dictionary = Header.resolve(parsed, {})
	_check(values.old["track0"] == 25.0 and values.old["check0"] == true and values.old["check2"] == false
		and values.vars["color"] == 0x102030 and values.vars["p"] == 3 and not values.vars.has("track0") and values.track_vars.is_empty(), "旧形式の行き先")


func _comments() -> void:
	var source := "--[[pixelshader@psmain:\n@bad\n--track@in:中,0,1,1\nfloat4 x;\n]]\n\n--[==[\n]]\n]==]\n--[[ 1行 ]]\n--track@after:後,0,1,1\nobj.ox = after\n--track@late:遅い,0,1,1"
	var parsed: Dictionary = Header.parse(source)
	_check(parsed.items.size() == 1 and parsed.items[0].name == "after", "複数行の注釈を飛ばし、本体の後ろは読まない %s" % [parsed.items])
	_check(parsed.blocks.is_empty() and parsed.block == "" and parsed.body == source, "区切りの無い文は body が元のまま")
	_check(Header.parse("--[[\n]] obj.ox = 1\n--track@a:A,0,1,1").items.is_empty(), "注釈を閉じた行の後ろが文なら本体")
	_check(Header.parse("--[[\n--track@a:A,0,1,1").items.is_empty(), "閉じない注釈")


func _blocks() -> void:
	var source := "-- 見出し\r\n@震える\r\n--track0:幅,0,50,30\r\nobj.ox = 1\r\n@振り子\r\n--track0:角度,0,90,5\r\n--track1:速さ,0,90,45\r\nobj.ox = 2\r\n@震える\r\nobj.ox = 3\r\n"
	var first: Dictionary = Header.parse(source)
	_check(first.blocks == PackedStringArray(["震える", "振り子"]) and first.block == "震える", "区切りの名前と最初の区切り")
	_check(first.items.size() == 1 and first.items[0].label == "幅" and first.body.contains("obj.ox = 1") and not first.body.contains("obj.ox = 2"), "最初の区切りの本文と項目（同じ名前は最初）")
	var second: Dictionary = Header.parse(source, "振り子")
	_check(second.block == "振り子" and second.items.size() == 2 and second.body.contains("obj.ox = 2") and not second.body.contains("@"), "選んだ区切り")
	_check(Header.parse(source, "無い").block == "震える", "無い名前は最初")
	_check(Header.parse("obj.ox = 1\n@a").blocks.is_empty() and Header.parse("@\nobj.ox = 1").blocks.is_empty(), "先頭が @名前 でなければ区切らない")


func _resolve_values() -> void:
	var source := "--track@track0:t,0,10,3\n--check@on:on,0\n--check@b:b,false\n--value@v:v,{1}\n--select@s:s,A=2,B=1.5,C=x\n--color@c:c,nil\n--color@d:d,0x10"
	var parsed: Dictionary = Header.parse(source)
	var before := var_to_str(parsed)
	var stored := {"track0": 99.0, "on": true, "b": 1.0, "v": "{5,6}", "s": 1.5, "c": 255.0, "d": null, "gone": 1}
	var stored_before := var_to_str(stored)
	var out: Dictionary = Header.resolve(parsed, stored)
	_check(out.vars["track0"] == 10.0 and out.track_vars["track0"] == 10.0, "保存が優先・範囲に収まる")
	_check(out.vars["on"] == 1 and out.vars["b"] == true and out.vars["v"][2] == 6 and out.vars["s"] == 1.5 and out.vars["c"] == 255, "型にそろう")
	_check(out.vars["d"] == 0x10 and not out.vars.has("gone"), "undefined でない null は既定・頭書きに無い名前は出さない")
	_check(not Header.resolve(parsed, {"c": null}).vars.has("c"), "未指定の色は変数なし")
	var wrong: Dictionary = Header.resolve(parsed, {"track0": "a", "on": "1", "v": 3, "s": "y", "c": -1, "d": 1.5})
	_check(wrong.vars["track0"] == 3.0 and wrong.vars["on"] == 0 and wrong.vars["v"][1] == 1 and wrong.vars["s"] == 2
		and not wrong.vars.has("c") and wrong.vars["d"] == 16, "型違いは既定")
	out.vars["v"][1] = 100
	_check(var_to_str(parsed) == before and var_to_str(stored) == stored_before and Header.resolve(parsed, {}).vars["v"][1] == 1, "読み結果と保存の辞書を書き換えない")

	var saved := {"track0": 1.0, "@": "振り子", "@震える": {"track0": 30.0}, "@振り子": {"track0": 5.0, "track1": 45.0}, "x": {"y": 1}}
	_check(Header.stored_of(saved, "") == {"track0": 1.0}, "stored_of：直下")
	_check(Header.stored_of(saved, "震える") == {"track0": 30.0} and Header.stored_of(saved, "振り子") == {"track0": 5.0, "track1": 45.0}, "stored_of：区切りごと")
	_check(Header.stored_of(null, "") == {} and Header.stored_of(5, "a") == {} and Header.stored_of({"@a": 3}, "a") == {} and Header.stored_of(saved, "無い") == {}, "stored_of：形違い")
	var copy: Dictionary = Header.stored_of(saved, "震える")
	copy["track0"] = 0.0
	_check(saved["@震える"]["track0"] == 30.0, "stored_of は写し")
	var huge := {"ok": 2.0, "big": [], "long": "あ".repeat(30000), "deep": [[]]}
	huge["big"].resize(300)
	huge["deep"][0].resize(5000)
	for i in 400:
		huge["k%d" % i] = i
	var cut: Dictionary = Header.stored_of(huge, "")
	_check(cut.size() == 256 and cut.has("ok") and not cut.has("big") and not cut.has("long") and not cut.has("deep"), "stored_of：読む側の上限（鍵256・配列256・入れ子・文字64KiB）")


func _broken() -> void:
	var lines := PackedStringArray(["--track@", "--track@:", "--track@1x:a,0,1,1", "--check@a", "--select@b:", "--colorlist@c:", "--hide@", "--dialog:;;,=;",
		"--param:=", "--track0:", "--group:", "--value@d:x,{{{", "--text@e:" + "あ".repeat(100000), "--color@f:x,,|||"])
	for i in 200:
		lines.append("--track@n%d:n,0,1,0" % i)
	var parsed: Dictionary = Header.parse("\n".join(lines))
	_check(parsed.items.size() == Header.ITEM_LIMIT, "129 個目以降は作らない %d" % parsed.items.size())
	var values: Dictionary = Header.resolve(parsed, {})
	_check(values.vars.size() > 0, "壊れた行があっても resolve できる")
	_check(Header.parse("").items.is_empty() and Header.parse("@a").block == "a", "空の文・名前だけ")


func _color_lists() -> void:
	var item := _first("--colorlist@l:色|影::差,0x111111|0x222222,4")
	_check(item.labels == ["色", "差"] and item.count == 2 and item.default == [{"pos": 0.0, "col": 0x111111}, {"pos": 1.0, "col": 0x222222}], "| 区切りの名前と既定")
	var fixed := _first("--colorlist@l:図形色,0xffffffff,3,alpha|fixed")
	_check(_has(fixed, {"count": 3, "max_count": 3, "fixed": true, "alpha": true}) and fixed.default[2].col == 0xffffffff and fixed.default[1].pos == 0.5, "fixed は最大数の個数")
	var open := _first("--colorlist@l:色,0x1|nil,4,undefined|position")
	_check(open.undefined == true and open.default[0].col == 1 and not open.default[1].has("col") and open.default[1].pos == 1.0, "undefined の色は col が無い")
	_check(_first("--colorlist@l:色,0x5,1").default == [{"pos": 0.0, "col": 5}], "1色の位置は 0")
	var more: Dictionary = Header.accept(item, [{"col": 1.0}, {"col": 2.0}, {"col": 3.0}, {"col": 4.0}, {"col": 5.0}])
	_check(more.ok and more.value.size() == 4, "余りは使わない")
	var short: Dictionary = Header.accept(fixed, [{"col": 7.0, "pos": 0.9}])
	_check(short.ok and short.value.size() == 3 and short.value[2].col == 7 and short.value[0].pos == 0.0, "足りない分は最後の色・位置は並べ直す")
	var none: Dictionary = Header.accept(open, [{"col": null}, {}])
	_check(none.ok and not none.value[0].has("col") and not none.value[1].has("col"), "未指定を保存")
	_check(not Header.accept(item, []).ok and not Header.accept(item, "x").ok, "並びでない・空は使わない")


func _hides() -> void:
	var parsed: Dictionary = Header.parse("--track@pos:位置,0,1,0\n--check@chk:c,0\n--hide@pos:chk==0\n--hide@pos:filter > 1\n--hide@pos:chk >= 1\n--value@p:座標,{}\n--hide@p\n"
		+ "--check@q:q,0\n--hide@q:bad\n--group@g:組\n--track@in:中,0,1,0\n--separator@s:線\n--hide@g:chk~=2\n--hide@s:")
	var items: Array = parsed.items
	_check(items[0].hide == [{"left": "chk", "op": "==", "value": 0.0}, {"left": "filter", "op": ">", "value": 1.0}], "同じ名前の2行を両方持つ（読めない行は無視） %s" % [items[0].get("hide")])
	_check(items[2].hide == [{"always": true}] and not items[3].has("hide"), "条件なしは常に・読めない条件だけなら隠さない")
	_check(items[4].type == "group" and items[4].hide.size() == 1 and items[5].name == "in" and not items[5].has("hide") and items[6].hide == [{"always": true}], "非表示の group の後ろの項目は残る")
	_check(Header.resolve(parsed, {}).vars.has("in") and Header.resolve(parsed, {}).vars.has("pos"), "隠れる項目の値も渡す")


func _types() -> void:
	var source := "--track@t:t,0,10,3\n--check@a:a,1\n--check@b:b,true\n--check0:c,1\n--dialog:d/chk,d=0;\n--color@e:e,0x10,undefined\n--colorlist@f:f,0x20,2\n--select@g:g,A=2,B=3\n--select@h:h,A=1.5\n--select@i:i,A=x\n--value@j:j,{1,2.5}\n--string@k:k,z"
	var parsed: Dictionary = Header.parse(source)
	var stored := {"t": 4, "a": false, "b": 0, "check0": 1, "d": true, "e": 32, "f": [{"col": 16, "pos": 0}], "g": 3, "h": 1.5, "i": "x", "j": "{3,4.5}", "k": "w"}
	var back: Variant = JSON.parse_string(JSON.stringify(stored))
	var out: Dictionary = Header.resolve(parsed, Header.stored_of(back, ""))
	var vars: Dictionary = out.vars
	_check(typeof(vars["t"]) == TYPE_FLOAT and vars["t"] == 4.0, "つまみは小数")
	_check(typeof(vars["a"]) == TYPE_INT and vars["a"] == 0 and typeof(vars["b"]) == TYPE_BOOL and vars["b"] == false, "--check@ の型は既定に合わせる")
	_check(typeof(out.old["check0"]) == TYPE_BOOL and out.old["check0"] == true and typeof(vars["d"]) == TYPE_INT and vars["d"] == 1, "--check0: は真偽、/chk は整数")
	_check(typeof(vars["e"]) == TYPE_INT and vars["e"] == 32, "色は整数")
	_check(typeof(vars["f"][0]["col"]) == TYPE_INT and typeof(vars["f"][0]["pos"]) == TYPE_FLOAT, "色の一覧の型")
	_check(typeof(vars["g"]) == TYPE_INT and vars["g"] == 3 and typeof(vars["h"]) == TYPE_FLOAT and vars["i"] == "x", "select は頭書きの型")
	_check(typeof(vars["j"][1]) == TYPE_INT and typeof(vars["j"][2]) == TYPE_FLOAT and vars["j"][2] == 4.5 and vars["k"] == "w", "値の欄・文字")
	_check(not Header.accept(parsed.items[11], "a".repeat(Header.TEXT_LIMIT + 1)).ok, "64 KiB を超える文字は使わない")


# Lua まで通した型と、実行の入口。
func _in_lua() -> void:
	var source := "--track@t:t,0,10,5\n--check@a:a,1\n--check0:c,1\n--select@g:g,A=2\n--color@e:e,0x10\n--colorlist@f:f,0x20|0x30,2\n--value@j:j,{1,2.5}\n--color@n:n,nil\n"
	source += "local s = table.concat({tostring(t), tostring(a), tostring(obj.check0), tostring(g), tostring(e), tostring(#f), tostring(f[2].col), tostring(f[2].pos), tostring(j[1]), tostring(j[2]), tostring(n), math.type(t), math.type(f[2].pos), math.type(j[1])}, ' ')\nprint(s)"
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 1.0, 4.0, 7, {})
	var result := ScriptControl.run(source, values)
	var logs: Array = ScriptControl._list(result.get("logs", []))
	var text := str(logs[0].text) if logs.size() == 1 else str(result.get("problem"))
	# 数の書き方は LuaJIT（AviUtl2）と同じ（5.0 は "5"）。小数か整数かは math.type で確かめる。
	_check(text == "5 1 true 2 16 2 48 1 1 2.5 nil float float integer", "Lua の中の型 %s" % text)
	result = ScriptControl.run("@a\n--track@v:v,0,9,4\nobj.ox = v\n@b\nobj.ox = 8", values)
	_check(str(result.get("problem", "x")).is_empty() and float(result.ox) == 4.0, "複数登録は最初の区切りが動く")
