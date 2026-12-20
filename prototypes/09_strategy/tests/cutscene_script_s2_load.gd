# スクリプト制御の読み込みの安全の決まり・図形・画像（#2673 段階2e）を確かめる。
# 画面なし：resolve（場所の決まり）・大きさを測る道具・obj.w。画素：load("figure")・load("image")・copybuffer の "image:"。
# 試験で使う画像は、試験の中で一時フォルダに作る（素材はリポジトリに入れない）。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")

const TOLERANCE := 3
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const GREEN := Color("#00ff00")

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK
var folder := ""
var absolute := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://script-load-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	absolute = ProjectSettings.globalize_path(folder)
	DirAccess.make_dir_recursive_absolute(absolute.path_join("sub"))
	Image.create_empty(30, 20, false, Image.FORMAT_RGBA8).save_png(absolute.path_join("x.png"))
	Image.create_empty(30, 20, false, Image.FORMAT_RGBA8).save_png(absolute.path_join("sub/a.png"))
	Image.create_empty(4097, 1, false, Image.FORMAT_RGBA8).save_png(absolute.path_join("wide.png"))
	var green := Image.create_empty(60, 40, false, Image.FORMAT_RGBA8)
	green.fill(GREEN)
	green.save_png(absolute.path_join("green.png"))
	var text := FileAccess.open(absolute.path_join("a.txt"), FileAccess.WRITE)
	text.store_string("x")
	text.close()
	var old_root := Assets.root
	Assets.root = absolute
	_pure()
	_big_file()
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
	Assets.root = old_root
	Assets.clear()
	for name: String in ["x.png", "sub/a.png", "wide.png", "green.png", "a.txt", "big.png"]:
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute.path_join("sub"))
	DirAccess.remove_absolute(absolute)
	_finish()


func _pure() -> void:
	# 1：場所の決まり。
	for name: String in ["a.png", "sub/a.png", "sub/../x.png", "sub\\a.png", absolute.path_join("x.png")]:
		_check(not Assets.resolve(name).is_empty(), "resolve が通す: " + name)
	for name: String in ["../a.png", "/etc/passwd.png", "/tmp/outside.png", "C:/Windows/win.ini", "C:/Windows/a.png", "//server/a.png",
			"\\\\server\\a.png", "a.png:x", "a.txt", "", "res://../a.png", "user://other.png", "a\n.png", "sub/../../a.png"]:
		_check(Assets.resolve(name).is_empty(), "resolve が断る: " + name.replace("\n", "\\n"))
	_check(Assets.resolve("a.PNG") != "", "拡張子の大文字小文字は問わない")
	# 2：大きさを測る。
	var r := _lua("local ok = obj.load('image','x.png'); obj.ox = obj.w; obj.oy = obj.h; obj.rz = ok and 1 or 0")
	_check(r.problem == "" and r.ox == 30.0 and r.oy == 20.0 and r.rz == 1.0, "load image で w=30 h=20 %s" % [r])
	r = _lua("obj.ox = obj.w; obj.load('image','none.png'); obj.oy = obj.w; obj.rz = obj.load('image','none.png') and 1 or 0")
	_check(r.ox == r.oy and r.rz == 0.0, "無いファイルは false で w・h はそのまま")
	r = _lua("obj.rz = obj.load('image','wide.png') and 1 or 0")
	_check(r.rz == 0.0, "4097×1 の画像は false")
	r = _lua("obj.rz = obj.load('image','../x.png') and 1 or 0; obj.ox = obj.copybuffer('obj','image:../x.png') and 1 or 0")
	_check(r.rz == 0.0 and r.ox == 0.0, "外へ上がる名前は false")
	r = _lua("obj.rz = obj.load('image','a.txt') and 1 or 0")
	_check(r.rz == 0.0, "許していない拡張子は false")
	r = _lua("obj.load('figure','円',0xffffff,100); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.ox == 100.0 and r.oy == 100.0, "図形の大きさ")
	r = _lua("obj.rz = obj.load('figure','ぬ',0xffffff,100) and 1 or 0")
	_check(r.rz == 0.0, "知らない図形の名前は false")
	r = _lua("local n = 0; for i = 1, 300 do if obj.load('image','x.png') then n = n + 1 end end; obj.ox = n")
	_check(r.ox == 256.0, "測る道具は 1 回の文で 256 回まで %s" % r.ox)
	# 3：立ち絵の物の最初の大きさ。
	var track := {"id": "p", "kind": "portrait", "source": absolute.path_join("x.png")}
	var pose := {"x": 960.0, "y": 540.0}
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = "obj.ox = obj.w; obj.oy = obj.h"
	track["attached_effects"] = [script]
	Moves.apply("portrait", track, pose, 0.5, 2.0)
	_check(pose.x == 990.0 and pose.y == 560.0, "立ち絵の文の頭の w・h が絵の大きさ %s" % [pose])


# 縦横が上限を超える画像は、ヘッダーだけで断る（中身が壊れていても先に断る）。
func _oversize() -> void:
	var webp := {}
	var x := PackedByteArray()
	x.resize(40)
	x.encode_u32(0, 0x46464952)
	x.encode_u32(8, 0x50424557)
	var vp8x := x.duplicate()
	vp8x.encode_u32(12, 0x58385056)
	vp8x.encode_u16(24, 16382)
	vp8x[26] = 0
	vp8x.encode_u16(27, 16382)
	webp["w_x.webp"] = vp8x
	var vp8l := x.duplicate()
	vp8l.encode_u32(12, 0x4c385056)
	vp8l[20] = 0x2f
	vp8l.encode_u32(21, 16382 | (16382 << 14))
	webp["w_l.webp"] = vp8l
	var vp8 := x.duplicate()
	vp8.encode_u32(12, 0x20385056)
	vp8[23] = 0x9d
	vp8[24] = 0x01
	vp8[25] = 0x2a
	vp8.encode_u16(26, 16383)
	vp8.encode_u16(28, 16383)
	webp["w_8.webp"] = vp8
	var junk := x.duplicate()  # 縦横が読めない webp
	webp["w_bad.webp"] = junk
	webp["w_png.png"] = PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 1, 134, 160, 0, 1, 134, 160, 0, 0])
	var svg := {"s_mm.svg": "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"99999mm\" height=\"99999mm\"></svg>",
		"s_vb.svg": "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 99999 99999\"></svg>",
		"s_px.svg": "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"99999px\" height=\"99999\"></svg>"}
	for name: String in webp:
		_write(name, webp[name])
	for name: String in svg:
		_write(name, (svg[name] as String).to_utf8_buffer())
	for name: String in webp:
		_check(Assets.read_image(name).is_empty() and Assets.image_size(name) == Vector2i.ZERO, "上限超え・測れない画像は断る: " + name)
		DirAccess.remove_absolute(absolute.path_join(name))
	for name: String in svg:
		_check(Assets.read_image(name).is_empty() and Assets.image_size(name) == Vector2i.ZERO, "上限超え・測れない svg は断る: " + name)
		DirAccess.remove_absolute(absolute.path_join(name))
	_check(Assets._webp_size(vp8x) == Vector2i(16383, 16383) and Assets._webp_size(vp8l) == Vector2i(16383, 16383) \
		and Assets._webp_size(vp8) == Vector2i(16383, 16383), "webp のヘッダーの縦横")
	# 警告の件数に上限がある。
	for i in 400:
		Assets._warn("n%d" % i, "x")
	_check(Assets._warned.size() <= Assets.WARN_LIMIT, "警告の記憶に上限")
	# 「.」・空白で終わる部品は断る。
	for name: String in ["a./x.png", "b /x.png", ".. /x.png", "sub/c. /x.png"]:
		_check(Assets.resolve(name).is_empty(), "resolve が断る（末尾の . や空白）: " + name)
	_check(not Assets.resolve("./x.png").is_empty() and not Assets.resolve("sub/../x.png").is_empty(), "resolve は . と .. 自体は通す")


func _write(name: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(absolute.path_join(name), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


# 64 MiB を超えるファイルは読まない。
func _big_file() -> void:
	var file := FileAccess.open(absolute.path_join("big.png"), FileAccess.WRITE)
	file.store_buffer(PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]))
	file.seek(Assets.FILE_LIMIT + 1)
	file.store_8(0)
	file.close()
	_oversize()
	_check(Assets.read_image("big.png").is_empty() and Assets.image_size("big.png") == Vector2i.ZERO, "大きすぎるファイルは断る")


func _lua(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {})
	return ScriptControl.run(source, values)


func _track(id: String, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}


func _cases(label: String) -> void:
	var got: Array = []
	# 4：円。中心は白、角の近くは透明。
	_show([_track("w", "obj.load('figure','円',0xffffff,100); obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(845, 445), Vector2(755, 355), Vector2(800, 330)])
	_check(_near(got[0], Color.WHITE) and _empty(got[1]) and _empty(got[2]) and _empty(got[3]), "%s 白い円 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 四角形の線の幅 10：中心は透明、辺は白。
	_show([_track("w", "obj.load('figure','四角形',0xffffff,100,10); obj.draw()")])
	got = await _read([Vector2(800, 400), Vector2(800 + 45, 400), Vector2(800, 400 - 45), Vector2(800 + 70, 400)])
	_check(_empty(got[0]) and _near(got[1], Color.WHITE) and _near(got[2], Color.WHITE) and _empty(got[3]), "%s 四角形の枠 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 5：画像。load と copybuffer の両方。
	for source: String in ["obj.load('image','green.png'); obj.draw()", "obj.copybuffer('obj','image:green.png'); obj.draw()",
			"obj.load('image','green.png')"]:
		_show([_track("w", source)])
		got = await _read([Vector2(800, 400), Vector2(825, 415), Vector2(840, 400), Vector2(800, 430)])
		_check(_near(got[0], GREEN) and _near(got[1], GREEN) and _empty(got[2]) and _empty(got[3]), "%s 画像の色 %s : %s" % [label, source.substr(0, 20), got[0].to_html(false)])
	# 外の名前は読めず、物はそのまま（窓の色）。
	_show([_track("w", "obj.load('image','../x.png'); obj.draw()")])
	got = await _read([Vector2(800, 400)])
	_check(_near(got[0], Color("#e69933")), "%s 断った画像のときは物のまま" % label)
	# 6：同じ画像を2つの物で読んでも共有の記憶は1つ。present で空。
	Assets.clear()
	_show([_track("w", "obj.load('image','green.png'); obj.draw()"), _track("v", "obj.load('image','green.png'); obj.draw()")])
	await _read([Vector2(800, 400)])
	_check(Assets.cache_count() == 1, "%s 共有の記憶は1つ %d" % [label, Assets.cache_count()])
	_show([])
	_check(Assets.cache_count() == 0, "%s present で 0" % label)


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
