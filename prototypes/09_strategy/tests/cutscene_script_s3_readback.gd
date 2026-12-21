# スクリプト制御の読み戻しと止まった場面の描き直し（#2673 段階3c）を、実際の画素で確かめる。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る（10 は両方を同時に）。
# 読み戻しは描いた後に届くので、帯を出してから数コマ待ってから見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const Pixels := preload("res://scripts/strategy/cutscene_script_pixels.gd")

const TOLERANCE := 4
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const BLUE := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#0000ffff", "border_color": "#0000ffff", "opacity": 1.0}
const RED := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#ff0000ff", "border_color": "#ff0000ff", "opacity": 1.0}
const CENTER := "local c = obj.getpixel(obj.w/2, obj.h/2); obj.clearbuffer('obj',50,50,c)"

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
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
	await _both()
	_failure_paths()
	_finish()


func _track(id: String, properties: Dictionary, source: String, before := [], start := 0.0, finish := 2.0) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	var effects := before.duplicate()
	effects.append(script)
	return {"id": id, "kind": "message_window", "start": start, "end": finish, "properties": properties, "attached_effects": effects}


func _hue() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "色調補正")
	item.properties["filter_00_04"] = 120.0
	return item


func _cases(label: String) -> void:
	var got: Array = []
	# 1：青い窓の中心の色を読んで、50×50 の青にする。
	_show([_track("w", BLUE, CENTER)])
	got = await _read([Vector2(800, 400), Vector2(820, 420), Vector2(780, 380), Vector2(840, 400), Vector2(800, 440)])
	_check(_near(got[0], Color.BLUE) and _near(got[1], Color.BLUE) and _near(got[2], Color.BLUE) and _empty(got[3]) and _empty(got[4]),
		"%s 1 物の中心に 50×50 の青 %s" % [label, got.map(func(c: Color) -> String: return c.to_html(false))])
	var resamples: int = canvas.pixel_resamples()
	_check(resamples >= 1 and resamples <= 3, "%s 5 落ち着くまでの採時し直しが 3 回以下 %d" % [label, resamples])
	_check(canvas.pixels_settled(), "%s 12 落ち着いた後は真" % label)
	# 2：前の色調補正の後の色を読む。補正した窓そのものの色と同じで、補正前の色ではない。
	_show([_track("w", WINDOW, "obj.ox = 0", [_hue()])])
	var corrected: Color = (await _read([Vector2(800, 400)]))[0]
	_show([_track("w", WINDOW, CENTER, [_hue()])])
	got = await _read([Vector2(800, 400), Vector2(820, 420)])
	_check(_near(got[0], corrected) and _near(got[1], corrected) and not _near(corrected, Color8(0xe6, 0x99, 0x33), 20),
		"%s 2 読んだ色が補正後 %s / 補正した窓 %s" % [label, got[0].to_html(false), corrected.to_html(false)])
	# 3：文字を読み込んで白い画素を数える。1 個以上なら緑の 50×50 を出す。
	_show([_track("w", WINDOW, "obj.load('text','A'); local n = 0; for y = 0, obj.h - 1 do for x = 0, obj.w - 1 do "\
		+ "local c = obj.getpixel(x, y); if c == 0xffffff then n = n + 1 end end end; "\
		+ "if n >= 1 then obj.clearbuffer('obj',50,50,0x00ff00) end")])
	got = await _read([Vector2(800, 400), Vector2(820, 420)])
	_check(_near(got[0], Color.GREEN) and _near(got[1], Color.GREEN), "%s 3 文字の白い画素が 1 個以上 %s" % [label, got[0].to_html(false)])
	# 4：tmp に draw してから load("tempbuffer") して読む。
	_show([_track("w", BLUE, "obj.setoption('drawtarget','tempbuffer',100,100); obj.draw(); obj.setoption('drawtarget','framebuffer'); "\
		+ "obj.load('tempbuffer'); local c = obj.getpixel(50, 50); obj.clearbuffer('obj',50,50,c)")])
	got = await _read([Vector2(800, 400), Vector2(820, 420)])
	_check(_near(got[0], Color.BLUE) and _near(got[1], Color.BLUE), "%s 4 tmp に描いた窓の色が読める %s" % [label, got[0].to_html(false)])
	# 5：読み戻しが変わり続ける文でも止まる（文字を変え続ける）。
	_show([_track("w", WINDOW, "global.n = (tonumber(global.n) or 0) + 1; obj.load('text', string.rep('W', global.n % 9 + 1)); local c = obj.getpixel(1, 1); obj.ox = c")])
	await _read([Vector2(800, 400)])
	for i in 20:
		await process_frame
	_check(canvas.pixel_resamples() == 3, "%s 5 変わり続ける文は 3 回で止まる %d" % [label, canvas.pixel_resamples()])
	# 6：横に動かしながら再生しても、読んだ色は変わらない（2 コマ目以降）。
	_show([_track("w", BLUE, "obj.ox = obj.time * 100 - 50; " + CENTER)])
	var same := 0
	var total := 0
	for i in 10:
		canvas.seek(0.5 + 0.05 * i, true)
		await process_frame
		await RenderingServer.frame_post_draw
		await process_frame
		await RenderingServer.frame_post_draw
		if i >= 2:
			var moved := 800.0 + (0.5 + 0.05 * i) * 100.0 - 50.0
			var picked: Color = (await _read([Vector2(moved, 400)], 0))[0]
			total += 1
			if _near(picked, Color.BLUE):
				same += 1
	_check(total > 0 and same == total, "%s 6 動かしながらでも青のまま %d/%d" % [label, same, total])
	# 7：読み戻しを使う物を 10 個置くと、9 個目以降は読まない。
	var many := []
	for i in 10:
		many.append(_track("m%d" % i, WINDOW, "local c = obj.getpixel(1, 1); obj.ox = 0"))
	_show(many)
	await _read([Vector2(10, 10)])
	var store: Pixels.Store = canvas.pixel_store()
	_check(store.count() <= 8 and store.count() >= 1 and store.over_logged.size() == 2,
		"%s 7 9 個目以降は読まない 記憶 %d・ログした物 %d" % [label, store.count(), store.over_logged.size()])
	# 8：present の後は記憶が空。
	_show([_track("w", BLUE, CENTER)])
	await _read([Vector2(10, 10)])
	_check(canvas.pixel_store().count() >= 1, "%s 8 読み戻しの記憶が入っている" % label)
	canvas.present({"duration": 2.0, "tracks": []})
	_check(canvas.pixel_store().count() == 0, "%s 8 present の後に記憶が空 %d" % [label, canvas.pixel_store().count()])
	# 9：粒の型の文。物の絵を 50 画素おきに読み、その色の円を描く。
	var grain := "local w, h = obj.w, obj.h; local cols = {}; for y = 10, h - 1, 50 do for x = 10, w - 1, 50 do "\
		+ "cols[#cols + 1] = {x, y, (obj.getpixel(x, y))} end end; "\
		+ "for _, t in ipairs(cols) do obj.load('figure', '円', t[3], 8); obj.draw(t[1] - w / 2, t[2] - h / 2) end"
	_show([_track("w", WINDOW, grain)])
	got = await _read([Vector2(710, 360), Vector2(810, 410), Vector2(735, 385), Vector2(1100, 400)])
	_check(_near(got[0], Color8(0xe6, 0x99, 0x33), 8) and _near(got[1], Color8(0xe6, 0x99, 0x33), 8) and _empty(got[2]) and _empty(got[3]),
		"%s 9 窓の色の円が格子の位置に見える %s %s %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false)])
	# 11：読み戻しだけの文。読み戻しが起き、物の見た目は変わらない。
	_show([_track("w", WINDOW, "local c = obj.getpixel(1, 1); obj.ox = 0")])
	got = await _read([Vector2(800, 400), Vector2(610, 310), Vector2(1100, 400)])
	_check(_near(got[0], Color8(0xe6, 0x99, 0x33)) and _near(got[1], Color8(0xe6, 0x99, 0x33)) and _empty(got[2]) and canvas.pixel_store().count() == 1,
		"%s 11 読み戻しだけの文でも読み戻しが起き、見た目は同じ 記憶 %d" % [label, canvas.pixel_store().count()])
	# 12：帯を出した直後は偽。画素の関数を使わない作品ではいつも真。
	_show([_track("w", BLUE, CENTER)])
	_check(not canvas.pixels_settled(), "%s 12 帯を出した直後は偽" % label)
	await _read([Vector2(10, 10)])
	_check(canvas.pixels_settled(), "%s 12 落ち着いた後は真" % label)
	_show([_track("w", BLUE, "obj.ox = 0")])
	_check(canvas.pixels_settled(), "%s 12 画素の関数を使わない作品はいつも真" % label)
	await _read([Vector2(10, 10)])
	_check(canvas.pixels_settled() and canvas.pixel_store().count() == 0, "%s 12 使わない作品は記憶も作らない" % label)


# 13：読み戻しが届かない道（読む子画面が無い・木の外・大きさ違い）でも、待ちが外れて落ち着く。
func _failure_paths() -> void:
	var store := Pixels.Store.new()
	var read := {"pass": 99, "key": "k", "index": 0, "w": 4, "h": 4}
	var drawer := Render.Drawer.new()
	drawer._store = store
	drawer._reads = [read]
	store.pending[Pixels.Store.key_of("k", 0, 4, 4)] = true
	drawer._read_back()
	_check(store.settled(), "13 読む子画面が無いと待ちが外れる")
	store.pending[Pixels.Store.key_of("k", 0, 4, 4)] = true
	drawer._read_back()
	_check(store.settled(), "13 木の外でも待ちが外れる")
	store.pending[Pixels.Store.key_of("k", 0, 4, 4)] = true
	store.receive(PackedByteArray([1, 2, 3]), "k", 0, 4, 4)
	_check(store.settled() and store.count() == 0, "13 大きさ違いの読み戻しでも待ちが外れ、記憶は増えない")
	store.pending[Pixels.Store.key_of("k", 0, 4, 4)] = true
	store.receive(PackedByteArray(), "k", 0, 4, 4)
	_check(store.settled(), "13 空の読み戻しでも待ちが外れる")
	drawer.free()


# 10：Canvas と PreviewCanvas に同じ作品を出し、別の時刻に止める。物の色が時刻で変わる（0〜1 は青、1〜2 は赤）。
func _both() -> void:
	var one: Control = Canvas.new()
	var two: Control = PreviewCanvas.new()
	root.add_child(one)
	root.add_child(two)
	one.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	two.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration": 2.0, "tracks": [_track("a", BLUE, CENTER, [], 0.0, 1.0), _track("b", RED, CENTER, [], 1.0, 2.0)]}
	_check(Cuts.validate(shot).is_empty(), "10 作品の検証")
	one.present(shot)
	one.seek(0.5)
	for i in 15:
		await process_frame
		await RenderingServer.frame_post_draw
	var first: int = one.pixel_resamples()
	two.present(shot)
	two.seek(1.5)
	for i in 15:
		await process_frame
		await RenderingServer.frame_post_draw
	_check(one.pixel_store() != two.pixel_store(), "10 店が別々")
	_check(one.pixel_resamples() == first and two.pixel_resamples() >= 1 and two.pixel_resamples() <= 3,
		"10 片方の読み戻しでもう片方の採時し直しは増えない %d→%d / %d" % [first, one.pixel_resamples(), two.pixel_resamples()])
	var a := _middle(one.pixel_store())
	var b := _middle(two.pixel_store())
	_check(_near(a, Color.BLUE) and _near(b, Color.RED), "10 それぞれが自分の時刻の色を読む %s / %s" % [a.to_html(false), b.to_html(false)])
	one.queue_free()
	two.queue_free()
	await process_frame


# 店の記憶の最初の絵の中心の色。
func _middle(store: Pixels.Store) -> Color:
	for key: Variant in store.memory:
		var image: Image = store.memory[key].image
		return image.get_pixel(image.get_width() / 2, image.get_height() / 2)
	return Color(0, 0, 0, 0)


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
