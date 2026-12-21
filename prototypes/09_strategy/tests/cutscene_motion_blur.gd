# モーションブラー（AviUtl2）を確かめる。少し前の時刻の物を重ねて、動いた跡をぼかす。
# 採時で重ねる絵と濃さ、再生用と編集下見の Canvas の両方の実際の画素を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

# 100×100 の4色の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640。
const RED := Color(0.8, 0.2, 0.2)
const GREEN := Color(0.2, 0.8, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const WHITE := Color(0.9, 0.9, 0.9)
const TL := Vector2(935, 565)
const TR := Vector2(985, 565)
const FAR := Vector2(1300, 900)
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://motion-blur-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 50, 50), RED)
	image.fill_rect(Rect2i(50, 0, 50, 50), GREEN)
	image.fill_rect(Rect2i(0, 50, 50, 50), BLUE)
	image.fill_rect(Rect2i(50, 50, 50, 50), WHITE)
	image.save_png(folder.path_join("quarters.png"))
	_samples()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show(_shot([]))
		background = (await _read([FAR]))[0]
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _picture(id := "picture", layer := 1, start := 0.0, end := 2.0, x := 960.0) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": start, "end": end,
		"source": folder.path_join("quarters.png"), "properties": {"x": x, "y": 590.0, "scale": 1.0}}


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _with(effects: Array) -> Dictionary:
	var picture := _picture()
	picture.attached_effects = effects
	return picture


func _shot(extra: Array, pictures: Array = []) -> Dictionary:
	var tracks: Array = pictures.duplicate() if not pictures.is_empty() else [_picture()]
	tracks.append_array(extra)
	tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	return {"duration": 2.0, "layer_order": "free", "tracks": tracks}


func _frames(shot: Dictionary, at: float) -> Array:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	return Cuts.sample(shot, at, false).portraits


func _about(got: Variant, expected: float, label: String, tolerance := 0.01) -> void:
	_check((got is float or got is int) and absf(float(got) - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


# 1 秒で 600 画素（1 コマ 10 画素）右へ動く絵。0.5 秒で x=960（絵は 910〜1010）。
func _moving(effects: Array) -> Dictionary:
	var picture := _with(effects)
	picture.keys = {"x": [[0.0, 660.0], [1.0, 1260.0]]}
	return picture


func _blurred(shot: Dictionary, at: float) -> Array:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	return Cuts.sample(shot, at, true).portraits.filter(func(entry: Dictionary) -> bool: return not entry.has("trail_key"))


func _samples() -> void:
	var blur := _effect("モーションブラー", {"filter_15_01": 4.0, "filter_15_02": 4.0})
	var frames := _blurred(_shot([], [_moving([blur])]), 0.5)
	var ghosts: Array = frames[0].get("trails", [])
	_check(ghosts.size() == 4, "分解能の数だけ重ねる：%d" % ghosts.size())
	if ghosts.size() == 4:
		_about(ghosts[0].pose.x, 960.0 - 40.0, "一番古い絵は間隔のコマ数だけ前", 0.01)
		_about(ghosts[3].pose.x, 960.0 - 10.0, "一番新しい重ねた絵", 0.01)
		_about(ghosts[0].trail_fade, 1.0, "一番古い絵は濃さ 1")
		_about(ghosts[3].trail_fade, 0.25, "四番目は 1/4")
	_about(frames[0].pose.opacity, 0.2, "今の絵は 1/5 の濃さ")
	# 残像：今の絵はそのまま、古い絵ほど薄い。
	var trail := _effect("モーションブラー", {"filter_15_01": 4.0, "filter_15_02": 4.0}, {"残像": true})
	frames = _blurred(_shot([], [_moving([trail])]), 0.5)
	ghosts = frames[0].get("trails", [])
	_about(frames[0].pose.opacity, 1.0, "残像では今の絵はそのまま")
	if ghosts.size() == 4:
		_check(ghosts[0].trail_fade < ghosts[3].trail_fade, "残像は古いほど薄い")
	# 無効なら重ねない。
	var off := blur.duplicate(true)
	off.enabled = false
	frames = _blurred(_shot([], [_moving([off])]), 0.5)
	_check(not frames[0].has("trails"), "無効なら重ねない")


func _pixels(label: String) -> void:
	var blur := _effect("モーションブラー", {"filter_15_01": 4.0, "filter_15_02": 8.0})
	# 止まっている物では、重ねても元の色のまま。
	_show(_shot([], [_with([blur])]))
	var got: Array = await _read([TL, TR])
	_check(_near(got[0], RED, 6) and _near(got[1], GREEN, 6), "%s：止まっている物は元の色 %s %s" % [label, got[0], got[1]])
	# 動いている物では、進む向きの端が薄く、後ろに跡が残る。絵の真ん中は元の色。
	_show(_shot([], [_moving([blur])]))
	got = await _read([Vector2(1005, 565), Vector2(895, 565), Vector2(915, 565)])
	_check(not _near(got[0], GREEN, 6) and not _near(got[0], background, 6), "%s：進む向きの端は薄い %s" % [label, got[0]])
	_check(not _near(got[1], background, 6), "%s：後ろに跡が残る %s" % [label, got[1]])
	_check(_near(got[2], RED, 8), "%s：真ん中は元の色 %s" % [label, got[2]])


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
