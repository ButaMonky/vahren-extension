# シーンの設定（解像度・背景色）とレイヤー設定（X・Y）が、再生用と編集下見の Canvas の実際の画素に効くかを確かめる。
# 解像度は枠の中心を舞台の中心に置いて画面いっぱいに合わせ、枠の外は下地の色で隠す。
# シーン（演出の参照）の子は、その子の解像度の枠で切り出し、子の背景色を枠の中に塗る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")

const RED := Color(0.8, 0.2, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const GREEN := Color(0.2, 0.7, 0.3)
const YELLOW := Color(0.9, 0.8, 0.1)
const GAME_OUTSIDE := Color("#10171f")
const EDITOR_OUTSIDE := Color("404040")
const TOLERANCE := 6

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://scene-layer-render-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	for pair: Array in [["red.png", RED, 1920, 1080], ["blue.png", BLUE, 200, 200]]:
		var image := Image.create_empty(pair[2], pair[3], false, Image.FORMAT_RGBA8)
		image.fill(pair[1])
		image.save_png(folder.path_join(pair[0]))
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		# 編集画面の下見は、枠の外を灰色の下地で描く。
		canvas.editor_backdrop = script == PreviewCanvas
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _size_and_mask(label, GAME_OUTSIDE if script == Canvas else EDITOR_OUTSIDE)
		await _layer_shift(label)
		await _child_scene(label)
		canvas.queue_free()
		await process_frame
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 半分の解像度は2倍に拡大して画面を埋める。正方形の枠は左右を隠し、背景色は枠の中だけに塗る。
func _size_and_mask(label: String, outside: Color) -> void:
	var red := _picture("r", "red.png", 1, Vector2(960, 540))
	_show({"duration": 2.0, "layer_order": "free", "tracks": [red],
		"scene_settings": {"width": "960", "height": "540"}})
	await _wait()
	_check(is_equal_approx(canvas._stage_view().x.x, 2.0), label + " 半分の解像度は2倍に合わせる")
	var corner := _screen([Vector2(10, 10), Vector2(1910, 1070)])
	_check(_near(corner[0], RED) and _near(corner[1], RED), label + " 枠いっぱいに絵が出る")
	_show({"duration": 2.0, "layer_order": "free", "tracks": [],
		"scene_settings": {"width": "1080", "height": "1080", "background": "#33b34d"}})
	await _wait()
	var empty := _screen([Vector2(960, 540), Vector2(100, 540), Vector2(1820, 540)])
	_check(_near(empty[0], GREEN), label + " 背景色を枠の中に塗る")
	_check(_near(empty[1], outside) and _near(empty[2], outside), label + " 枠の外は下地のまま")
	_show({"duration": 2.0, "layer_order": "free", "tracks": [red],
		"scene_settings": {"width": "1080", "height": "1080", "background": "#33b34d"}})
	await _wait()
	var covered := _screen([Vector2(960, 540), Vector2(100, 540), Vector2(1820, 540)])
	_check(_near(covered[0], RED), label + " 物は背景色の上に描く")
	_check(_near(covered[1], outside) and _near(covered[2], outside), label + " 枠の外の物は隠す")


# レイヤー設定の X・Y の分だけ、その段の物が動く。
func _layer_shift(label: String) -> void:
	var blue := _picture("b", "blue.png", 2, Vector2(960, 540))
	_show({"duration": 2.0, "layer_order": "free", "tracks": [blue], "layer_settings": {"2": {"x": 400.0, "y": -200.0}}})
	await _wait()
	var at := _stage([Vector2(1360, 340), Vector2(960, 540)])
	_check(_near(at[0], BLUE), label + " 段の X・Y だけ動いた所に描く")
	_check(not _near(at[1], BLUE), label + " 元の位置には描かない")


# シーン（演出の参照）の子は、子の解像度の枠で切り出して、子の背景色を塗る。
func _child_scene(label: String) -> void:
	var red := _picture("r", "red.png", 1, Vector2(960, 540))
	var child := {"duration": 2.0, "layer_order": "free", "tracks": [red],
		"scene_settings": {"width": "640", "height": "360", "background": "#e6cc1a"}}
	var empty_child := {"duration": 2.0, "layer_order": "free", "tracks": [],
		"scene_settings": {"width": "640", "height": "360", "background": "#e6cc1a"}}
	for pair: Array in [[empty_child, YELLOW, " 子の背景色"], [child, RED, " 子の物"]]:
		var scene := {"id": "c", "kind": Cuts.COMPOSITION, "layer": 1, "start": 0.0, "end": 2.0, "shot": pair[0],
			"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}}
		_show({"duration": 2.0, "layer_order": "free", "tracks": [scene]})
		await _wait()
		var seen := _stage([Vector2(960, 540), Vector2(960 + 300, 540), Vector2(960 + 400, 540), Vector2(960, 540 + 250)])
		_check(_near(seen[0], pair[1]) and _near(seen[1], pair[1]), label + pair[2] + "は枠の中に出る")
		_check(not _near(seen[2], pair[1]) and not _near(seen[3], pair[1]), label + pair[2] + "は枠の外に出ない")
	# シーンの物の段のレイヤー設定（音量・左右）は、子の音にも掛かる。
	var sound := {"id": "s", "kind": "audio", "layer": 1, "start": 0.0, "end": 2.0, "source": "s.wav",
		"properties": {"volume": 0.8, "pan": -10.0}}
	var heard := {"duration": 2.0, "layer_order": "free", "tracks": [sound]}
	var holder := {"id": "c", "kind": Cuts.COMPOSITION, "layer": 3, "start": 0.0, "end": 2.0, "shot": heard,
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}}
	var document := {"duration": 2.0, "layer_order": "free", "tracks": [holder],
		"layer_settings": {"3": {"volume": 50.0, "pan": 30.0}}}
	var sounds: Array = []
	canvas._sample_frame(document, 0.5, [], sounds, true, false)
	_check(sounds.size() == 1 and is_equal_approx(float(sounds[0].pose.volume), 0.4)
		and is_equal_approx(float(sounds[0].pose.pan), 20.0), label + " シーンの子の音に段の音量・左右")


# 一枚絵の立ち絵は X・Y が絵の中央になる。
func _picture(id: String, file: String, layer: int, at: Vector2) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": 0.0, "end": 2.0,
		"source": folder.path_join(file), "properties": {"x": at.x, "y": at.y, "scale": 1.0}}


func _show(shot: Dictionary) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


var _image: Image


func _wait() -> void:
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	_image = root.get_texture().get_image()


# 画面の座標の画素。
func _screen(points: Array) -> Array:
	var result := []
	for point: Vector2 in points:
		result.append(_image.get_pixelv(Vector2i(point.round())))
	return result


# 舞台の座標の画素。
func _stage(points: Array) -> Array:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(_image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("NG ", label)
