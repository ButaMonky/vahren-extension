# #1563: 舞台（1920×1080）より大きいシーンで、子画面・描画面を使う物が中央の 1920×1080 で切れないこと。
# AviUtl2 ではシーンの枠全体が描画の範囲になる。フィルタオブジェクト（上の段をまとめた子画面）と、
# 合成モードを持つ絵（絵だけの描画面）を、枠の端（舞台の外）に置いて実際の画素を見る。1920×1080 のシーンは今までどおり。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

const RED := Color(0.8, 0.2, 0.2)
const BLUE := Color(0, 0, 1)
const TOLERANCE := 3
# 2560×1440 のシーンの枠は舞台の座標で x -320〜2240、y -180〜1260。
const BIG := {"width": "2560", "height": "1440"}

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://large-scene-surfaces-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _picture(id: String, x: float, y := 590.0, layer := 1, blend := "normal") -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": 0.0, "end": 2.0, "blend": blend,
		"source": folder.path_join("red.png"), "properties": {"x": x, "y": y, "scale": 1.0}}


func _blue(layer: int) -> Dictionary:
	var band := {"id": "filter_%d" % layer, "kind": Filters.IMAGE, "layer": layer, "start": 0.0, "end": 2.0}
	Filters.initialize(band, "単色化")
	band.properties.merge({"filter_03_01": 100.0}, true)
	band.filter_options.merge({"色": "0000ff", "輝度を保持する": false}, true)
	return band


func _shot(tracks: Array, settings := {}) -> Dictionary:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": tracks}
	if not settings.is_empty():
		shot.scene_settings = settings
	return shot


func _pixels(label: String) -> void:
	# フィルタオブジェクト：舞台の右・左・下の外に置いた絵も、中央の絵と同じく青になる。
	var middle := _picture("middle", 960.0, 590.0, 1)
	var right := _picture("right", 2150.0, 590.0, 2)
	var left := _picture("left", -230.0, 590.0, 3)
	var low := _picture("low", 960.0, 1200.0, 4)
	_show(_shot([middle, right, left, low, _blue(5)], BIG))
	var got: Array = await _read([Vector2(960, 590), Vector2(2150, 590), Vector2(-230, 590), Vector2(960, 1200)])
	_check(_near(got[0], BLUE), "%s：大きいシーンで中央の絵が青 %s" % [label, got[0]])
	_check(_near(got[1], BLUE), "%s：舞台の右の外の絵も青（子画面で切れない） %s" % [label, got[1]])
	_check(_near(got[2], BLUE), "%s：舞台の左の外の絵も青 %s" % [label, got[2]])
	_check(_near(got[3], BLUE), "%s：舞台の下の外の絵も青 %s" % [label, got[3]])
	# 子画面の絵の位置がずれない：絵の左上の角のすぐ外は背景、すぐ内は青。
	got = await _read([Vector2(2098, 538), Vector2(2102, 542)])
	_check(not _near(got[0], BLUE) and _near(got[1], BLUE), "%s：子画面の絵の位置が合う %s %s" % [label, got[0], got[1]])
	# 合成モード（加算）の絵は自分の描画面で描く。舞台の外でも切れない。
	_show(_shot([_picture("added", 2150.0, 590.0, 1, "add"), _picture("added_low", 960.0, 1200.0, 2, "add")], BIG))
	got = await _read([Vector2(2150, 590), Vector2(960, 1200), Vector2(2098, 538), Vector2(2102, 542), Vector2(1500, 300)])
	# 加算なので、下地（画面の背景）に赤を足した色になる。
	var added := Color(minf(1.0, RED.r + got[4].r), minf(1.0, RED.g + got[4].g), minf(1.0, RED.b + got[4].b))
	_check(_near(got[0], added), "%s：加算の絵が舞台の右の外でも出る %s" % [label, got[0]])
	_check(_near(got[1], added), "%s：加算の絵が舞台の下の外でも出る %s" % [label, got[1]])
	_check(_near(got[2], got[4]) and _near(got[3], added), "%s：加算の絵の位置が合う %s %s" % [label, got[2], got[3]])
	# 1920×1080 のシーンは今までどおり：中央は青、舞台の外は描かない（画面の外）。
	_show(_shot([_picture("middle", 960.0), _blue(2)]))
	got = await _read([Vector2(960, 590), Vector2(1300, 900)])
	_check(_near(got[0], BLUE), "%s：普通のシーンで絵が青 %s" % [label, got[0]])
	_check(not _near(got[1], BLUE), "%s：普通のシーンで絵の外は変えない %s" % [label, got[1]])
	var view: Transform2D = canvas._stage_view()
	_check(canvas._area() == Rect2(Vector2.ZERO, Vector2(1920, 1080)), "%s：普通のシーンの描画の範囲は舞台 %s" % [label, canvas._area()])
	_check(view.x.x == 1.0 and view.origin == Vector2.ZERO, "%s：普通のシーンの写し方は変わらない %s" % [label, view])
	# 子シーン（2560×1440）を普通の親に半分の大きさで置く：子の舞台の外（枠の中）の絵も切れずに出る。
	# 子の点 p は親の 960 + (p - 960) * 0.5 に写る。子の枠（x -320〜2240）の外の絵は描かない。
	var child := _shot([_picture("inner", 960.0, 590.0, 1), _picture("edge", 2150.0, 590.0, 2),
		_picture("outside", 2420.0, 590.0, 3)], BIG)
	var scene := {"id": "child", "kind": "composition", "layer": 1, "start": 0.0, "end": 2.0, "shot": child,
		"properties": {"x": 960.0, "y": 540.0, "scale": 0.5}}
	_show(_shot([scene]))
	got = await _read([Vector2(960, 565), Vector2(1555, 565), Vector2(1690, 565), Vector2(1500, 300)])
	_check(_near(got[0], RED), "%s：子シーンの中央の絵 %s" % [label, got[0]])
	_check(_near(got[1], RED), "%s：子シーンの舞台の外（枠の中）の絵も出る %s" % [label, got[1]])
	_check(_near(got[2], got[3]), "%s：子シーンの枠の外は描かない %s" % [label, got[2]])
	# 子画面の大きさ（画素）は画面の大きさを超えない（重くしない）。
	_show(_shot([middle, right, _blue(3)], BIG))
	await _read([])
	_check(canvas._area() == Rect2(-320, -180, 2560, 1440), "%s：大きいシーンの描画の範囲は枠 %s" % [label, canvas._area()])
	var size := Vector2(canvas._composition_resolution(1))
	_check(size.x <= 1920.0 and size.y <= 1080.0 and size.x >= 1919.0, "%s：子画面の画素は画面と同じ %s" % [label, size])


func _show(shot: Dictionary, at := 0.5) -> void:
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
		var at := Vector2i((transform * point).round())
		result.append(image.get_pixelv(at) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(at) else Color(-1, -1, -1))
	return result


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _finish() -> void:
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("large scene surfaces: ", passed, " passed, ", failed, " failed")
	quit(int(failed > 0))
