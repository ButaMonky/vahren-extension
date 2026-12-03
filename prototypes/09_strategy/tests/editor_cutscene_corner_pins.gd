# 戦略イベントの立ち絵を実際に描き、四隅・絵の対応・重ね順・巻き戻しを確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const Loader := preload("res://scripts/data_loader.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const FRAME := Vector2(1920, 1080)
const ANCHOR := Vector2(720, 320)
const CAMERA := Vector2(920, 515)
const ZOOM := 1.07
const SCALE := 13.0
const ROTATION := 12.0
const OPACITY := 0.65
const BACKDROP := Color("#10171f")
const BASE_RED := Color("#eb4757")
const CHANGED_BLUE := Color("#3d8dff")
const GROUND_GREEN := Color("#4cd8b1")

var passed := 0
var failed := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_folder = "user://cutscene-pin-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_folder)
	var source := _folder.path_join("banner.json")
	var written := _write_rig(source)
	_check(written and not Rig.load_file(source).is_empty(), "四隅を指定した独自の立ち絵を保存し再読込")
	if not written:
		_finish()
		return
	var editor := MapEditor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = _event_shot(source)
	root.add_child(editor)
	await process_frame
	editor._open_events()
	var event_editor: Control = editor.get_child(editor.get_child_count() - 1)
	var workbench = event_editor._shot
	var canvas: Control = workbench._canvas
	await process_frame

	# 素材座標の同じ点を、カメラと立ち絵に設定した位置・回転・倍率で画面に置く。
	var points := PackedVector2Array([Vector2(26, 5), Vector2(42, 6), Vector2(8, 18), Vector2(5, 5)])
	_seek_mouse(workbench, 0)
	var initial := _pixels(await _rendered_frame(), canvas, points)
	_check(_close(initial[0], BACKDROP.lerp(BASE_RED, OPACITY)) and _close(initial[1], BACKDROP),
		"はじめの形と絵が、設定した位置・回転・倍率・不透明度で描かれる")
	_check(initial[3].r > 0.60 and initial[3].g > initial[3].b + 0.15,
		"変形する絵の手前に固定の絵を重ねる")
	_seek_mouse(workbench, 0.5)
	var eased := _pixels(await _rendered_frame(), canvas, PackedVector2Array([Vector2(38, 6)]))
	_check(_close(eased[0], BACKDROP), "加速するキーの中間では、まだ伸びていない場所が透ける")
	_seek_mouse(workbench, 1.0)
	var changed_frame := await _rendered_frame()
	var changed := _pixels(changed_frame, canvas, points)
	_check(_close(changed[1], BACKDROP.lerp(CHANGED_BLUE, OPACITY)),
		"動いた角まで、差し替えた絵の右上が伸びる")
	_check(_close(changed[2], BACKDROP.lerp(GROUND_GREEN, OPACITY)) and _close(changed[2], initial[2])
		and _close(changed[3], initial[3]), "動かしていない角側の絵と手前の固定の絵を保つ")
	var capture := OS.get_environment("VAHREN_PIN_CUTSCENE_CAPTURE")
	if not capture.is_empty():
		changed_frame.save_png(capture)
	_seek_mouse(workbench, 0.0)
	var rewind := _pixels(await _rendered_frame(), canvas, points)
	_check(workbench.time < 0.01 and rewind == initial, "タイムラインを戻すと形・表情・色が同じ時点に戻る")
	editor.free()
	await process_frame
	_finish()


# 立ち絵、表情、固定の重ね絵を小さい自作の絵で作る。
func _write_rig(path: String) -> bool:
	var base := Image.create_empty(32, 24, false, Image.FORMAT_RGBA8)
	base.fill(Color("#7391cf"))
	base.fill_rect(Rect2i(16, 0, 16, 12), BASE_RED)
	base.fill_rect(Rect2i(0, 12, 16, 12), GROUND_GREEN)
	var changed := base.duplicate() as Image
	changed.fill_rect(Rect2i(16, 0, 16, 12), CHANGED_BLUE)
	var mark := Image.create_empty(6, 6, false, Image.FORMAT_RGBA8)
	mark.fill(Color("#fad358"))
	if base.save_png(_folder.path_join("banner.png")) != OK \
		or changed.save_png(_folder.path_join("banner_alert.png")) != OK \
		or mark.save_png(_folder.path_join("mark.png")) != OK:
		return false
	return Rig.save_file(path, {
		"format": Rig.FORMAT, "version": Rig.VERSION, "name": "四隅を留めた旗",
		"bones": [{"id": "root"}, {"id": "corner", "parent": "root"}],
		"parts": [
			{"id": "banner", "bone": "root", "image": "banner.png", "order_near": 1,
				"corner_bones": ["", "corner", "", ""]},
			{"id": "mark", "bone": "root", "image": "mark.png", "order_near": 2, "x": 2, "y": 2},
		],
		"expressions": {"青へ変える": {"banner": "banner_alert.png"}},
		"clips": {"unfurl": {"duration": 1.0, "tracks": {"corner": {"x": [[0, 0, "in"], [1, 24]]}}}},
	}) == OK


# 保存する戦略イベントと同じ形式の台本に、立ち絵とカメラの設定を入れる。
func _event_shot(source: String) -> Dictionary:
	return {"duration": 1.5, "tracks": [
		{"id": "旗", "kind": "portrait", "source": source, "start": 0, "end": 1.5,
			"properties": {"x": ANCHOR.x, "y": ANCHOR.y, "scale": SCALE, "rotation": ROTATION,
				"clip": "unfurl", "opacity": OPACITY},
			"keys": {"expression": [[0.0, ""], [0.75, "青へ変える"]]}},
		{"id": "視点", "kind": "camera", "start": 0, "end": 1.5,
			"properties": {"x": CAMERA.x, "y": CAMERA.y, "zoom": ZOOM}},
	]}


# 再生位置へ行くときは、タイムラインが処理するマウス入力を渡す。
func _seek_mouse(workbench, at: float) -> void:
	var timeline = workbench._timeline
	var origin: Transform2D = timeline.get_global_transform_with_canvas()
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = origin * Vector2(timeline.pixel(workbench.time + 0.001), 10)
	event.global_position = event.position
	root.push_input(event, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = origin * Vector2(timeline.pixel(at + 0.001), 10)
	motion.global_position = motion.position
	motion.relative = motion.position - event.position
	root.push_input(motion, true)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	release.position = motion.position
	release.global_position = release.position
	root.push_input(release, true)


# 表示領域に合わせて縮小した後の画像から、選んだ素材座標の色を採る。
func _pixels(frame: Image, canvas: Control, points: PackedVector2Array) -> PackedColorArray:
	var fitted := minf(canvas.size.x / FRAME.x, canvas.size.y / FRAME.y)
	var view_offset := (canvas.size - FRAME * fitted) * 0.5
	var transform := canvas.get_global_transform_with_canvas()
	var colors := PackedColorArray()
	for p: Vector2 in points:
		var projected := FRAME * 0.5 + (ANCHOR + p.rotated(deg_to_rad(ROTATION)) * SCALE - CAMERA) * ZOOM
		var pixel := Vector2i(transform * (view_offset + projected * fitted))
		colors.append(frame.get_pixelv(pixel))
	return colors


func _rendered_frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _close(actual: Color, expected: Color) -> bool:
	return absf(actual.r - expected.r) < 0.08 and absf(actual.g - expected.g) < 0.08 \
		and absf(actual.b - expected.b) < 0.08


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)


func _finish() -> void:
	for name: String in DirAccess.get_files_at(_folder):
		DirAccess.remove_absolute(_folder.path_join(name))
	DirAccess.remove_absolute(_folder)
	print("戦略イベントの四隅変形：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
