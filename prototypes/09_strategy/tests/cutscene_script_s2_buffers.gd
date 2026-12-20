# スクリプト制御の仮想バッファ・キャッシュ・copybuffer・clearbuffer・load("tempbuffer")（#2673 段階2d）を、実際の画素で確かめる。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

const TOLERANCE := 3
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const BLUE := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#0000ffff", "border_color": "#0000ffff", "opacity": 1.0}
const SOLID := Color("#e69933")

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_pure()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


# 画面なしで確かめる Lua 側の決まり（大きさ・戻り値）。
func _pure() -> void:
	var r := _lua("obj.setoption('drawtarget','tempbuffer',800,400); obj.draw(-200,0); obj.draw(200,0); obj.load('tempbuffer'); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.problem == "" and r.ox == 800.0 and r.oy == 400.0, "load tempbuffer で obj.w=800・obj.h=400 %s" % [r])
	r = _lua("obj.setoption('drawtarget','tempbuffer',100,100); obj.draw(); obj.load('tempbuffer',10,20,30,40); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.ox == 30.0 and r.oy == 40.0, "範囲つき load tempbuffer の大きさ")
	r = _lua("obj.ox = obj.load('tempbuffer') and 1 or 2")
	_check(r.ox == 2.0, "tmp が無いとき load tempbuffer は false")
	r = _lua("obj.clearbuffer('obj',50,50,0xff0000); obj.ox = obj.w")
	_check(r.ox == 50.0, "clearbuffer obj で大きさが替わる")
	r = _lua("local n = 0; for i = 1, 20 do if obj.copybuffer('cache:' .. i, 'obj') then n = n + 1 end end; obj.ox = n")
	_check(r.ox == 16.0, "cache の名前は 16 個まで %s" % r.ox)
	r = _lua("obj.clearbuffer('tmp',4097,10); obj.copybuffer('obj','tmp'); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.ox == 4096.0 and r.oy == 10.0, "4097×10 は 4096 に収める")
	r = _lua("obj.ox = obj.copybuffer('obj','cache:none') and 1 or 2")
	_check(r.ox == 2.0, "まだ無い cache は元にできない")
	# 描画計画（画面なし）。
	var run := _lua("obj.setoption('drawtarget','tempbuffer',800,400); obj.draw(-200,0); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.draw()")
	var plan := Render.plan_of(run.list)
	_check(plan.passes.size() == 1 and plan.frm_refs.size() == 1 and plan.frm_refs[0].kind == "pass", "tmp に描いて読むと描く回が1つ")
	# 描く回は 32 まで。超えた分は描かず、ログは同じ内容を1回だけ。
	run = _lua("obj.setoption('drawtarget','tempbuffer',100,100)\nfor i = 1, 40 do obj.draw(0,0,0,0.1); obj.load('tempbuffer'); obj.setoption('drawtarget','tempbuffer'); obj.copybuffer('tmp','obj') end\nobj.setoption('drawtarget','framebuffer'); obj.draw()")
	plan = Render.plan_of(run.list)
	_check(plan.passes.size() <= 32 and plan.passes.size() > 0, "描く回は 32 まで %d" % plan.passes.size())
	_check(plan.warnings.size() >= 1, "32 を超えると警告が出る %s" % [plan.warnings])
	Render._warned.clear()
	for i in 3:
		Render.make_stage(run, 1.0)
	_check(Render._warned.size() == plan.warnings.size() - plan.warnings.count(plan.warnings[0]) + 1 if not plan.warnings.is_empty() else false, "同じログは1回だけ %d" % Render._warned.size())
	# 大きさ0のバッファには描かない（0×0 の子画面を作らない）。
	run = _lua("obj.copybuffer('tmp','frm'); obj.setoption('drawtarget','tempbuffer'); obj.draw(); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.draw()")
	plan = Render.plan_of(run.list)
	var all_sized := true
	for built: Dictionary in plan.passes:
		all_sized = all_sized and built.size.x >= 1 and built.size.y >= 1
	_check(all_sized, "大きさ0のバッファから0×0の回を作らない")
	var open_plan := Render.plan_of([{"op": "copy", "dst": "tmp", "src": "frm"}, {"op": "draw", "to": "tmp", "img": 0, "v": [0, 0, 0, 1, 1, 0, 0, 0]}, {"op": "draw", "to": "frm", "img": 0}])
	_check(open_plan.passes.is_empty(), "大きさ0へ直接 draw しても回を作らない")
	run = _lua("obj.setoption('drawtarget','tempbuffer',100,100); obj.draw()")
	_check(Render.plan_of(run.list).passes.is_empty(), "frm に届かない回は描かない")


func _lua(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {})
	return ScriptControl.run(source, values)


func _track(id: String, kind: String, properties: Dictionary, source: String, after := []) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	var effects := [script]
	effects.append_array(after)
	return {"id": id, "kind": kind, "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": effects}


func _dark() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "色調補正")
	item.properties["filter_00_01"] = 0.0
	return item


func _window(source: String, after := []) -> Dictionary:
	return _track("w", "message_window", WINDOW, source, after)


func _cases(label: String) -> void:
	var got: Array = []
	# 1：tmp に2つ並べて読み直す。400×200 の窓が -200 と +200 に並び、つながって 800×200 に見える。
	_show([_window("obj.setoption('drawtarget','tempbuffer',800,400); obj.draw(-200,0); obj.draw(200,0); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.draw()")])
	got = await _read([Vector2(500, 400), Vector2(1100, 400), Vector2(800, 400), Vector2(800, 280), Vector2(800, 520), Vector2(1250, 400)])
	_check(_near(got[0], SOLID) and _near(got[1], SOLID) and _near(got[2], SOLID) and _empty(got[3]) and _empty(got[4]) and _empty(got[5]),
		"%s 2つの窓が並ぶ %s %s" % [label, got[0].to_html(false), got[3].to_html(false)])
	# 2：obj.ox=300 の後に tmp へ描いても、tmp の中では中心に描かれる（読み直して中心に出る）。
	_show([_window("obj.ox=300; obj.setoption('drawtarget','tempbuffer',800,400); obj.draw(); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.ox=0; obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(650, 400), Vector2(980, 400), Vector2(1020, 400)])
	_check(_near(got[0], SOLID) and _near(got[1], SOLID) and _near(got[2], SOLID) and _empty(got[3]), "%s 物の位置を使わず中心に描く %s" % [label, got[3].to_html(false)])
	# 3：cache に退避して obj を消し、戻すと元の窓。
	_show([_window("obj.copybuffer('cache:a','obj'); obj.clearbuffer('obj'); obj.copybuffer('obj','cache:a')")])
	got = await _read([Vector2(800, 400), Vector2(650, 400), Vector2(1100, 400)])
	_check(_near(got[0], SOLID) and _near(got[1], SOLID) and _empty(got[2]), "%s cache から戻すと元の窓" % label)
	# 3b：消したままなら何も見えない。
	_show([_window("obj.clearbuffer('obj')")])
	got = await _read([Vector2(800, 400)])
	_check(_empty(got[0]), "%s clearbuffer(obj) で物が消える %s" % [label, got[0].to_html(false)])
	# 4：50×50 の赤い四角。
	_show([_window("obj.clearbuffer('obj',50,50,0xff0000)")])
	got = await _read([Vector2(800, 400), Vector2(820, 420), Vector2(780, 380), Vector2(840, 400), Vector2(800, 440)])
	_check(_near(got[0], Color.RED) and _near(got[1], Color.RED) and _near(got[2], Color.RED) and _empty(got[3]) and _empty(got[4]),
		"%s 50×50 の赤い四角 %s" % [label, got[0].to_html(false)])
	# 5：load tempbuffer の範囲。tmp（200×200、中心 100,100）に窓を中心から (-100,-50) ずらして描き、左上 100×100 だけ読む。
	_show([_window("obj.setoption('drawtarget','tempbuffer',200,200); obj.draw(0,0,0,0.5); obj.load('tempbuffer',0,0,100,100); obj.setoption('drawtarget','framebuffer'); obj.draw()")])
	got = await _read([Vector2(760, 360), Vector2(840, 440), Vector2(860, 400), Vector2(800, 460)])
	# 窓を 0.5 倍（200×100）にして 200×200 の中心に置くと、y が 50〜150。左上 100×100 の範囲では y 50〜100 が色つき。
	# 範囲の絵 100×100 は物の中心にある（x 750〜850、y 350〜450）。上半分（y 350〜400）は透明、下半分（y 400〜450）が色。
	_check(_empty(got[0]) and _near(got[1], SOLID), "%s tmp の左上だけ読む %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 6：重なる2回を add（青 + 橙）と screen で。
	_show([_window("obj.setoption('drawtarget','tempbuffer',800,400); obj.draw(-100,0); obj.setoption('blend','add'); obj.draw(100,0); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.setoption('blend','none'); obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(650, 400), Vector2(950, 400)])
	_check(_near(got[1], SOLID) and _near(got[2], SOLID) and _near(got[0], Color(minf(SOLID.r * 2.0, 1.0), minf(SOLID.g * 2.0, 1.0), minf(SOLID.b * 2.0, 1.0)), 6),
		"%s add で重なりは足し算 %s" % [label, got[0].to_html(false)])
	_show([_window("obj.setoption('drawtarget','tempbuffer',800,400); obj.draw(-100,0); obj.setoption('blend','screen'); obj.draw(100,0); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.setoption('blend','none'); obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(650, 400), Vector2(950, 400)])
	var screened := Color(1.0 - (1.0 - SOLID.r) * (1.0 - SOLID.r), 1.0 - (1.0 - SOLID.g) * (1.0 - SOLID.g), 1.0 - (1.0 - SOLID.b) * (1.0 - SOLID.b))
	_check(_near(got[1], SOLID) and _near(got[2], SOLID) and _near(got[0], screened, 6), "%s screen で重なりはスクリーンの色 %s %s" % [label, got[0].to_html(false), screened.to_html(false)])
	# 7：cache の 17 個目は false（画面には影響しない）。
	_show([_window("local n = 0; for i = 1, 17 do if obj.copybuffer('cache:' .. i, 'obj') then n = n + 1 end end; obj.ox = n * 20")])
	got = await _read([Vector2(800, 400)])
	# 16 個で止まれば ox=320（窓は 920〜1320）。17 個目も使えると 340（940〜1340）になり x=1330 が色つきになる。
	got = await _read([Vector2(1300, 400), Vector2(1330, 400)])
	_check(_near(got[0], SOLID) and _empty(got[1]), "%s cache の17個目は使えない（ox が16個分で止まる）" % label)
	# 8：描く回が 32 を超える文。落ちずに描け、ログが出る。
	var heavy := "obj.setoption('drawtarget','tempbuffer',100,100)\nfor i = 1, 40 do obj.draw(0,0,0,0.1); obj.load('tempbuffer'); obj.setoption('drawtarget','tempbuffer'); obj.copybuffer('tmp','obj') end\nobj.setoption('drawtarget','framebuffer'); obj.draw()"
	_show([_window(heavy)])
	got = await _read([Vector2(800, 400), Vector2(10, 10)])
	_check(_empty(got[1]), "%s 描く回が 32 を超えても落ちない" % label)
	await _limits(label)
	# 9：子画面が増えない・消すと戻る。
	_show([])
	await _read([Vector2(10, 10)])
	var base := _surfaces()
	_show([_window("obj.setoption('drawtarget','tempbuffer',800,400); obj.draw(-200,0); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.draw()")])
	await _read([Vector2(10, 10)])
	var first := _surfaces()
	_check(first == base + 3, "%s 仮想バッファの子画面が作られる %d/%d" % [label, first, base])
	for i in 10:
		canvas.seek(0.5 + 0.05 * (i + 1))
		await process_frame
	_check(_surfaces() == first, "%s 10コマ進めても子画面が増えない %d/%d" % [label, _surfaces(), first])
	_show([])
	await _read([Vector2(10, 10)])
	_check(_surfaces() == base, "%s 物を消すと子画面が戻る %d/%d" % [label, _surfaces(), base])


# 描く回・画素数の上限と、数が戻ること。
func _limits(label: String) -> void:
	_show([])
	await _read([Vector2(10, 10)])
	var used_before := _used_total()
	# 物ごと 16,777,216：4096×4096 の回は1つだけ。2つ目は描かない。
	var big := "obj.setoption('drawtarget','tempbuffer',4096,4096); obj.draw(); obj.load('tempbuffer'); obj.draw(); obj.load('tempbuffer'); obj.setoption('drawtarget','framebuffer'); obj.draw()"
	_show([_window(big)])
	await _read([Vector2(10, 10)])
	_check(_used_total() - used_before == 16777216, "%s 物ごとの画素は 16,777,216 まで %d" % [label, _used_total() - used_before])
	# canvas 全体 33,554,432：同じ物 3 つ目は描かない（2つで 33,554,432）。
	_show([_track("a", "message_window", WINDOW, big), _track("b", "message_window", WINDOW, big), _track("c", "message_window", WINDOW, big)])
	await _read([Vector2(10, 10)])
	_check(_used_total() - used_before == 33554432, "%s canvas 全体の画素は 33,554,432 まで %d" % [label, _used_total() - used_before])
	# 消すと数が戻る。
	_show([])
	await _read([Vector2(10, 10)])
	_check(_used_total() == used_before, "%s 物を消すと画素の数が戻る %d/%d" % [label, _used_total(), used_before])
	# 作品を出し直しても戻る・release でも戻る。
	_show([_window(big)])
	await _read([Vector2(10, 10)])
	var drawers := canvas.find_children("*", "Control", true, false).filter(func(n: Node) -> bool: return n is Render.Drawer)
	_check(not drawers.is_empty() and _used_total() > used_before, "%s 描いている間は数が増える" % label)
	for drawer: Render.Drawer in drawers:
		drawer.release()
	_check(_used_total() == used_before, "%s release で画素の数が戻る %d/%d" % [label, _used_total(), used_before])
	_show([])
	await _read([Vector2(10, 10)])


func _used_total() -> int:
	var total := 0
	for key: Variant in Render.Drawer._pixel_use:
		total += int(Render.Drawer._pixel_use[key])
	return total


func _surfaces() -> int:
	return canvas.find_children("*", "SubViewport", true, false).size()


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array) -> Array:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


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
