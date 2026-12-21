# スクリプト制御の効果の計画と重さの数え方（#2673 段階4c）を確かめる。画面なし（効果の鎖の段の数だけ木に入れて組む）。
# _plan_effect・_open_pass の weight・_reachable と buffer_spec の effect・stage_count・TIMED の漏れ・Lua の1回分の重さの断り。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Effects := preload("res://scripts/strategy/cutscene_script_effects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const Fields := preload("res://scripts/strategy/cutscene_filter_fields.gd")
const Chain := preload("res://scripts/strategy/cutscene_object_filter_chain.gd")

# 段階3（ad754c5）の本線で、effect を呼ばない文の描画リストと effects を var_to_str で取った基準値（改行は空白にしてある）。
const BASELINE := [
	["obj.draw()", "[{ \"billboard\": 0, \"blend\": \"none\", \"culling\": false, \"d\": { \"alpha\": 1.0, \"cx\": 0.0, \"cy\": 0.0, \"cz\": 0.0, \"ox\": 0.0, \"oy\": 0.0, \"oz\": 0.0, \"rx\": 0.0, \"ry\": 0.0, \"rz\": 0.0, \"zoom\": 1.0 }, \"img\": 0, \"op\": \"draw\", \"sampler\": \"clip\", \"to\": \"frm\", \"v\": [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0] }]", "{}"],
	["obj.draw(10,0)", "[{ \"billboard\": 0, \"blend\": \"none\", \"culling\": false, \"d\": { \"alpha\": 1.0, \"cx\": 0.0, \"cy\": 0.0, \"cz\": 0.0, \"ox\": 0.0, \"oy\": 0.0, \"oz\": 0.0, \"rx\": 0.0, \"ry\": 0.0, \"rz\": 0.0, \"zoom\": 1.0 }, \"img\": 0, \"op\": \"draw\", \"sampler\": \"clip\", \"to\": \"frm\", \"v\": [10.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0] }]", "{}"],
	["obj.load('figure','円',0xffffff,50); obj.draw()", "[{ \"args\": [\"円\", 16777215.0, 50.0], \"h\": 50, \"img\": 1, \"kind\": \"figure\", \"op\": \"load\", \"w\": 50 }, { \"billboard\": 0, \"blend\": \"none\", \"culling\": false, \"d\": { \"alpha\": 1.0, \"cx\": 0.0, \"cy\": 0.0, \"cz\": 0.0, \"ox\": 0.0, \"oy\": 0.0, \"oz\": 0.0, \"rx\": 0.0, \"ry\": 0.0, \"rz\": 0.0, \"zoom\": 1.0 }, \"img\": 1, \"op\": \"draw\", \"sampler\": \"clip\", \"to\": \"frm\", \"v\": [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0] }]", "{}"],
	["obj.putpixel(1,1,0xff0000); obj.draw()", "[{ \"buf\": \"obj\", \"h\": 200, \"key\": \"\", \"n\": 0, \"op\": \"readback\", \"w\": 400 }, { \"buf\": \"obj\", \"h\": 200, \"hash\": 742874092, \"img\": 1, \"op\": \"pixels\", \"pic\": 1, \"prev\": 0, \"w\": 400 }, { \"billboard\": 0, \"blend\": \"none\", \"culling\": false, \"d\": { \"alpha\": 1.0, \"cx\": 0.0, \"cy\": 0.0, \"cz\": 0.0, \"ox\": 0.0, \"oy\": 0.0, \"oz\": 0.0, \"rx\": 0.0, \"ry\": 0.0, \"rz\": 0.0, \"zoom\": 1.0 }, \"img\": 1, \"op\": \"draw\", \"sampler\": \"clip\", \"to\": \"frm\", \"v\": [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0] }]", "{}"],
	["obj.ox = 5", "[]", "{}"]
]

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_plan()
	_weight()
	_limit()
	_through()
	_spec()
	_connected_to_plan()
	_stages()
	await _timed()
	_lua_limit()
	_baseline()
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _item(title: String, label := "", value: Variant = null) -> Dictionary:
	var call: Array = [title]
	if label != "":
		call.append_array([label, value])
	return Effects.item_of(call)


func _state() -> Dictionary:
	return {"refs": {0: {"kind": "input"}, 1: {"kind": "input", "size": Vector2(100, 50)}}, "object_image": 1,
		"buffers": {}, "passes": [], "frm_refs": [], "warnings": [], "pixels": 0, "overlays": [], "reads": []}


func _entry(item: Dictionary, prev := 1, img := 2) -> Dictionary:
	var entry := {"op": "effect", "prev": prev, "img": img, "w0": 100, "h0": 50}
	if not item.is_empty():
		entry.merge({"item": item, "w": 120, "h": 70, "t": 0.5, "len": 2.0})
	return entry


# 1：_plan_effect の回。
func _plan() -> void:
	var item := _item("ぼかし", "範囲", 10)
	var state := _state()
	Render._plan_effect(state, _entry(item))
	var made: Dictionary = state.passes[0] if not state.passes.is_empty() else {}
	_check(state.passes.size() == 1 and made.size == Vector2i(120, 70) and made.closed == true, "試験1 大きさ 120×70 の閉じた回")
	_check(not made.items.is_empty() and made.items[0].ref.kind == "input", "試験1 最初の項目が前の画像")
	var stages := Effects.stage_count(item)
	var fx: Dictionary = made.get("effect", {})
	_check(fx.get("item") == item and fx.get("half") == Vector2(50, 25) and fx.get("t") == 0.5 and fx.get("len") == 2.0
		and fx.get("stages") == stages and stages >= 2, "試験1 effect に item・half・t・len・stages %s" % [fx.get("stages")])
	_check(state.refs[2].kind == "pass" and state.refs[2].pass == 0 and state.object_image == 2, "試験1 refs[img] がその回・object_image が img")


# 2：重さ。
func _weight() -> void:
	var item := _item("ぼかし", "範囲", 10)
	var state := _state()
	Render._plan_effect(state, _entry(item))
	_check(state.pixels == 120 * 70 * (1 + Effects.stage_count(item)), "試験2 pixels が w×h×(1＋段の数) %d" % state.pixels)
	state = _state()
	Render._open_pass(state, Vector2(120, 70), {"kind": "none"})
	_check(state.pixels == 120 * 70, "試験2 weight 無しは今と同じ数え方")
	Render._open_pass(state, Vector2(10, 10), {"kind": "none"}, 3)
	_check(state.pixels == 120 * 70 + 300, "試験2 weight 3 は3倍")


# 3：上限。
func _limit() -> void:
	var item := _item("ぼかし", "範囲", 10)
	var state := _state()
	state.pixels = Render.OBJECT_PIXEL_LIMIT - 100
	Render._plan_effect(state, _entry(item))
	_check(state.passes.is_empty() and state.refs[2] == state.refs[1] and state.warnings.size() == 1
		and str(state.warnings[0]).contains(str(Render.OBJECT_PIXEL_LIMIT)) and state.object_image == 2, "試験3 画素の上限で素通し 警告1つ")
	state = _state()
	for i in Render.PASS_LIMIT:
		Render._open_pass(state, Vector2(2, 2), {"kind": "none"})
	Render._plan_effect(state, _entry(item))
	_check(state.passes.size() == Render.PASS_LIMIT and state.refs[2] == state.refs[1] and state.warnings.size() == 1
		and str(state.warnings[0]).contains(str(Render.PASS_LIMIT)), "試験3 回が 32 で素通し 警告1つ")


# 4：素通し。
func _through() -> void:
	var state := _state()
	Render._plan_effect(state, _entry({}))
	_check(state.passes.is_empty() and state.refs[2] == state.refs[1] and state.object_image == 2, "試験4 item の無い命令は素通し")


# 5：_reachable と buffer_spec が effect を渡す。
func _spec() -> void:
	var item := _item("ぼかし", "範囲", 10)
	var state := _state()
	Render._plan_effect(state, _entry(item))
	var reached: Array = Render._reachable(state.passes, [state.refs[2]])
	_check(reached.size() == 1 and reached[0].get("effect", {}).get("item") == item, "試験5 _reachable が effect を渡す")
	var spec: Dictionary = Render.buffer_spec({"passes": reached}, Transform2D.IDENTITY, Vector2(100, 50), Rect2(-50, -25, 100, 50))
	_check(spec.passes.size() == 1 and spec.passes[0].get("effect", {}) == state.passes[0].effect, "試験5 buffer_spec に effect がそのまま入る")
	var plain := _state()
	Render._open_pass(plain, Vector2(40, 30), {"kind": "input"})
	var plain_reached: Array = Render._reachable(plain.passes, [{"kind": "pass", "pass": 0}])
	var plain_spec: Dictionary = Render.buffer_spec({"passes": plain_reached}, Transform2D.IDENTITY, Vector2(100, 50), Rect2(-50, -25, 100, 50))
	_check(not plain_reached[0].has("effect") and not plain_spec.passes[0].has("effect"), "試験5 effect の無い回の形は今と同じ（effect の鍵なし）")


# 6：4d から plan_of につながっている（途中の effect が効果の回になる）。
func _connected_to_plan() -> void:
	var r := _lua("obj.draw(); obj.effect('ぼかし','範囲',12); obj.draw()")
	var plan: Dictionary = Render.plan_of(r.list, true)
	var any := false
	for built: Dictionary in plan.passes:
		any = any or built.has("effect")
	_check(r.problem == "" and _ops(r).has("effect") and any and plan.frm_refs.size() == 2, "試験6 plan_of は effect の回を作る（4d でつないだ） %s" % [_ops(r)])


func _lua(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"size": Vector2(400, 200)})
	return ScriptControl.run(source, values)


func _ops(r: Dictionary) -> Array:
	var names := []
	for op: Dictionary in r.get("list", []):
		names.append(str(op.op))
	return names


# 7：stage_count が鎖の実際の子画面の数と同じ。
func _stages() -> void:
	var holder := Node.new()
	root.add_child(holder)
	var mismatched := []
	var counted := 0
	for title: String in Effects.PICTURE:
		for variant in 4:
			var item := _item(title)
			if item.is_empty():
				continue
			if variant == 1:
				item.filter_options["サイズ固定"] = true
			elif variant == 2:
				item.filter_options["影を別オブジェクトで描画"] = true
			var expected := Effects.stage_count(item)
			if not title in Chain.SUPPORTED:
				if expected != 0:
					mismatched.append("%s は描けないのに %d" % [title, expected])
				continue
			var source := SubViewport.new()
			source.size = Vector2i(64, 64)
			holder.add_child(source)
			var chain := Chain.new()
			chain.sync(holder, source, holder, [item], Transform2D.IDENTITY, {}, Callable(), Vector2(32, 32))
			if chain._viewports.size() != expected or expected < 1:
				mismatched.append("%s/%d 数 %d 鎖 %d" % [title, variant, expected, chain._viewports.size()])
			counted += 1
			chain.release()
			source.free()
	holder.queue_free()
	_check(mismatched.is_empty() and counted > 50, "試験7 stage_count が鎖の子画面の数と同じ（%d 通り）%s" % [counted, mismatched])
	_check(Effects.stage_count(_item("座標")) == 0 and Effects.stage_count({}) == 0, "試験7 描けない・空は 0")
	var share := _item("ドロップシャドウ")
	var shared := _item("ドロップシャドウ")
	shared.filter_options["影を別オブジェクトで描画"] = true
	_check(Effects.stage_count(share) >= 4 and Effects.stage_count(shared) > Effects.stage_count(share) - 1, "試験7 ドロップシャドウの段は多い")


func _mid_item(title: String) -> Dictionary:
	var item := _item(title)
	for key: String in Fields.ROWS.get(title, []):
		if Fields.NUMBERS.has(key):
			var spec: Array = Fields.NUMBERS[key]
			item.properties[key] = (float(spec[1]) + float(spec[2])) / 2.0
	return item


# 8：TIMED の漏れ。
func _timed() -> void:
	var holder := Node.new()
	root.add_child(holder)
	var leaked := []
	var unused := []
	for title: String in Effects.PICTURE:
		if not title in Chain.SUPPORTED:
			continue
		var changed_any := false
		var changed_default := false
		# 既定と範囲の真ん中の2通りに加えて、チェックを1つおきに入れた物2通りも見る（ワイプは既定・真ん中だと0.3秒と1.7秒が左右対称で同じ値になるため）。
		for variant in 4:
			var item := _mid_item(title) if variant == 1 else _item(title)
			if variant >= 2:
				var index := 0
				for key: String in Fields.OPTIONS.get(title, {}):
					if Fields.OPTIONS[title][key] is bool:
						item.filter_options[key] = index % 2 == variant % 2
						index += 1
			var source := SubViewport.new()
			source.size = Vector2i(64, 64)
			holder.add_child(source)
			var chain := Chain.new()
			chain.sync(holder, source, holder, [item], Transform2D.IDENTITY, {}, Callable(), Vector2(32, 32), 0.3, 2.0)
			var early: Array = chain._values.duplicate(true)
			chain.sync(holder, source, holder, [item], Transform2D.IDENTITY, {}, Callable(), Vector2(32, 32), 1.7, 2.0)
			if str(early) != str(chain._values):
				changed_any = true
			chain.release()
			source.free()
		if changed_any and not Effects.TIMED.has(title):
			leaked.append(title)
		if Effects.TIMED.has(title) and not changed_any:
			unused.append(title)
	holder.queue_free()
	_check(leaked.is_empty(), "試験8 時刻で値が変わるのに TIMED に無い効果が無い %s" % [leaked])
	_check(unused.is_empty(), "試験8 TIMED の効果は少なくともどれかの item で値が違う %s" % [unused])


# 9：Lua の断り。
func _lua_limit() -> void:
	var big := Effects.lua_effect(["発光", "強さ", 100], 2000.0, 2000.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
	_check(big.get("skip") == true and big.kind == "picture", "試験9 2000×2000 の発光は途中なら断る %s" % [big])
	var small := Effects.lua_effect(["発光", "強さ", 100], 100.0, 100.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
	_check(not small.has("skip"), "試験9 100×100 は断らない")
	var first := Effects.lua_effect(["発光", "強さ", 100], 2000.0, 2000.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0)
	_check(not first.has("skip"), "試験9 前置きは重さで断らない")
	var r := _lua("obj.clearbuffer('obj',2000,2000,0xffffff); obj.effect('発光','強さ',100); obj.ox = obj.w")
	_check(r.problem == "" and r.ox == 2000.0 and r.logs.size() == 1 and not _ops(r).has("effect"), "試験9 Lua 経由で断られ obj.w は変わらない・ログ1回 %s" % [r.get("logs")])


# レビューの気づき：effect を呼ばない代表の文の描画リスト・effects が段階3と同じ。
func _baseline() -> void:
	for row: Array in BASELINE:
		var r := _lua(row[0])
		_check(r.problem == "" and var_to_str(r.list).replace("\n", " ") == row[1] and var_to_str(r.effects).replace("\n", " ") == row[2],
			"試験10 段階3と同じ描画リストと effects: %s" % row[0])


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok
