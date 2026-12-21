# スクリプト制御の effect と画素の関数・multiobject・AviUtl2 の書き方の文の通し（#2673 段階4e）を、実際の画素で確かめる。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る。
# 効果の後の読み戻しは段階3と同じ 1コマ遅れ（止まった場面では落ち着く）なので、数コマ待ってから見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

const TOLERANCE := 4
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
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


func _window(source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": "w", "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}


func _cases(label: String) -> void:
	var red := Color.RED
	var green := Color(0, 1, 0)
	var blue := Color.BLUE
	# 1：途中の効果の後の読み戻し。
	_show([_window("obj.load('figure','四角形',0xffffff,50); obj.effect('単色化','色',0xff0000,'輝度を保持する',0); local c = obj.getpixel(25,25); obj.clearbuffer('obj',50,50,c)")])
	var got: Array = await _read([Vector2(800, 400)])
	_check(_near(got[0], red), "%s 1 途中の効果の後の読み戻しは赤 %s" % [label, got[0].to_html(false)])
	# 2：前置きの効果の後の読み戻し。
	_show([_window("obj.effect('単色化','色',0x0000ff,'輝度を保持する',0); local c = obj.getpixel(obj.w/2, obj.h/2); obj.clearbuffer('obj',50,50,c)")])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], blue), "%s 2 前置きの効果の後の読み戻しは青 %s" % [label, got[0].to_html(false)])
	# 3：書いてから効果。
	_show([_window("obj.clearbuffer('obj',100,100,0xffffff); for y=40,59 do for x=40,59 do obj.putpixel(x,y,0xff0000) end end; obj.effect('単色化','色',0x00ff00,'輝度を保持する',0)")])
	got = await _read([Vector2(800, 400), Vector2(760, 360)])
	_check(_near(got[0], green) and _near(got[1], green), "%s 3 書いた後に効果が掛かって緑 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 4：multiobject。
	_show([_window("obj.multiobject(3, function() obj.load('figure','円',0xffffff,40); obj.effect('単色化','色',({0xff0000,0x00ff00,0x0000ff})[obj.index+1],'輝度を保持する',0); obj.ox=(obj.index-1)*100 end)")])
	got = await _read([Vector2(700, 400), Vector2(800, 400), Vector2(900, 400)])
	_check(_near(got[0], red) and _near(got[1], green) and _near(got[2], blue), "%s 4 multiobject 赤緑青 %s %s %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false)])
	# 5a：時刻で明るさを変える（説明書と同じ形）。0.5 秒で cos(π)*50 = -50 なので暗い。
	_show([_window("i = math.cos(obj.time*math.pi*2)*50; obj.effect('色調補正','明るさ',100+i)")])
	got = await _read([Vector2(800, 400)])
	_check(got[0].r8 < SOLID.r8 - 20 and got[0].g8 < SOLID.g8 - 20 and not _empty(got[0]), "%s 5a 0.5 秒で窓が元より暗い %s" % [label, got[0].to_html(false)])
	# 5b：旧い項目名。窓の右の辺（x=1000）の外 4 画素が赤。
	_show([_window("obj.effect('縁取り','サイズ',8,'color',0xff0000)")])
	got = await _read([Vector2(1004, 400), Vector2(800, 400), Vector2(1020, 400)])
	_check(_near(got[0], red) and _near(got[1], SOLID) and _empty(got[2]), "%s 5b 旧い項目名の縁取り %s %s %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false)])
	# 5c：図形を読んで効果を掛けて円形に並べる。
	_show([_window("obj.load('figure','円',0xffffff,30); obj.effect('単色化','色',0x00ff00,'輝度を保持する',0); for i=0,3 do local a=i*math.pi/2; obj.draw(math.cos(a)*100, math.sin(a)*100) end")])
	got = await _read([Vector2(900, 400), Vector2(800, 500), Vector2(700, 400), Vector2(800, 300), Vector2(800, 400)])
	var ring := true
	for k in 4:
		ring = ring and _near(got[k], green)
	_check(ring and _empty(got[4]), "%s 5c 円形に並んだ緑 %s %s %s %s 中央 %s" % [label, got[0].to_html(false), got[1].to_html(false), got[2].to_html(false), got[3].to_html(false), got[4].to_html(false)])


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
