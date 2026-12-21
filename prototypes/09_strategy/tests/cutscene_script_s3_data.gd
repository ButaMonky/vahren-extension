# スクリプト制御の受け渡し札（obj.getpixeldata・obj.putpixeldata、#2673 段階3e）と、AviUtl2 の説明書の書き方に沿った
# 短い文の通しの試験。前半は画面なし（run の結果だけ）、後半は実際の画素（Canvas と PreviewCanvas）。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Pixels := preload("res://scripts/strategy/cutscene_script_pixels.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

const TOLERANCE := 3
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}

# AviUtl2 の説明書の書き方に沿った文（通しの試験。文は変えずに動かす）。
# 1：全画素の明るさを反転する。
const INVERT := "obj.pixeloption('type','rgb')\nlocal w,h = obj.getpixel()\nfor y=0,h-1 do\n  for x=0,w-1 do\n"\
	+ "    local r,g,b,a = obj.getpixel(x,y)\n    obj.putpixel(x,y,255-r,255-g,255-b,a)\n  end\nend"
# 2：copypixel で横に 10 画素ずらす。
const SHIFT := "local w,h = obj.getpixel()\nfor y=0,h-1 do\n  for x=w-1,10,-1 do\n    obj.copypixel(x,y,x-10,y)\n  end\nend"
# 3：getpixeldata → putpixeldata で写す。
const COPY := "local data,w,h = obj.getpixeldata('object','rgba')\nobj.putpixeldata('tempbuffer',data,w,h,'rgba')\nobj.load('tempbuffer')\nobj.draw(0,150)"
# 赤い 60×40 の左 10 列を緑にした物（2 の下ごしらえ）。
const SETUP_SHIFT := "obj.clearbuffer('obj',60,40,0xff0000)\nfor y=0,39 do for x=0,9 do obj.putpixel(x,y,0x00ff00,1) end end\n"

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Pixels.reset_for_tests()
	_token_basics()
	_token_safety()
	_frame_token()
	_limits()
	_through()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _pixel_cases(label)
		canvas.queue_free()
		await process_frame
	Pixels.reset_for_tests()
	_finish()


# Lua の文を、物の大きさ size で動かす。
func _lua(source: String, size := Vector2(10, 10)) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"size": size, "script_order": 0})
	return ScriptControl.run(source, values)


func _ops(r: Dictionary) -> Array:
	var names := []
	for op: Dictionary in r.get("list", []):
		names.append(str(op.op))
	return names


# 合格1：札の形（画面なし）。
func _token_basics() -> void:
	var r := _lua("local d,w,h = obj.getpixeldata('object'); obj.ox, obj.oy = w, h; obj.oz = type(d) == 'table' and 1 or 0\n"
		+ "obj.rx = d[1] == nil and 1 or 0; obj.ry = d.x == nil and 1 or 0; obj.sx = #d", Vector2(12, 7))
	_check(r.problem == "" and r.ox == 12.0 and r.oy == 7.0 and r.oz == 1.0 and r.rx == 1.0 and r.ry == 1.0 and r.sx == 0.0,
		"札は表で、幅・高さが obj の大きさ、中身は見えない %s" % [r])
	r = _lua("local d,w,h = obj.getpixeldata('tempbuffer'); obj.ox, obj.oy = w, h; obj.oz = d == nil and 1 or 0")
	_check(r.problem == "" and r.ox == 0.0 and r.oy == 0.0 and r.oz == 1.0, "tmp を作っていなければ nil,0,0 %s" % [r])
	r = _lua("local d,w,h = obj.getpixeldata('cache:none'); local e = obj.getpixeldata('image:x.png'); local f = obj.getpixeldata('bogus')\n"
		+ "obj.ox, obj.oy = w, (d == nil and e == nil and f == nil) and 1 or 0")
	_check(r.problem == "" and r.ox == 0.0 and r.oy == 1.0, "作っていない cache・知らない名前は nil %s" % [r])
	# tmp を作れば取れる。短い名前・形式の指定。
	r = _lua("obj.clearbuffer('tmp',20,10); local d,w,h = obj.getpixeldata('tmp','bgra'); obj.ox, obj.oy = w, h\n"
		+ "local e,w2,h2 = obj.getpixeldata('cache:a'); obj.oz = e == nil and 1 or 0")
	_check(r.problem == "" and r.ox == 20.0 and r.oy == 10.0 and r.oz == 1.0, "tmp の札と短い名前 %s" % [r])
	# 画素の関数を使うので、命令数の上限が上がる（getpixeldata だけの文は何も作らないで終わる）。
	_check(Pixels.open_count() == 0, "文が終われば記憶は空（開いた数 %d）" % Pixels.open_count())


# 合格4：偽造・使い回し・形（画面なし）。
func _token_safety() -> void:
	var r := _lua("local d,w,h = obj.getpixeldata('object'); local s = obj.getpixeldata('object')\n"
		+ "obj.ox = obj.putpixeldata('framebuffer', d, 100, 100) == false and 1 or 0\n"
		+ "obj.oy = obj.putpixeldata('object', {}, 10, 10) == false and 1 or 0\n"
		+ "obj.oz = obj.putpixeldata('object', 'abc', 10, 10) == false and 1 or 0\n"
		+ "obj.rx = obj.putpixeldata('object', nil, 10, 10) == false and 1 or 0\n"
		+ "obj.ry = obj.putpixeldata('image:x', d, 10, 10) == false and 1 or 0\n"
		+ "obj.sx = obj.putpixeldata('object', d, 0, 10) == false and 1 or 0\n"
		+ "obj.sy = obj.putpixeldata('object', d, 'a', 10) == false and 1 or 0")
	_check(r.problem == "" and r.ox == 1.0 and r.oy == 1.0 and r.oz == 1.0 and r.rx == 1.0 and r.ry == 1.0 and r.sx == 1.0 and r.sy == 1.0,
		"画面の大きさでない frm・自分で作った表・文字・nil・image・0 幅は false %s" % [r])
	# 札の中身を表として読もうとしても何も無く、札の写しの表を作っても通らない（文の中では metatable の関数は使えない）。
	r = _lua("local d = obj.getpixeldata('object'); local n = 0; for k, v in pairs(d) do n = n + 1 end\n"
		+ "local copy = {}; for k, v in pairs(d) do copy[k] = v end\n"
		+ "obj.ox = n; obj.oy = obj.putpixeldata('object', copy, 10, 10) == false and 1 or 0\n"
		+ "obj.oz = obj.putpixeldata('object', {1, 2, 3}, 10, 10) == false and 1 or 0")
	_check(r.problem == "" and r.ox == 0.0 and r.oy == 1.0 and r.oz == 1.0, "札は空に見え、写しや似せた表は通らない %s" % [r])
	# 札の使い回し（同じ文の中で何度でも）と、幅・高さを札の大きさに収める。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); local d,w,h = obj.getpixeldata('object')\n"
		+ "obj.clearbuffer('obj',10,10,0x0000ff)\n"
		+ "local a = obj.putpixeldata('tempbuffer', d, 99, 99); local b = obj.putpixeldata('cache:q', d, 4, 3)\n"
		+ "local t1,w1,h1 = obj.getpixeldata('tempbuffer'); local t2,w2,h2 = obj.getpixeldata('cache:q')\n"
		+ "obj.ox, obj.oy, obj.oz, obj.rx = w1, h1, w2, h2; obj.ry = (a and b) and 1 or 0")
	_check(r.problem == "" and r.ox == 10.0 and r.oy == 10.0 and r.oz == 4.0 and r.rx == 3.0 and r.ry == 1.0,
		"同じ札を何度も使える・大きい幅は札の大きさに収める %s" % [r])
	# 札は元の中身の写し：あとで元を書き換えても変わらない。
	r = _lua("obj.clearbuffer('obj',10,10,0xff0000); local d,w,h = obj.getpixeldata('object')\n"
		+ "obj.putpixel(1,1,0x00ff00,1); obj.putpixeldata('object', d, w, h)\n"
		+ "local c = obj.getpixel(1,1); obj.ox = c")
	_check(r.problem == "" and r.ox == 16711680.0, "札は取った時の写し %s" % [r])
	# 文をまたぐと使えない（前の文の札の表は、別の文では偽物）。
	_lua("obj.clearbuffer('obj',10,10,0xff0000); kept = obj.getpixeldata('object')")
	r = _lua("obj.clearbuffer('obj',10,10,0x0000ff); obj.ox = obj.putpixeldata('object', kept, 10, 10) == false and 1 or 0")
	_check(r.problem == "" and r.ox == 1.0, "前の文の札は使えない %s" % [r])


# frm の札（画面なし）：下の絵の枠が取れれば画面と同じ大きさの札になり、frm へは同じ大きさのときだけ入れられる。
func _frame_token() -> void:
	var r := _lua("local d,w,h = obj.getpixeldata('framebuffer'); obj.ox, obj.oy = w, h\n"
		+ "obj.oz = obj.putpixeldata('framebuffer', d, w, h) and 1 or 0; obj.rx = obj.putpixeldata('framebuffer', d, 100, 100) and 1 or 0\n"
		+ "local e = obj.getpixeldata('object'); obj.ry = obj.putpixeldata('framebuffer', e, 10, 10) and 1 or 0", Vector2(10, 10))
	_check(r.problem == "" and r.ox == 1920.0 and r.oy == 1080.0 and r.oz == 1.0 and r.rx == 0.0 and r.ry == 0.0,
		"frm の札：画面と同じ大きさだけ入る %s" % [r])
	_check(r.reads_frame and "pixels" in _ops(r), "frm へ入れると差分が出て、下の絵を読む %s" % [_ops(r)])
	_check(Pixels.open_count() == 0, "文が終われば空")


# 上限（画面なし）。
func _limits() -> void:
	# 8 枚まで。9 枚目は nil。
	var r := _lua("local n, nils = 0, 0\nfor i = 1, 12 do local d = obj.getpixeldata('object'); if d then n = n + 1 else nils = nils + 1 end end\nobj.ox, obj.oy = n, nils")
	_check(r.problem == "" and r.ox == 8.0 and r.oy == 4.0, "札は 1回の文で 8 枚まで %s" % [r])
	# 画素の上限（8,388,608）に数える：2000×2000 の obj を開く（800万）と、札（400万）は入らない。
	r = _lua("obj.clearbuffer('obj',2000,2000,0xff0000); local d,w,h = obj.getpixeldata('object'); obj.ox = d == nil and 1 or 0; obj.oy = w",
		Vector2(2000, 2000))
	_check(r.problem == "" and r.ox == 1.0 and r.oy == 0.0, "札の画素も文の上限に数える %s" % [r])
	# 札は写しとして数えるので、上限の内なら 1000×1000 の obj（200万）に札を 2 枚（200万）取れる。3 枚目で超える（200万×… 実際は 800万を超える）。
	r = _lua("obj.clearbuffer('obj',1000,1000,0xff0000); local n = 0\nfor i = 1, 8 do if obj.getpixeldata('object') then n = n + 1 end end\nobj.ox = n",
		Vector2(1000, 1000))
	_check(r.problem == "" and r.ox == 6.0, "札の合計が上限を超えたら nil（1000×1000：開く 200万 + 札 6 枚 600万 = 800万） %s" % [r])
	# putpixeldata も上限を守る（入れ替えで増える分）。失敗しても元の中身は残る。
	r = _lua("obj.clearbuffer('obj',1000,1000,0xff0000); local n = 0\nfor i = 1, 8 do if obj.getpixeldata('object') then n = n + 1 end end\n"
		+ "local d = obj.getpixeldata('object'); obj.ox = d == nil and 1 or 0; local c = obj.getpixel(5,5); obj.oy = c",
		Vector2(1000, 1000))
	_check(r.problem == "" and r.ox == 1.0 and r.oy == 16711680.0, "上限で取れなくても元の中身は残る %s" % [r])
	r = _lua("obj.clearbuffer('obj',1800,1800,0xff0000); local d = obj.getpixeldata('object')\n"
		+ "obj.ox = d == nil and 1 or 0; obj.clearbuffer('obj',100,100,0x0000ff); local e = obj.getpixeldata('object'); obj.oy = e and 1 or 0\n"
		+ "obj.oz = obj.putpixeldata('tempbuffer', e, 100, 100) and 1 or 0",
		Vector2(1800, 1800))
	_check(r.problem == "" and r.ox == 1.0 and r.oy == 1.0 and r.oz == 1.0, "大きな物を作り直したあとは取れる %s" % [r])
	# putpixeldata の失敗（大きな物 2 つ）：開いた分と合わせて上限を超えるなら false。
	r = _lua("obj.clearbuffer('obj',1800,1800,0xff0000); obj.clearbuffer('tmp',1,1)\n"
		+ "local d = obj.getpixeldata('tmp')\nlocal ok = obj.putpixeldata('object', d, 1, 1); obj.ox = ok and 1 or 0; obj.oy = obj.getpixel()",
		Vector2(1800, 1800))
	_check(r.problem == "" and r.ox == 1.0, "小さな札を大きな obj に入れれば obj は小さくなる %s" % [r])
	# 同じ札の繰り返しにも仕事量の上限（置き換えで _used が戻っても、入れた合計は数える）。
	var t0 := Time.get_ticks_msec()
	r = _lua("local d,w,h = obj.getpixeldata('framebuffer'); local n = 0\n"
		+ "for i = 1, 40 do if obj.putpixeldata('framebuffer', d, w, h, 'bgra') then n = n + 1 end end\nobj.ox = n")
	var ms := Time.get_ticks_msec() - t0
	_check(r.problem == "" and r.ox >= 1.0 and r.ox <= 2.0, "同じ札の繰り返しは途中から false（1920×1080 bgra） %s" % [r])
	print("繰り返し putpixeldata の所要 ", ms, " ms")
	_check(ms < 3000, "上限で速く終わる（%d ms）" % ms)
	_check(Pixels.open_count() == 0, "文が終われば空")


# 合格5：通しの試験（画面なしの確かめ：run の結果）。
func _through() -> void:
	# 1：反転。
	var r := _lua("obj.clearbuffer('obj',60,40,0xff0000)\n" + INVERT + "\nlocal c,a = obj.getpixel(5,5,'col'); obj.ox, obj.oy = c, a", Vector2(60, 40))
	_check(r.problem == "" and r.ox == 65535.0 and r.oy == 1.0, "反転：赤が水色 %s" % [r])
	# 2：横に 10 ずらす。
	r = _lua(SETUP_SHIFT + SHIFT + "\nlocal a = obj.getpixel(15,5); local b = obj.getpixel(25,5); local c = obj.getpixel(5,5)\nobj.ox, obj.oy, obj.oz = a, b, c",
		Vector2(60, 40))
	_check(r.problem == "" and r.ox == 65280.0 and r.oy == 16711680.0 and r.oz == 65280.0, "10 画素ずらす：15 が緑・25 が赤 %s" % [r])
	# 3：getpixeldata → putpixeldata で写す（tmp に写り、draw される）。
	r = _lua("obj.clearbuffer('obj',60,40,0xff0000)\n" + COPY, Vector2(60, 40))
	_check(r.problem == "" and "draw" in _ops(r) and "clear" in _ops(r), "写す：tmp への clear・pixels と draw %s" % [_ops(r)])
	# 描画リストの順：obj への pixels は無く、tmp の clear → pixels → load（tmp）→ draw。
	var names := _ops(r)
	var at_clear := names.find("clear", 1)
	_check(at_clear >= 0 and names.find("pixels") > at_clear, "tmp の clear のあとに pixels %s" % [names])


# 画素の試験の本体。
func _pixel_cases(label: String) -> void:
	var got: Array = []
	# 2：赤い clearbuffer の obj から札を作り、tmp に入れて load・draw：下に赤い写し。
	var through := "obj.clearbuffer('obj',100,100,0xff0000)\nlocal d,w,h = obj.getpixeldata('object')\nobj.putpixeldata('tempbuffer',d,w,h)\nobj.load('tempbuffer')\nobj.draw(0,150)"
	_show([_track("w", WINDOW, through)])
	got = await _read([Vector2(800, 550), Vector2(840, 590), Vector2(760, 510), Vector2(800, 400)])
	_check(_near(got[0], Color.RED) and _near(got[1], Color.RED) and _near(got[2], Color.RED) and _empty(got[3]),
		"%s 下に赤い写し %s %s" % [label, got[0].to_html(false), got[3].to_html(false)])
	# 3：rgba で取って bgra として入れると、赤が青になる。
	var swap := "obj.clearbuffer('obj',100,100,0xff0000); local d,w,h = obj.getpixeldata('object','rgba'); obj.putpixeldata('object',d,w,h,'bgra')"
	_show([_track("w", WINDOW, swap)])
	got = await _read([Vector2(800, 400), Vector2(760, 360)])
	_check(_near(got[0], Color.BLUE) and _near(got[1], Color.BLUE), "%s 赤が青になる %s" % [label, got[0].to_html(false)])
	# 同じ形式なら赤のまま。形式を省けば rgba。
	_show([_track("w", WINDOW, "obj.clearbuffer('obj',100,100,0xff0000); local d,w,h = obj.getpixeldata('object','bgra'); obj.putpixeldata('object',d,w,h,'bgra')")])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], Color.RED), "%s 同じ形式なら赤のまま %s" % [label, got[0].to_html(false)])
	# 札の幅・高さを小さくして入れると、物が小さくなる（obj.w・obj.h も替わる）。
	var small := "obj.clearbuffer('obj',100,100,0xff0000); local d,w,h = obj.getpixeldata('object'); obj.putpixeldata('object',d,40,40)"
	_show([_track("w", WINDOW, small)])
	got = await _read([Vector2(800, 400), Vector2(815, 400), Vector2(830, 400)])
	_check(_near(got[0], Color.RED) and _near(got[1], Color.RED) and _empty(got[2]),
		"%s 40×40 に収めた物が出る %s %s" % [label, got[1].to_html(false), got[2].to_html(false)])
	# 5-1：反転（赤 → 水色）。
	_show([_track("w", WINDOW, "obj.clearbuffer('obj',60,40,0xff0000)\n" + INVERT)])
	got = await _read([Vector2(800, 400), Vector2(775, 385)])
	_check(_near(got[0], Color(0, 1, 1)) and _near(got[1], Color(0, 1, 1)), "%s 反転で水色 %s" % [label, got[0].to_html(false)])
	# 5-2：10 画素ずらす。
	_show([_track("w", WINDOW, SETUP_SHIFT + SHIFT)])
	got = await _read([Vector2(775, 400), Vector2(785, 400), Vector2(795, 400)])
	_check(_near(got[0], Color.GREEN) and _near(got[1], Color.GREEN) and _near(got[2], Color.RED),
		"%s ずらした緑 %s %s %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false)])
	# 5-3：写す（下に写し）。
	_show([_track("w", WINDOW, "obj.clearbuffer('obj',60,40,0x00ff00)\n" + COPY)])
	got = await _read([Vector2(800, 550), Vector2(800, 400)])
	_check(_near(got[0], Color.GREEN) and _empty(got[1]), "%s 写しが下に出る %s" % [label, got[0].to_html(false)])


func _track(id: String, properties: Dictionary, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": [script]}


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
