# スクリプト制御の文字（#2673 段階2f）を確かめる：setfont・getfont・load("text")・load("text.layout")。
# 画面なし：書体の値・測った大きさ・0文字・テキストの物の上。画素：文字の絵が、測った大きさの四角の中に収まっていること。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")

const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}

var passed := 0
var failed := 0
var canvas: Control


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
		await _cases(label)
		canvas.queue_free()
		await process_frame
	Assets.clear()
	_finish()


func _lua(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {})
	return ScriptControl.run(source, values)


func _pure() -> void:
	# 1：getfont の既定と setfont。次の文では既定に戻る。
	var r := _lua("local n, s, d, a, b, bo, it, sp, li = obj.getfont(); obj.ox = s; obj.oy = d; obj.rz = (n == '' and a == 0xffffff and b == 0 and not bo and not it and sp == 0 and li == 0) and 1 or 0")
	_check(r.problem == "" and r.ox == 34.0 and r.oy == 0.0 and r.rz == 1.0, "getfont の既定 %s" % [r])
	r = _lua("obj.setfont('',40,3,0xff0000,0x000000); local n, s, d, a, b = obj.getfont(); obj.ox = s; obj.oy = d; obj.rx = a; obj.ry = b; obj.rz = n == '' and 1 or 0")
	_check(r.ox == 40.0 and r.oy == 3.0 and r.rx == float(0xff0000) and r.ry == 0.0 and r.rz == 1.0, "setfont の後は同じ値 %s" % [r])
	r = _lua("obj.setfont('x',20,0,0xffffff,0,1,1,3,5); local n, s, d, a, b, bo, it, sp, li = obj.getfont(); obj.ox = (bo and it) and sp or -1; obj.oy = li; obj.rz = n == 'x' and 1 or 0")
	_check(r.ox == 3.0 and r.oy == 5.0 and r.rz == 1.0, "太字・斜体・字間・行間 %s" % [r])
	r = _lua("obj.setfont('',99999)\nlocal _, s = obj.getfont(); obj.ox = s")
	_check(r.ox == 4096.0, "大きさは 4096 まで")
	# 2：text.layout は絵を作らず、obj.w は変わらない。
	r = _lua("obj.w = 77; local w, h = obj.load('text.layout','あいう'); obj.ox = w; obj.oy = h; obj.rz = obj.w")
	_check(r.ox > 0.0 and r.oy > 0.0 and r.rz == 77.0 and not r.get("obj_changed", false), "text.layout の大きさ %s" % [r])
	r = _lua("local a, b, c, d = obj.load('text.layout','あいう',0,0,4); obj.ox = a; obj.oy = b; obj.rx = c; obj.ry = d")
	_check(r.ox > 0.0 and r.oy > 0.0 and r.rx == 0.0 and r.ry == 0.0, "揃え 4（中央）は中心が 0,0 %s" % [r])
	r = _lua("local a, b, c, d = obj.load('text.layout','あいう',0,0,0); obj.ox = a; obj.rx = c; obj.ry = d; obj.oy = b")
	_check(is_equal_approx(r.rx, r.ox * 0.5) and is_equal_approx(r.ry, r.oy * 0.5), "揃え 0（左上）の中心 %s" % [r])
	# 大きいほど広い。複数行は高い。
	r = _lua("local w1, h1 = obj.load('text.layout','AB'); local w2, h2 = obj.load('text.layout','AB\\nAB'); obj.ox = h2 / h1; obj.oy = w2 / w1")
	_check(r.ox > 1.7 and r.ox < 2.3 and absf(r.oy - 1.0) < 0.01, "2行は高さが倍近い %s" % [r])
	r = _lua("obj.setfont('',20); local w1 = obj.load('text.layout','AB'); obj.setfont('',40); local w2 = obj.load('text.layout','AB'); obj.ox = w2 / w1")
	_check(r.ox > 1.7 and r.ox < 2.3, "大きさの印と setfont で幅が変わる %s" % [r])
	r = _lua("obj.setfont('',20); local w1 = obj.load('text.layout','AB'); local w2 = obj.load('text.layout','<s40>AB'); obj.ox = w2 / w1")
	_check(r.ox > 1.7 and r.ox < 2.3, "<s大きさ> の印 %s" % [r])
	r = _lua("local w1 = obj.load('text.layout','AB'); local w2 = obj.load('text.layout','<#ff0000>AB<#>'); local w3 = obj.load('text.layout','<<<<'); obj.ox = w1 - w2; obj.oy = w3")
	_check(r.ox == 0.0 and r.oy > 0.0, "色の印は幅に入らない・<< は「<」 %s" % [r])
	# 上限：長すぎる文字・大きすぎる大きさでも 4096 に収まり、固まらない。
	var started := Time.get_ticks_msec()
	r = _lua("obj.setfont('',4096); local w, h = obj.load('text.layout', string.rep('あ', 20000)); obj.ox = w; obj.oy = h")
	_check(r.problem == "" and r.ox <= 4096.0 and r.oy <= 4096.0 and r.ox > 0.0, "大きな文字は 4096 に収まる %s" % [r])
	_check(Time.get_ticks_msec() - started < 5000, "大きな文字で固まらない")
	# 5：0 文字は false、テキストの物の上は false。
	r = _lua("obj.rz = obj.load('text','AB',1,0) and 1 or 0; obj.ox = obj.load('text','') and 1 or 0; obj.oy = obj.load('text','AB') and 1 or 0")
	_check(r.rz == 0.0 and r.ox == 0.0 and r.oy == 1.0, "0 文字・空は false %s" % [r])
	r = _lua("obj.ox = obj.load('text','AB',1,1) and 1 or 0; obj.oy = obj.w")
	_check(r.ox == 1.0 and r.oy > 0.0, "時間 × 速さ = 1 文字は読める %s" % [r])
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"options": {"text_object": true}})
	r = ScriptControl.run("obj.ox = obj.load('text','AB') and 1 or 0", values)
	_check(r.ox == 0.0, "テキストの物の上では false %s" % [r])
	# 書体ファイルの名前（作品のフォルダの外）は既定の書体に直る（落ちない）。
	r = _lua("obj.setfont('../evil.ttf',30); obj.ox = obj.load('text.layout','AB')")
	_check(r.problem == "" and r.ox > 0.0, "外の書体ファイルは既定の書体 %s" % [r])
	# setfont に inf・nan・巨大な数を渡しても文が止まらず、範囲に収まる。
	r = _lua("obj.setfont('',1e30,1e30,1e30,-1e30,1,1,1e30,1e30); local _, s, d, a, b, _, _, sp, li = obj.getfont(); obj.ox = s; obj.oy = d; obj.rx = a; obj.ry = b; obj.rz = sp + li")
	_check(r.problem == "" and r.ox == 4096.0 and r.oy == 6.0 and r.rx == float(0xffffff) and r.ry == 0.0 and r.rz == 1280.0, "setfont の巨大な数は範囲に収まる %s" % [r])
	r = _lua("local inf = 1/0; local nan = inf - inf; obj.setfont('',inf,nan,inf,-inf,0,0,nan,inf); local _, s, d, a, b, _, _, sp, li = obj.getfont(); obj.ox = s; obj.oy = d; obj.rx = a; obj.ry = b; obj.rz = sp + li; obj.load('text','AB')")
	_check(r.problem == "" and r.ox == 4096.0 and r.oy == 0.0 and r.rx == float(0xffffff) and r.ry == 0.0 and r.rz == 768.0, "setfont の inf・nan %s" % [r])
	# 1行の区間は 1024 まで。
	var many := ""
	for i in 3000:
		many += "<#ff0000>a<#00ff00>"
	var laid := Assets.text_layout([many, 20.0, 0.0, 16777215.0, 0.0, 0.0, 0.0, 0.0, 0.0, "", -1.0, -1.0])
	_check(laid.lines.size() == 1 and laid.lines[0].runs.size() <= 1024 and laid.w > 0, "区間は 1 行 1024 まで %d" % laid.lines[0].runs.size())
	# 太字・斜体の余白が増える。
	var plain := Assets.text_layout(["gj", 100.0, 0.0, 16777215.0, 0.0, 0.0, 0.0, 0.0, 0.0, "", -1.0, -1.0])
	var fancy := Assets.text_layout(["gj", 100.0, 0.0, 16777215.0, 0.0, 1.0, 1.0, 0.0, 0.0, "", -1.0, -1.0])
	_check(fancy.pad > plain.pad, "太字・斜体は余白が増える %d > %d" % [fancy.pad, plain.pad])
	# 描画リストに load の op（kind text）が入る。
	r = _lua("obj.load('text','AB'); obj.draw()")
	var found := false
	for op: Dictionary in r.list:
		if str(op.op) == "load" and str(op.kind) == "text" and op.w > 0 and op.h > 0:
			found = true
	_check(found, "描画リストに load text")


func _track(id: String, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}


func _cases(label: String) -> void:
	# 3：白い文字。測った大きさの四角の中に白い画素があり、外（±3 画素より外）には無い。
	for source: String in ["obj.setfont('',60,0,0xffffff); obj.load('text','AB'); obj.draw()",
			"obj.setfont('',60,3,0xffffff,0x000000); obj.load('text','AB'); obj.draw()",
			"obj.setfont('',48,1,0xffffff,0x888888,1,1,4,10); obj.load('text','AB\\nCD'); obj.draw()",
			"obj.setfont('',60,0,0xffffff); obj.load('text','AB')"]:
		var size := _measure(source)
		_show([_track("w", source)])
		var image := await _screenshot()
		var box := _white_box(image)
		var center := Vector2(800, 400)
		var expected := Rect2(center - size * 0.5, size)
		var ok: bool = box.has_area() and expected.grow(3.0).encloses(box)
		_check(ok, "%s 白い画素が測った四角の中 %s box=%s 期待=%s" % [label, source.substr(0, 40), box, expected])
		_check(_count_white(image, expected) > 20, "%s 四角の中に白い画素がある" % label)
	# 4：赤い文字。
	_show([_track("w", "obj.setfont('',60,0,0xffffff); obj.load('text','<#ff0000>A'); obj.draw()")])
	var image := await _screenshot()
	_check(_count(image, func(c: Color) -> bool: return c.r8 > 200 and c.g8 < 60 and c.b8 < 60) > 20, "%s 赤い文字" % label)
	# 大きな太字・斜体・下へ突き出る字（g・j）：測った四角の縁の1画素内側に、文字の色が出ない（端が切れていない）。
	for source: String in ["obj.setfont('',64,0,0xffffff,0,1,1); obj.load('text','gjyfAJ'); obj.draw()",
			"obj.setfont('',70,3,0xffffff,0x000000,1,0); obj.load('text','gjy'); obj.draw()",
			"obj.setfont('',60,5,0xffffff,0x000000,1,1); obj.load('text','gjyf'); obj.draw()",
			"obj.setfont('',60,1,0xffffff,0x888888,0,1); obj.load('text','fjg'); obj.draw()"]:
		var size := _measure(source)
		_show([_track("w", source)])
		var shot := await _screenshot()
		var edge := _edge_dirty(shot, Rect2(Vector2(800, 400) - size * 0.5, size))
		_check(size.x > 100.0 and edge == 0, "%s 端が切れていない %s 縁の汚れ=%d" % [label, source.substr(0, 50), edge])
	# 文字送り：1 文字と全部で、出る画素の数が違う。
	_show([_track("w", "obj.setfont('',60,0,0xffffff); obj.load('text','AB',1,1); obj.draw()")])
	var one := _count_white(await _screenshot(), Rect2(0, 0, 1920, 1080))
	_show([_track("w", "obj.setfont('',60,0,0xffffff); obj.load('text','AB'); obj.draw()")])
	var both := _count_white(await _screenshot(), Rect2(0, 0, 1920, 1080))
	_check(one > 20 and both > one, "%s 文字送りの文字数 %d < %d" % [label, one, both])
	# 空の文字は物のまま（窓の色が残る）。
	_show([_track("w", "obj.load('text','AB',1,0); obj.draw()")])
	image = await _screenshot()
	var at := _pixel(image, Vector2(800, 400))
	_check(absi(at.r8 - 0xe6) <= 3 and absi(at.g8 - 0x99) <= 3, "%s 0 文字のときは物のまま" % label)


# 文の load("text.layout") で測った大きさを出す。文の最後の load("text", ...) の行を text.layout に替えて測る。
func _measure(source: String) -> Vector2:
	var replaced := source.replace("obj.load('text',", "local mw, mh = obj.load('text.layout',").replace("; obj.draw()", "").replace("; obj.draw", "")
	var r := _lua(replaced + "; obj.ox = mw; obj.oy = mh")
	return Vector2(r.ox, r.oy)


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _screenshot() -> Image:
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _pixel(image: Image, point: Vector2) -> Color:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return image.get_pixelv(Vector2i((transform * point).round()))


# 舞台の座標の範囲の中の、白い画素の数。
func _count_white(image: Image, rect: Rect2) -> int:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var from := Vector2i((transform * rect.position).floor())
	var to := Vector2i((transform * rect.end).ceil())
	var n := 0
	for y in range(maxi(from.y, 0), mini(to.y, image.get_height())):
		for x in range(maxi(from.x, 0), mini(to.x, image.get_width())):
			var c := image.get_pixel(x, y)
			if c.r8 > 200 and c.g8 > 200 and c.b8 > 200:
				n += 1
	return n


# 測った四角（舞台の座標）の縁から1画素内側の、背景の色と違う画素の数（文字がはみ出して端で切れていると出る）。
func _edge_dirty(image: Image, rect: Rect2) -> int:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var from := Vector2i((transform * rect.position).ceil()) + Vector2i.ONE
	var to := Vector2i((transform * rect.end).floor()) - Vector2i(2, 2)
	var back := _pixel(image, Vector2(100, 100))
	var n := 0
	for x in range(from.x, to.x + 1):
		n += int(_is_ink(back, image.get_pixel(x, from.y))) + int(_is_ink(back, image.get_pixel(x, to.y)))
	for y in range(from.y, to.y + 1):
		n += int(_is_ink(back, image.get_pixel(from.x, y))) + int(_is_ink(back, image.get_pixel(to.x, y)))
	return n


func _is_ink(back: Color, c: Color) -> bool:
	return absi(c.r8 - back.r8) > 12 or absi(c.g8 - back.g8) > 12 or absi(c.b8 - back.b8) > 12


func _count(image: Image, test: Callable) -> int:
	var n := 0
	for y in image.get_height():
		for x in image.get_width():
			if test.call(image.get_pixel(x, y)):
				n += 1
	return n


# 画面の中の白い画素を囲む四角（舞台の座標）。無ければ空の四角。
func _white_box(image: Image) -> Rect2:
	var low := Vector2i(100000, 100000)
	var high := Vector2i(-1, -1)
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.r8 > 200 and c.g8 > 200 and c.b8 > 200:
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x), maxi(high.y, y))
	if high.x < 0:
		return Rect2()
	var forward: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var inverse := forward.affine_inverse()
	var a: Vector2 = inverse * Vector2(low)
	var b: Vector2 = inverse * Vector2(high + Vector2i.ONE)
	return Rect2(a, b - a)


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
