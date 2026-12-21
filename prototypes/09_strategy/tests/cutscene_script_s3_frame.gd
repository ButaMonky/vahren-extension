# スクリプト制御の画面（フレームバッファ）の画素：pixeloption の get/put が framebuffer のときの getpixel・putpixel（#2673 段階3d）を、
# 実際の画素で確かめる。下の段に青い窓（中心 800,400・400×200）、上の段に中心 960,540 のメッセージ窓（スクリプトの物、400×200）を置く。
# 下の絵の読み戻しは描いた後に届くので、帯を出してから数コマ待ってから見る。Canvas と PreviewCanvas の両方で見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const Pixels := preload("res://scripts/strategy/cutscene_script_pixels.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TOLERANCE := 4
const MINE := {"x": 760.0, "y": 440.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const BLUE := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#0000ffff", "border_color": "#0000ffff", "opacity": 1.0}
const GET_FRM := "obj.pixeloption('get','framebuffer'); "
const PUT_FRM := "obj.pixeloption('put','framebuffer'); "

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
	_failure_paths()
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


func _track(id: String, properties: Dictionary, source: String) -> Dictionary:
	var effects := []
	if not source.is_empty():
		var script := {"kind": Filters.EFFECT, "enabled": true}
		Filters.initialize(script, "スクリプト制御")
		script.filter_options["スクリプト"] = source
		effects.append(script)
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": effects}


func _scene(source: String, count := 1) -> void:
	var tracks := [_track("blue", BLUE, "")]
	for i in count:
		tracks.append(_track("s%d" % i, MINE, source))
	_show(tracks)


func _lua(source: String, key := "") -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"options": {"frame_key": key}})
	return ScriptControl.run(source, values)


# 画面なしで確かめる Lua 側の決まり（5）。
func _pure() -> void:
	Pixels.reset_for_tests()
	Assets.clear()
	var r := _lua(GET_FRM + "local w, h = obj.getpixel(); obj.ox = w; obj.oy = h")
	_check(r.ox == 1920.0 and r.oy == 1080.0, "1 getpixel() は 1920,1080 %s" % [r])
	# 読める物は1コマ 4 個まで（load("framebuffer") と共有）。書いて読み直した値で、開けたか調べる。
	var probe := PUT_FRM + GET_FRM + "obj.putpixel(5, 5, 0xff0000, 1); local c = obj.getpixel(5, 5); obj.ox = (c == 0xff0000) and 1 or 0"
	var ok := 0
	for i in 6:
		r = _lua(probe, "123|o%d" % i)
		ok += int(r.ox)
	_check(ok == 4, "5 画面を開ける物は4個まで %d" % ok)
	r = _lua(probe, "123|o0")
	_check(r.ox == 1.0, "5 同じ物が同じ時刻にもう一度聞いても枠は増えない")
	Assets.clear()
	# 同じ物が load("framebuffer") と getpixel（frm）の両方を使っても枠は1つ。
	var both := "obj.load('framebuffer'); " + probe
	ok = 0
	for i in 4:
		r = _lua(both, "200|o%d" % i)
		ok += int(r.ox)
	r = _lua(probe, "200|o4")
	_check(ok == 4 and r.ox == 0.0, "5 load と getpixel の両方でも枠は1つ（4個で満杯）%d・5個目 %s" % [ok, r.ox])
	Assets.clear()
	r = _lua(PUT_FRM + "obj.putpixel(0, 0, 0xff0000, 1)", "300|o0")
	_check(r.draw_state and r.reads_frame, "frm への putpixel は描いたことになり、下の絵を読む")
	var found := false
	for op: Variant in r.list:
		found = found or (op is Dictionary and str(op.op) == "pixels" and str(op.buf) == "frm" and op.has("hash"))
	_check(found and r.has("pixels"), "frm の差分が結果に載る")
	r = _lua(GET_FRM + "obj.ox = 1; local c = obj.getpixel(1, 1)", "301|o0")
	var reads := 0
	for op: Variant in r.list:
		if op is Dictionary and str(op.op) == "readback" and str(op.buf) == "frm":
			reads += 1
	_check(reads == 1 and r.reads_frame and not r.draw_state, "frm を読むだけの文は読み戻しを1つ出し、描かない")
	Pixels.reset_for_tests()
	Assets.clear()


# 下の絵が無い・大きさ違いでも、待ちが外れて落ち着く。
func _failure_paths() -> void:
	var store := Pixels.Store.new()
	var read := {"frame": true, "pass": -1, "key": "k", "index": 0, "w": 1920, "h": 1080}
	var drawer := Render.Drawer.new()
	drawer._store = store
	store.pending[Pixels.Store.key_of("k", 0, 1920, 1080)] = true
	drawer.show_pieces([{"buffers": {"passes": [], "reads": [read]}, "tables": {}, "store": store}], null, null, null)
	_check(store.settled(), "7 下の絵が無いと待ちが外れる")
	store.pending[Pixels.Store.key_of("k", 0, 1920, 1080)] = true
	store.receive_scaled(PackedByteArray([1, 2, 3]), "k", 0, 4, 4, 1920, 1080)
	_check(store.settled() and store.count() == 0, "7 大きさ違いの読み戻しでも待ちが外れる")
	store.pending[Pixels.Store.key_of("k", 0, 4, 2)] = true
	var data := PackedByteArray()
	data.resize(2 * 1 * 4)
	data.fill(255)
	store.receive_scaled(data, "k", 0, 2, 1, 4, 2)
	store.arrived = false
	var image: Image = store.lookup("k", 0, 4, 2)
	_check(store.settled() and image != null and image.get_pixel(3, 1) == Color.WHITE, "7 拡大して覚える")
	drawer.free()


func _cases(label: String) -> void:
	var got: Array = []
	var blue := Color.BLUE
	var orange := Color("#e69933")
	# 1：下の絵の (800,400) の色を読んで、物の中心に 50×50 で出す。
	_scene(GET_FRM + "local c = obj.getpixel(800, 400); obj.clearbuffer('obj', 50, 50, c)")
	got = await _read([Vector2(960, 540), Vector2(980, 555), Vector2(940, 525), Vector2(1000, 540), Vector2(960, 580), Vector2(800, 400)])
	_check(_near(got[0], blue) and _near(got[1], blue) and _near(got[2], blue) and _empty(got[3]) and _empty(got[4]) and _near(got[5], blue),
		"%s 1 物の中心に 50×50 の青 %s" % [label, got.map(func(c: Color) -> String: return c.to_html(false))])
	_check(canvas.pixels_settled(), "%s 1 落ち着いた後は真" % label)
	# 2：frm の (100,100) から 20×20 を赤。物の範囲の外でも画面のそこが赤。
	_scene(PUT_FRM + "for y = 100, 119 do for x = 100, 119 do obj.putpixel(x, y, 0xff0000, 1) end end")
	got = await _read([Vector2(110, 110), Vector2(119, 119), Vector2(125, 110), Vector2(960, 540), Vector2(800, 400)])
	_check(_near(got[0], Color.RED) and _near(got[1], Color.RED) and _empty(got[2]) and _empty(got[3]) and _near(got[4], blue),
		"%s 2 範囲の外の画面に赤 %s" % [label, got.map(func(c: Color) -> String: return c.to_html(false))])
	# 3：frm への置き換えで透明を書いても、下の青い窓は消えない。
	_scene(PUT_FRM + "for y = 350, 449 do for x = 700, 799 do obj.putpixel(x, y, 0x000000, 0) end end")
	got = await _read([Vector2(750, 400), Vector2(800, 400), Vector2(650, 320)])
	_check(_near(got[0], blue) and _near(got[1], blue) and _near(got[2], blue), "%s 3 透明を書いても下の青は消えない %s" % [label, got[0].to_html(false)])
	# 4：frm に赤を書いてから obj.draw()。物を描いた所では物が赤の上に見える。
	_scene(PUT_FRM + "for y = 500, 599 do for x = 700, 799 do obj.putpixel(x, y, 0xff0000, 1) end end; obj.draw()")
	got = await _read([Vector2(730, 540), Vector2(780, 540), Vector2(900, 540), Vector2(730, 620)])
	_check(_near(got[0], Color.RED) and _near(got[1], orange) and _near(got[2], orange) and _empty(got[3]),
		"%s 4 物が赤の上に見える %s" % [label, got.map(func(c: Color) -> String: return c.to_html(false))])
	# 6：getpixel（frm）だけで、draw も画像の差し替えもしない文でも、下の絵を読めて、物の見た目は変わらない。
	_scene(GET_FRM + "local c = obj.getpixel(800, 400); obj.ox = 0")
	got = await _read([Vector2(960, 540), Vector2(800, 400), Vector2(1200, 540)])
	var store: Pixels.Store = canvas.pixel_store()
	var middle := Color(0, 0, 0, 0)
	var size := Vector2i.ZERO
	for key: Variant in store.memory:
		var seen: Image = store.memory[key].image
		size = seen.get_size()
		middle = seen.get_pixel(800, 400)
	_check(_near(got[0], orange) and _near(got[1], blue) and _empty(got[2]) and size == Vector2i(1920, 1080) and _near(middle, blue),
		"%s 6 読むだけの文でも下の絵が読めて見た目は同じ 記憶 %d・%s・%s" % [label, store.count(), size, middle.to_html(false)])
	_check(canvas.pixels_settled(), "%s 6 落ち着いた後は真" % label)
	# 8：下の絵を読んで、その色で frm に書き戻す（半透明の通常合成）。青の上に半透明の赤＝紫っぽい色。
	_scene(GET_FRM + PUT_FRM + "obj.pixeloption('blend', 0); obj.putpixel(800, 400, 0xff0000, 0.5); local c = obj.getpixel(800, 400); "\
		+ "obj.putpixel(100, 100, c, 1)")
	got = await _read([Vector2(100, 100)])
	_check(absi(got[0].r8 - 128) <= 8 and absi(got[0].b8 - 128) <= 8 and got[0].g8 <= 4,
		"%s 8 読んだ色を書き戻せる（青に半透明の赤）%s" % [label, got[0].to_html(false)])


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array, frames := 15) -> Array:
	for i in maxi(frames, 1):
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
