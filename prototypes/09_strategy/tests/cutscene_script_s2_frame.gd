# スクリプト制御の下の絵（フレームバッファ）：load("framebuffer")・copybuffer の "frm"・clearbuffer("frm")（#2673 段階2h）を画素で確かめる。
# 下の段に青い窓（中心 800,400・400×200）、上の段に中心 960,540 のメッセージ窓（スクリプトの物）を置く。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TOLERANCE := 3
const MINE := {"x": 760.0, "y": 440.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const BLUE := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#0000ffff", "border_color": "#0000ffff", "opacity": 1.0}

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


func _lua(source: String, key := "") -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"options": {"frame_key": key}})
	return ScriptControl.run(source, values)


# 画面なしで確かめる Lua 側の決まり。
func _pure() -> void:
	var r := _lua("obj.ox = obj.load('framebuffer') and obj.w or -1; obj.oy = obj.h")
	_check(r.ox == 1920.0 and r.oy == 1080.0 and r.reads_frame, "load framebuffer は舞台の大きさ %s" % [r])
	r = _lua("obj.load('framebuffer',100,50,300,200); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.ox == 300.0 and r.oy == 200.0, "範囲つきの大きさ")
	r = _lua("obj.ox = obj.copybuffer('tmp','frm') and 1 or 2")
	_check(r.ox == 1.0 and r.reads_frame, "copybuffer(tmp, frm)")
	r = _lua("obj.clearbuffer('obj',100,100); obj.ox = obj.copybuffer('frm','obj') and 1 or 2")
	_check(r.ox == 2.0, "大きさの違うものを frm へは写せない")
	r = _lua("obj.copybuffer('tmp','frm'); obj.ox = obj.copybuffer('frm','tmp') and 1 or 2")
	_check(r.ox == 1.0 and r.draw_state, "画面と同じ大きさなら frm へ写せて、描いたことになる")
	r = _lua("obj.clearbuffer('frm',0x00ff00)")
	_check(r.draw_state, "色つき clearbuffer(frm) は描いたことになる")
	# 読める物は1コマ 4 個まで。
	Assets.clear()
	var ok := 0
	for i in 6:
		r = _lua("obj.ox = obj.load('framebuffer') and 1 or 0", "123|o%d" % i)
		ok += int(r.ox)
	_check(ok == 4, "下の絵を読む物は4個まで %d" % ok)
	r = _lua("obj.ox = obj.load('framebuffer') and 1 or 0", "123|o0")
	_check(r.ox == 1.0, "同じ物が同じ時刻にもう一度聞いても枠は増えない")
	r = _lua("obj.ox = obj.load('framebuffer') and 1 or 0", "124|o9")
	_check(r.ox == 1.0, "時刻が変われば数え直す")
	Assets.clear()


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


func _cases(label: String) -> void:
	var got: Array = []
	var blue := Color.BLUE
	# 1：下の絵を物の画像にして 300 下へ。既定は透明な所も黒く不透明になるので、青い窓の写しが (800,700) に見え、
	# 元の窓の所 (800,400) は黒い絵に覆われる。透明度を保てば、元の窓の所には本物の窓が残る。
	_scene("obj.load('framebuffer'); obj.draw(0,300)")
	got = await _read([Vector2(800, 700), Vector2(800, 400), Vector2(800, 100)])
	_check(_near(got[0], blue) and _near(got[1], Color.BLACK, 2) and _empty(got[2]), "%s 下の絵が300下に見える %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	_scene("obj.load('framebuffer',0,0,1920,1080,true); obj.draw(0,300)")
	got = await _read([Vector2(800, 700), Vector2(800, 400), Vector2(800, 100)])
	_check(_near(got[0], blue) and _near(got[1], blue) and _empty(got[2]), "%s 保つと写しが300下 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 2：tmp に写して範囲を読む。範囲 (600,300,400,200) は青い窓の所。物の中心 (960,540) に出る（窓は x760〜1160・y440〜640）。
	_scene("obj.copybuffer('tmp','frm'); obj.load('tempbuffer',600,300,400,200); obj.draw()")
	got = await _read([Vector2(960, 540), Vector2(1100, 600), Vector2(1100, 660), Vector2(1200, 540)])
	_check(_near(got[0], blue) and _near(got[1], blue) and _empty(got[2]) and _empty(got[3]), "%s tmp 経由の範囲 %s" % [label, got[0].to_html(false)])
	# 2b：load の範囲指定でも同じ。
	_scene("obj.load('framebuffer',600,300,400,200,true); obj.draw()")
	got = await _read([Vector2(960, 540), Vector2(1100, 600), Vector2(1200, 540)])
	_check(_near(got[0], blue) and _near(got[1], blue) and _empty(got[2]), "%s load の範囲 %s" % [label, got[0].to_html(false)])
	# 3：透明度を保たないと、下の絵の透明な所が黒く不透明になる。窓の外の左上 (0,0) を中心に写す。
	_scene("obj.load('framebuffer',0,0,100,100); obj.draw()")
	got = await _read([Vector2(960, 540)])
	_check(_near(got[0], Color.BLACK, 2), "%s 既定は不透明（黒） %s" % [label, got[0].to_html(false)])
	_scene("obj.load('framebuffer',0,0,100,100,true); obj.draw()")
	got = await _read([Vector2(960, 540)])
	_check(_empty(got[0]), "%s 保つと透明のまま %s" % [label, got[0].to_html(false)])
	# 4：clearbuffer("frm", 緑)：画面全体が緑で、青い窓も隠れる。
	_scene("obj.clearbuffer('frm',0x00ff00)")
	got = await _read([Vector2(800, 400), Vector2(10, 10), Vector2(1800, 1000), Vector2(960, 540)])
	var green := Color("#00ff00")
	_check(_near(got[0], green) and _near(got[1], green) and _near(got[2], green) and _near(got[3], green), "%s 画面全体が緑 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 5：frm への copybuffer。画面と同じ大きさの tmp（下の絵の写しに、物の絵を 300 下へ描き足したもの）を左上に合わせて重ねる。
	# 窓の所 (800,400) は青のまま、物の絵が (960,840) に出て、元の物の場所 (960,540) には出ない。
	_scene("obj.copybuffer('tmp','frm'); obj.setoption('drawtarget','tempbuffer'); obj.draw(0,300); obj.setoption('drawtarget','framebuffer'); obj.copybuffer('frm','tmp')")
	got = await _read([Vector2(800, 400), Vector2(960, 840), Vector2(1100, 600)])
	_check(_near(got[0], blue) and _near(got[1], Color("#e69933")) and _empty(got[2]), "%s tmp から frm への重ね %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 6：大きさの違う tmp からの copybuffer("frm") は false（画面は元のまま、物も描かれない）。
	_scene("obj.clearbuffer('tmp',100,100,0xff0000); obj.ox = obj.copybuffer('frm','tmp') and 0 or 500; obj.draw()")
	got = await _read([Vector2(1460, 540), Vector2(960, 540)])
	_check(_near(got[0], Color("#e69933")) and _empty(got[1]), "%s 大きさが違うと false（ox が500のまま）%s" % [label, got[0].to_html(false)])
	# 7：6つ置くと、5つ目以降は false。5つ目の物だけ ox を 500 ずらす文にして確かめる。
	var tracks := [_track("blue", BLUE, "")]
	for i in 6:
		var shifted := "obj.load('framebuffer'); obj.draw(0,0,0,0)"
		if i == 4:
			shifted = "obj.ox = obj.load('framebuffer') and 0 or -600; obj.draw()"
		elif i == 5:
			shifted = "obj.ox = obj.load('framebuffer') and 0 or 600; obj.draw()"
		tracks.append(_track("s%d" % i, MINE, shifted))
	_show(tracks)
	got = await _read([Vector2(1560, 540), Vector2(360, 540)])
	_check(_near(got[0], Color("#e69933")), "%s 6つ目は読めず false になる（ox が600のまま）%s" % [label, got[0].to_html(false)])
	_check(_near(got[1], Color("#e69933")), "%s 5つ目も読めず false になる（ox が-600のまま）%s" % [label, got[1].to_html(false)])
	# 8：動く場面の下の絵と子画面の数。物を消すと子画面が戻る。
	_show([])
	await _read([Vector2(10, 10)])
	var base := _surfaces()
	_scene("obj.load('framebuffer'); obj.draw(0,300)")
	await _read([Vector2(10, 10)])
	var first := _surfaces()
	_check(first > base, "%s 下の絵の子画面が作られる %d/%d" % [label, first, base])
	for i in 10:
		canvas.seek(0.5 + 0.05 * (i + 1))
		await process_frame
	_check(_surfaces() == first, "%s 10コマ進めても増えない %d/%d" % [label, _surfaces(), first])
	_show([])
	await _read([Vector2(10, 10)])
	_check(_surfaces() == base, "%s 物を消すと戻る %d/%d" % [label, _surfaces(), base])
	# 9：読まない物は子画面を増やさない。
	_scene("obj.draw(0,300)")
	await _read([Vector2(10, 10)])
	var plain := _surfaces()
	_scene("obj.load('framebuffer'); obj.draw(0,300)")
	await _read([Vector2(10, 10)])
	_check(_surfaces() > plain, "%s 読む物だけ子画面が増える %d/%d" % [label, _surfaces(), plain])
	_show([])
	await _read([Vector2(10, 10)])


func _surfaces() -> int:
	return canvas.find_children("*", "SubViewport", true, false).size()


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array) -> Array:
	for i in 5:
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
