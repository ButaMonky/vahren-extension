# スクリプト制御の obj.effect の道の分け方（#2673 段階4b）を確かめる。画面なし：
# 前置き／途中／動き／無い効果の分け方、obj.w・obj.h、描画リストの "effect"、旧動作の保持、multiobject、画素の関数との関係。
# 描く試験は cutscene_script_s4_route_draw.gd。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Effects := preload("res://scripts/strategy/cutscene_script_effects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_return_shape()
	_prelude()
	_middle()
	_load_then_effect()
	_pose()
	_none()
	_copy()
	_count()
	_multi()
	_pixels()
	_limit()
	_text()
	_clock()
	_speed()
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 物の大きさ 400×200、時刻 time 秒の物に文を動かす。
func _lua(source: String, time := 0.5, length := 2.0) -> Dictionary:
	var context := {"size": Vector2(400, 200)}
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, time, length, 1, context)
	return ScriptControl.run(source, values)


func _ops(r: Dictionary) -> Array:
	var names := []
	for op: Dictionary in r.get("list", []):
		names.append(str(op.op))
	return names


func _logs(r: Dictionary) -> Array:
	var texts := []
	for line: Variant in r.get("logs", []):
		texts.append(str(line.text) if line is Dictionary else str(line))
	return texts


func _near(a: float, b: float, tolerance := 0.001) -> bool:
	return absf(a - b) <= tolerance


func _effect_names(r: Dictionary) -> Array:
	var names := []
	for call: Variant in ScriptControl._list(r.get("effects", [])):
		names.append(str(ScriptControl._list(call)[0]))
	return names


# 0：Lua から見た戻り値の形（辞書が表として読めるか）。配列の番号も辞書の番号も同じ結果。
func _return_shape() -> void:
	# 文の中からは effect_of は見えない（Lua の箱の外）。obj.effect が戻り値の kind と w を読んで obj.w に入れることで見る。
	var r := _lua("obj.effect('ぼかし','範囲',12); obj.ox = obj.w")
	_check(r.problem == "" and r.ox == 424.0, "試験0 辞書の戻り値が表として読める（kind と w が読めて obj.w が 424） %s" % [r])
	var as_dict := Effects.lua_effect({1: "ぼかし", 2: "範囲", 3: 12}, 100.0, 100.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0)
	_check(as_dict["kind"] == "picture" and as_dict["w"] == 124, "試験0 番号の辞書で渡しても同じ")


# 1：前置き。
func _prelude() -> void:
	var r := _lua("obj.effect('ぼかし','範囲',12); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.problem == "" and _effect_names(r) == ["ぼかし"], "前置きは effects に入る %s" % [r])
	_check(not _ops(r).has("effect") and not r.obj_changed, "前置きは描画リストに入らず obj_changed が偽")
	_check(r.ox == 424.0 and r.oy == 224.0, "前置きで obj.w・obj.h が広がる %s %s" % [r.ox, r.oy])


# 2：途中（旧動作の保持）。
func _middle() -> void:
	var r := _lua("obj.draw(); obj.effect('ぼかし','範囲',12); obj.draw()")
	_check(r.problem == "" and _ops(r) == ["draw", "effect", "draw"], "途中は draw・effect・draw の順 %s" % [_ops(r)])
	_check(_effect_names(r) == ["ぼかし"], "旧動作の保持で effects にも入る")
	var op: Dictionary = r.list[1]
	var item: Dictionary = op.get("item", {})
	_check(item.get("filter_name") == "ぼかし" and _near(float(item.properties.filter_11_01), 12.0), "effect の item")
	_check(op.prev == 0 and op.img == 1 and op.w == 424 and op.h == 224 and op.w0 == 400 and op.h0 == 200
		and op.t == 0.0 and op.len == 0.0, "effect の img・prev・w・h・w0・h0・t・len %s" % [op])
	_check(r.list[2].to == "frm" and r.list[2].img == op.img, "2つ目の draw の img が effect の img")
	_check(r.obj_changed, "途中の effect で obj_changed")
	# apply の後の物の効果の並びにも入る。
	var shot := {"duration": 2.0, "tracks": [_track("t", "text", {"text": "あ"}, "obj.draw(); obj.effect('ぼかし','範囲',12); obj.draw()")]}
	var effects: Array = Cuts.sample(shot, 0.5, false).texts[0].pose.get("object_effects", [])
	_check(effects.any(func(e: Dictionary) -> bool: return e.get("filter_name") == "ぼかし" and float(e.properties.filter_11_01) == 12.0),
		"旧動作の保持：物の効果の並びにぼかしが入る")
	# 描き手は素通し。
	var plan := Render.plan_of(r.list, true)
	_check(plan.final.kind == "input", "描き手は途中の effect を素通し（4d まで）")


func _track(id: String, kind: String, properties: Dictionary, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": kind, "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": [script]}


# 3：load の後は途中。
func _load_then_effect() -> void:
	var r := _lua("obj.load('figure','円',0xffffff,100); obj.effect('縁取り','サイズ',10); obj.ox = obj.w")
	_check(r.problem == "" and _ops(r).has("effect") and r.ox == 120.0, "load の後の effect は途中で obj.w==120 %s" % [r])


# 4：動きの効果。
func _pose() -> void:
	var r := _lua("obj.effect('座標','X',100,'Y',-50)")
	_check(r.problem == "" and r.ox == 100.0 and r.oy == -50.0, "座標 %s" % [r])
	_check(r.effects.is_empty() and r.list.is_empty(), "動きの効果は effects にも描画リストにも入らない")
	r = _lua("obj.effect('拡大率','拡大率',50)")
	_check(_near(r.zoom, 0.5) and _near(r.zoom * r.sx, 0.5) and _near(r.zoom * r.sy, 0.5), "拡大率 50 %s" % [r])
	r = _lua("obj.effect('拡大率','X',200)")
	_check(_near(r.zoom * r.sx, 2.0) and _near(r.zoom * r.sy, 1.0), "拡大率 X 200：横 2・縦 1 %s" % [r])
	r = _lua("obj.effect('透明度','透明度',25)")
	_check(_near(r.alpha, 0.75), "透明度 25 → alpha 0.75")
	r = _lua("obj.effect('回転','Z',30)")
	_check(_near(r.rz, 30.0), "回転 Z 30")
	r = _lua("obj.effect('フェード','イン',0.5)", 0.25)
	_check(_near(r.alpha, 0.5), "フェード 0.25 秒で alpha 0.5 %s" % [r.alpha])
	r = _lua("obj.effect('座標','X',100); obj.draw()")
	_check(r.list.size() == 1 and _near(r.list[0].d.ox, 0.0), "draw の d.ox は 0（呼んだ時の値＝最後の値）")
	r = _lua("obj.effect('座標','X',100); obj.effect('座標','X',20); obj.ox = obj.ox + 0")
	_check(r.ox == 120.0, "動きの効果は重なる")


# 5：無い効果。
func _none() -> void:
	var r := _lua("obj.effect('モーションブラー')")
	_check(r.problem == "" and r.effects.is_empty() and r.list.is_empty() and _logs(r).size() == 1, "モーションブラーは無い効果（ログ1回） %s" % [_logs(r)])
	r = _lua("obj.effect('スクリプト制御','スクリプト','obj.ox=1')")
	_check(r.problem == "" and r.ox == 0.0 and r.effects.is_empty() and _logs(r).size() == 1, "スクリプト制御は無い効果")
	r = _lua("obj.effect('知らない'); obj.effect('知らない')")
	_check(r.problem == "" and _logs(r).size() == 1, "知らない名前は名前ごとに1回だけログ")
	r = _lua("obj.effect('拡張描画')")
	_check(r.problem == "" and _logs(r).size() == 1 and _logs(r)[0].contains("標準描画"), "拡張描画は標準描画の名前でログ %s" % [_logs(r)])


# 6：写し。
func _copy() -> void:
	var r := _lua("obj.effect('円形配置')")
	_check(r.problem == "" and _effect_names(r) == ["円形配置"] and not _ops(r).has("effect"), "前置きの写しの効果は effects に入る")
	r = _lua("obj.draw(); obj.effect('円形配置')")
	_check(r.problem == "" and r.effects.is_empty() and _ops(r) == ["draw"] and _logs(r).size() == 1, "途中の写しの効果は何もせずログ1回 %s" % [_logs(r)])


# 7：回数。
func _count() -> void:
	var r := _lua("for i = 1, 20 do obj.effect('座標','X',1) end")
	_check(r.problem == "" and r.ox == 16.0 and _logs(r).size() == 1, "17 回目からは何もせずログ1回 %s %s" % [r.get("ox"), _logs(r)])


# 8・9：multiobject。
func _multi() -> void:
	var r := _lua("obj.multiobject(2, function() obj.effect('ぼかし','範囲',5) end)")
	_check(r.problem == "" and _ops(r).count("effect") == 2, "multiobject の中の effect は描画リストに入る %s" % [_ops(r)])
	r = _lua("obj.multiobject(2, function() obj.effect('ぼかし','範囲',10) end); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.problem == "" and r.ox == 400.0 and r.oy == 200.0, "multiobject の後に obj.w・obj.h が戻る %s" % [r])


# 10：画素の関数との関係。
func _pixels() -> void:
	var r := _lua("obj.putpixel(1,1,0xff0000); obj.effect('ぼかし','範囲',5)")
	var names := _ops(r)
	_check(r.problem == "" and names.find("pixels") >= 0 and names.find("pixels") < names.find("effect"), "画素の差分を先に出す %s" % [names])
	r = _lua("obj.putpixel(1,1,0xff0000); obj.effect('ぼかし','範囲',5); local c = obj.getpixel(1,1)")
	_check(_ops(r).has("readback"), "effect の後の getpixel は readback %s" % [_ops(r)])


# 11：大きさの上限。
func _limit() -> void:
	var r := _lua("obj.clearbuffer('obj',4000,10); obj.effect('ぼかし','範囲',100); obj.ox = obj.w")
	_check(r.problem == "" and r.ox == 4000.0 and not _ops(r).has("effect") and _logs(r).size() == 1, "上限を超える効果は掛けない %s" % [_logs(r)])


# 12：テキストの中の文。
func _text() -> void:
	var shot := {"duration": 2.0, "tracks": [{"id": "t", "kind": "text", "start": 0.0, "end": 2.0, "properties": {"text": "あ<?obj.effect('ぼかし','範囲',5)?>い"}}]}
	var ok := true
	var texts: Array = Cuts.sample(shot, 0.5, false).texts
	ok = texts.size() == 1
	_check(ok, "テキストの中の obj.effect で誤りにならない")
	var r := _lua("obj.mes('x')")
	_check(r.problem == "", "obj.mes は今まで通り")


# 13：時刻。
func _clock() -> void:
	var a := _lua("obj.draw(); obj.effect('ぼかし','範囲',5)", 0.2)
	var b := _lua("obj.draw(); obj.effect('ぼかし','範囲',5)", 0.7)
	_check(a.list[1].t == 0.0 and a.list[1].len == 0.0 and var_to_str(a.list) == var_to_str(b.list), "止まった効果は t・len が 0 で描画リストが同じ")
	a = _lua("obj.draw(); obj.effect('ノイズ','変化速度',10)", 0.2)
	b = _lua("obj.draw(); obj.effect('ノイズ','変化速度',10)", 0.7)
	_check(_near(a.list[1].t, 0.2) and _near(b.list[1].t, 0.7), "時間で動く効果は t を持つ %s %s" % [a.list[1], b.list[1]])


# 14：effect を呼ばない文の結果が段階3と同じ形（effects が空、list は draw だけ）。
func _speed() -> void:
	var sources := ["obj.draw()", "obj.draw(10,0)", "obj.load('figure','円',0xffffff,50); obj.draw()",
		"obj.putpixel(1,1,0xff0000); obj.draw()", "obj.ox = 5"]
	var counts := [1, 1, 2, 3, 0]
	for i in sources.size():
		var r := _lua(sources[i])
		_check(r.problem == "" and r.effects.is_empty() and r.list.size() == counts[i] and not _ops(r).has("effect"),
			"effect なしの文は変わらない: %s" % sources[i])


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok
