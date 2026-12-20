# スクリプト制御の画素の差分の描画（#2673 段階3b）を、実際の画素で確かめる。
# 物は中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓。Canvas と PreviewCanvas の両方で見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")

const TOLERANCE := 3
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const BLUE := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#0000ffff", "border_color": "#0000ffff", "opacity": 1.0}
const SQUARE := "obj.clearbuffer('obj',100,100,0xff0000); for y = 40, 59 do for x = 40, 59 do obj.putpixel(x,y,0x00ff00,1) end end"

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


func _track(id: String, properties: Dictionary, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": [script]}


func _cases(label: String) -> void:
	var got: Array = []
	# 1：赤い 100×100 の中央 20×20 を緑に。
	_show([_track("w", WINDOW, SQUARE)])
	got = await _read([Vector2(800, 400), Vector2(835, 400), Vector2(792, 392), Vector2(812, 400), Vector2(800, 460)])
	_check(_near(got[0], Color.GREEN) and _near(got[1], Color.RED) and _near(got[2], Color.GREEN) and _near(got[3], Color.RED) and _empty(got[4]),
		"%s 中央が緑・まわりが赤 %s" % [label, got.map(func(c: Color) -> String: return c.to_html(false))])
	# 2：下に青い窓。上の物の中央を置き換えで透明にすると、青が見える。
	var hole := "obj.clearbuffer('obj',100,100,0xff0000); for y = 40, 59 do for x = 40, 59 do obj.putpixel(x,y,0,0) end end"
	_show([_track("blue", BLUE, ""), _track("w", WINDOW, hole)])
	got = await _read([Vector2(800, 400), Vector2(835, 400), Vector2(900, 400)])
	_check(_near(got[0], Color.BLUE) and _near(got[1], Color.RED) and _near(got[2], Color.BLUE),
		"%s 穴が開いて下の青が見える %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 3：途中の差分が、そのときの draw の絵になる。
	var two := "obj.clearbuffer('obj',100,100,0xff0000); for y = 40, 59 do for x = 40, 59 do obj.putpixel(x,y,0x00ff00,1) end end; obj.draw(0,-150); "\
		+ "for y = 40, 59 do for x = 40, 59 do obj.putpixel(x,y,0x0000ff,1) end end; obj.draw(0,150)"
	_show([_track("w", WINDOW, two)])
	got = await _read([Vector2(800, 250), Vector2(800, 550), Vector2(835, 250), Vector2(835, 550), Vector2(800, 400)])
	_check(_near(got[0], Color.GREEN) and _near(got[1], Color.BLUE) and _near(got[2], Color.RED) and _near(got[3], Color.RED) and _empty(got[4]),
		"%s 上の写しが緑・下の写しが青 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 4：draw が無い文でも、最後の自動の描画で見える（1 と同じ文で確かめ済みなので、一部だけ書く文も）。
	_show([_track("w", WINDOW, "obj.clearbuffer('obj',100,100,0x0000ff); obj.putpixel(10,10,0xffff00,1)")])
	got = await _read([Vector2(760, 360), Vector2(800, 400), Vector2(761, 361)])
	_check(_near(got[0], Color.YELLOW) and _near(got[1], Color.BLUE) and _near(got[2], Color.BLUE),
		"%s draw 無しでも書き換えが見える %s" % [label, got[0].to_html(false)])
	# 4b：半透明の書き込み（通常の合成）も計算どおり。
	_show([_track("w", WINDOW, "obj.clearbuffer('obj',100,100,0xff0000); obj.pixeloption('blend',0); obj.putpixel(50,50,0x0000ff,0.5)")])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], Color(0.5, 0.0, 0.5), 5),
		"%s 半透明の書き込み %s" % [label, got[0].to_html(false)])
	# 5：10コマ進めても数が増えない。物を消すと 0 に戻る。
	_show([])
	await _read([Vector2(10, 10)])
	var base_surfaces := _surfaces()
	var base_textures := Render.pixel_texture_count()
	_show([_track("w", WINDOW, two)])
	await _read([Vector2(10, 10)])
	var first_surfaces := _surfaces()
	var first_textures := Render.pixel_texture_count()
	_check(first_textures == 4 and first_surfaces > base_surfaces, "%s 差分・印の ImageTexture が作られる %d / 子画面 %d→%d" % [label, first_textures, base_surfaces, first_surfaces])
	for i in 10:
		canvas.seek(0.5 + 0.05 * (i + 1))
		await process_frame
	_check(_surfaces() == first_surfaces and Render.pixel_texture_count() == first_textures,
		"%s 10コマ進めても増えない 子画面 %d/%d 絵 %d/%d" % [label, _surfaces(), first_surfaces, Render.pixel_texture_count(), first_textures])
	_show([])
	await _read([Vector2(10, 10)])
	_check(_surfaces() == base_surfaces and Render.pixel_texture_count() == base_textures,
		"%s 物を消すと戻る 子画面 %d/%d 絵 %d/%d" % [label, _surfaces(), base_surfaces, Render.pixel_texture_count(), base_textures])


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
