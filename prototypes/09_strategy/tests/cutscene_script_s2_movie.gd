# スクリプト制御の動画（#2673 段階2j）を確かめる。作品のフォルダの中のコマ送り素材（JSON）だけを動画として読む。
# 画面なし：movie.info・movie.frame・movie の戻り値、mp4・外の場所の断り。画素：秒に合うコマの色。
# 試験で使う画像・素材は、試験の中で一時フォルダに作る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TOLERANCE := 3
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const COLORS := [Color("#ff0000"), Color("#00ff00"), Color("#0000ff")]

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK
var folder := ""
var absolute := ""
var made: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://script-movie-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	absolute = ProjectSettings.globalize_path(folder)
	# 3コマ・横一列のシート（1コマ 20×10、赤・緑・青）。
	var sheet := Image.create_empty(60, 10, false, Image.FORMAT_RGBA8)
	for i in 3:
		sheet.fill_rect(Rect2i(i * 20, 0, 20, 10), COLORS[i])
	_save(sheet, "sheet.png")
	# 連番（1コマ 8×6、同じ色）。
	for i in 3:
		var one := Image.create_empty(8, 6, false, Image.FORMAT_RGBA8)
		one.fill(COLORS[i])
		_save(one, "f%d.png" % i)
	_text("sheet.json", JSON.stringify(_clip(["sheet.png"], 3, 10.0)))
	_text("seq.json", JSON.stringify(_clip(["f0.png", "f1.png", "f2.png"], 3, 10.0)))
	_text("outside.json", JSON.stringify(_clip(["../x.png"], 1, 10.0)))
	_text("broken.json", "{ not json")
	_text("fake.mp4", "x")
	Image.create_empty(30, 20, false, Image.FORMAT_RGBA8).save_png(absolute.path_join("x.png"))
	made.append("x.png")
	var old_root := Assets.root
	Assets.root = absolute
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
	Assets.root = old_root
	Assets.clear()
	for name: String in made:
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	_finish()


func _clip(sources: Array, frames: int, fps: float) -> Dictionary:
	var images: Array = []
	for source: String in sources:
		images.append({"source": source})
	return {"id": "c", "name": "c", "world": "w", "frames": frames, "fps": fps, "images": images}


func _save(image: Image, name: String) -> void:
	image.save_png(absolute.path_join(name))
	made.append(name)


func _text(name: String, text: String) -> void:
	var file := FileAccess.open(absolute.path_join(name), FileAccess.WRITE)
	file.store_string(text)
	file.close()
	made.append(name)


func _pure() -> void:
	# 1：戻り値。3コマ・10 コマ/秒。
	for name: String in ["sheet.json", "seq.json"]:
		var r := _lua("local a, b, c = obj.load('movie.info','%s'); obj.ox = a; obj.oy = b; obj.oz = c" % name)
		_check(r.problem == "" and r.ox == 3.0 and r.oy == 10.0 and r.oz == 1.0, "movie.info が 3, 10, 1: %s %s" % [name, r])
		r = _lua("obj.ox = obj.load('movie.frame','%s')" % name)
		_check(r.problem == "" and r.ox == 3.0, "movie.frame が 3: %s %s" % [name, r])
		r = _lua("obj.ox = obj.load('movie','%s'); obj.oy = obj.w; obj.oz = obj.h" % name)
		_check(r.problem == "" and absf(r.ox - 0.3) < 0.0001, "movie が 0.3: %s %s" % [name, r])
	var r := _lua("obj.load('movie','sheet.json'); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.ox == 20.0 and r.oy == 10.0, "シートの1コマの大きさ %s" % [r])
	r = _lua("obj.load('movie','seq.json'); obj.ox = obj.w; obj.oy = obj.h")
	_check(r.ox == 8.0 and r.oy == 6.0, "連番の1コマの大きさ %s" % [r])
	r = _lua("obj.ox = obj.load('movie.info','sheet.json'); obj.oy = obj.w; obj.oz = obj.h")
	_check(r.oy != 20.0 and r.oz != 10.0, "movie.info は物の大きさを変えない %s" % [r])
	# 種類を省いた .json は movie と推す。
	r = _lua("obj.ox = obj.load('sheet.json')")
	_check(absf(r.ox - 0.3) < 0.0001, "種類を省いた .json は movie %s" % [r])
	# 3：断る。mp4・外・壊れた・無い・画像の拡張子。
	for name: String in ["fake.mp4", "movie.webm", "../sheet.json", "outside.json", "broken.json", "none.json", "x.png", "/etc/passwd.json", "C:/a.json"]:
		for kind: String in ["movie", "movie.frame", "movie.info"]:
			r = _lua("obj.ox = obj.w; obj.oy = obj.load('%s','%s'); obj.oz = obj.w" % [kind, name])
			_check(r.problem == "" and r.oy == 0.0 and r.ox == r.oz, "%s %s は 0 で物はそのまま %s" % [kind, name, r])
	r = _lua("obj.ox = obj.load('movie')")
	_check(r.problem == "" and r.ox == 0.0, "名前なしは 0 %s" % [r])
	_check(Assets.measure("movie", ["sheet.json"]).size() == 5 and Assets.measure("movie", ["fake.mp4"]) == [0, 0], "measure movie")
	# コマごとの時間（durations_ms）：0.1 + 0.5 + 0.1。
	var timed := _clip(["sheet.png"], 3, 10.0)
	timed["durations_ms"] = [100, 500, 100]
	_text("timed.json", JSON.stringify(timed))
	r = _lua("obj.ox = obj.load('movie','timed.json')")
	_check(absf(r.ox - 0.7) < 0.0001, "durations_ms の合計が総時間 %s" % [r])


func _lua(source: String) -> Dictionary:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {})
	return ScriptControl.run(source, values)


func _track(id: String, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": WINDOW, "attached_effects": [script]}


func _cases(label: String) -> void:
	# 2：画素。秒 0.15 は 2コマ目（緑）。シートも連番も。物の大きさは 20×10 / 8×6 なので中心の近くを見る。
	for name: String in ["sheet.json", "seq.json"]:
		for pair: Array in [[0.05, 0], [0.15, 1], [0.25, 2], [0.35, 0]]:
			_show([_track("w", "obj.load('movie','%s',%s); obj.draw()" % [name, pair[0]])])
			var got: Array = await _read([Vector2(800, 400)])
			_check(_near(got[0], COLORS[pair[1]]), "%s %s 秒 %s の色 %s" % [label, name, pair[0], got[0].to_html(false)])
	# 秒を省くと物の時刻（0.55 秒＝5.5コマ目＝3コマで繰り返して 3番目）。
	_show([_track("w", "obj.load('movie','sheet.json'); obj.draw()")], 0.55)
	var at: Array = await _read([Vector2(800, 400)])
	_check(_near(at[0], COLORS[2]), "%s 秒を省くと物の時刻のコマ %s" % [label, at[0].to_html(false)])
	# movie.frame の番号指定。
	_show([_track("w", "obj.load('movie.frame','sheet.json',1); obj.draw()")])
	at = await _read([Vector2(800, 400)])
	_check(_near(at[0], COLORS[1]), "%s movie.frame の番号 %s" % [label, at[0].to_html(false)])
	# movie.info は絵を変えない（窓の色のまま）。
	_show([_track("w", "obj.load('movie.info','sheet.json'); obj.draw()")])
	at = await _read([Vector2(800, 400)])
	_check(_near(at[0], Color("#e69933")), "%s movie.info は物の絵を変えない %s" % [label, at[0].to_html(false)])
	# 3：mp4・外は物のまま。
	for name: String in ["fake.mp4", "outside.json", "../sheet.json"]:
		_show([_track("w", "obj.load('movie','%s',0.1); obj.draw()" % name)])
		at = await _read([Vector2(800, 400)])
		_check(_near(at[0], Color("#e69933")), "%s %s は物のまま %s" % [label, name, at[0].to_html(false)])


func _show(tracks: Array, at := 0.5) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(at)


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
