# レイヤーに置いたフィルタ効果（AviUtl2 の「フィルタ効果を追加」で空白に置く帯）を確かめる。
# 説明書のとおり、上の段で今出ている直前のメディアオブジェクトに掛かる。
# 採時のフィルタの並び・物の値と、再生用と編集下見の Canvas の両方の実際の画素を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Alpha := preload("res://scripts/strategy/cutscene_object_alpha_effects.gd")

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
	folder = "user://layer-effect-bands-%s" % Time.get_ticks_usec()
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


func _band(title: String, layer: int, properties := {}, options := {}, start := 0.0, end := 2.0, id := "") -> Dictionary:
	var band := {"id": id if not id.is_empty() else "band_%d" % layer, "kind": Filters.EFFECT, "layer": layer,
		"start": start, "end": end}
	Filters.initialize(band, title)
	band.properties.merge(properties, true)
	band.filter_options.merge(options, true)
	return band


func _shot(extra: Array, pictures: Array = []) -> Dictionary:
	var tracks: Array = pictures.duplicate() if not pictures.is_empty() else [_picture()]
	tracks.append_array(extra)
	tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	return {"duration": 2.0, "tracks": tracks}


func _frames(shot: Dictionary, at: float) -> Array:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	return Cuts.sample(shot, at, false).portraits


func _names(entry: Dictionary) -> Array:
	var listed: Variant = entry.pose.get("object_effects")
	var names := []
	if listed is Array:
		for item: Dictionary in listed:
			names.append(item.filter_name)
	return names


func _about(got: Variant, expected: float, label: String, tolerance := 0.01) -> void:
	_check((got is float or got is int) and absf(float(got) - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


func _samples() -> void:
	# 下の段の色調補正は、上の段の絵に掛かる。
	var frames := _frames(_shot([_band("単色化", 2)]), 0.5)
	_check(_names(frames[0]) == ["単色化"], "下の段の効果が上の絵に掛かる：%s" % [_names(frames[0])])
	# 効果の帯が出ていない時刻では掛からない。
	frames = _frames(_shot([_band("単色化", 2, {}, {}, 1.0, 2.0)]), 0.5)
	_check(_names(frames[0]).is_empty(), "効果の帯が出る前は掛からない：%s" % [_names(frames[0])])
	frames = _frames(_shot([_band("単色化", 2, {}, {}, 1.0, 2.0)]), 1.5)
	_check(_names(frames[0]) == ["単色化"], "効果の帯が出ている間は掛かる")
	# 上に物が無い効果の帯は何にも掛からない（下の段の物にも掛けない）。
	frames = _frames(_shot([_band("単色化", 1)], [_picture("picture", 2)]), 0.5)
	_check(_names(frames[0]).is_empty(), "効果の帯の下の物には掛からない：%s" % [_names(frames[0])])
	# 上の段で今出ている一番近い物に掛ける（もっと上の物には掛けない）。
	frames = _frames(_shot([_band("単色化", 3)], [_picture("far", 1, 0.0, 2.0, 600.0), _picture("near", 2)]), 0.5)
	for entry: Dictionary in frames:
		var expected := ["単色化"] if entry.track.id == "near" else []
		_check(_names(entry) == expected, "%s の効果：%s" % [entry.track.id, _names(entry)])
	# 一番近い物が今出ていなければ、その上の出ている物に掛ける。
	frames = _frames(_shot([_band("単色化", 3)], [_picture("far", 1, 0.0, 2.0, 600.0), _picture("near", 2, 1.0, 2.0)]), 0.5)
	_check(frames.size() == 1 and _names(frames[0]) == ["単色化"], "出ていない物は飛ばす")
	# 効果の帯が続けば、同じ物に上の段から順に重ねる。物に付いた効果はその前。
	var picture := _picture()
	var own := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(own, "ぼかし")
	picture.attached_effects = [own]
	frames = _frames(_shot([_band("単色化", 2), _band("色調補正", 3)], [picture]), 0.5)
	_check(_names(frames[0]) == ["ぼかし", "単色化", "色調補正"], "物の効果→上の段の効果→下の段の効果：%s" % [_names(frames[0])])
	# 動きの効果も掛かる。座標は物の位置を動かす。
	frames = _frames(_shot([_band("座標", 2, {"effect_86_01": 100.0})]), 0.5)
	_about(frames[0].pose.x, 1060.0, "座標の効果の帯で X が動く")
	# 効果の値はキーで動き、帯の時刻で読む。0〜1 秒で X 0→200。
	var moving := _band("座標", 2, {}, {}, 1.0, 2.0)
	moving.keys = {"effect_86_01": [[0.0, 0.0], [1.0, 200.0]]}
	frames = _frames(_shot([moving]), 1.5)
	_about(frames[0].pose.x, 1060.0, "効果の値は効果の帯の時刻で読む")
	# フェードは効果の帯の時刻と長さで決まる。帯は 1〜2 秒、イン 0.5 秒なので 1.25 秒で半分。
	var shot := _shot([_band("フェード", 2, {"effect_57_01": 0.5, "effect_57_02": 0.0}, {}, 1.0, 2.0)])
	frames = _frames(shot, 1.25)
	var gain := Alpha.factor(frames[0].track, 1.25, frames[0].pose.get("object_effects"))
	_about(gain, 0.5, "フェードは効果の帯の時刻で半分", 0.02)
	# 無効にした効果の帯は掛からない。
	var off := _band("単色化", 2)
	off.enabled = false
	frames = _frames(_shot([off]), 0.5)
	_check(_names(frames[0]).is_empty(), "無効にした効果の帯は掛からない")


func _pixels(label: String) -> void:
	# 単色化（青、輝度を保持しない）を下の段に置くと、上の絵が青一色になる。
	_show(_shot([_band("単色化", 2, {"filter_03_01": 100.0}, {"色": "0000ff", "輝度を保持する": false})]))
	var got: Array = await _read([TL, TR, FAR])
	_check(_near(got[0], Color(0, 0, 1)) and _near(got[1], Color(0, 0, 1)), "%s：単色化の帯で絵が青 %s %s" % [label, got[0], got[1]])
	_check(_near(got[2], background), "%s：単色化の帯は絵の外を変えない %s" % [label, got[2]])
	# 出ていない時刻では元の色のまま。
	_show(_shot([_band("単色化", 2, {"filter_03_01": 100.0}, {"色": "0000ff", "輝度を保持する": false}, 1.0, 2.0)]))
	got = await _read([TL])
	_check(_near(got[0], RED), "%s：単色化の帯が出る前は元の色 %s" % [label, got[0]])
	# フェードの帯：帯は 1〜2 秒、イン 0.5 秒。1.25 秒で半分の濃さ。
	_show(_shot([_band("フェード", 2, {"effect_57_01": 0.5, "effect_57_02": 0.0}, {}, 1.0, 2.0)]), 1.25)
	got = await _read([TL])
	_check(_near(got[0], RED.lerp(background, 0.5), 6), "%s：フェードの帯で半分の濃さ %s" % [label, got[0]])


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
