# フィルタオブジェクト（AviUtl2 の「フィルタオブジェクトを追加」で置く帯）を確かめる。
# 説明書のとおり、それより上の段で描いた絵全体（現在の描画バッファ）に掛かり、下の段の物には掛からない。
# 採時の分け方と、再生用と編集下見の Canvas の両方の実際の画素を見る。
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
const LEFT := Vector2(575, 565)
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
	folder = "user://filter-objects-render-%s" % Time.get_ticks_usec()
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
	var band := {"id": id if not id.is_empty() else "filter_%d" % layer, "kind": Filters.IMAGE, "layer": layer,
		"start": start, "end": end}
	Filters.initialize(band, title)
	band.properties.merge(properties, true)
	band.filter_options.merge(options, true)
	return band


func _shot(extra: Array, pictures: Array = []) -> Dictionary:
	var tracks: Array = pictures.duplicate() if not pictures.is_empty() else [_picture()]
	tracks.append_array(extra)
	tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	return {"duration": 2.0, "layer_order": "free", "tracks": tracks}


func _about(got: Variant, expected: float, label: String, tolerance := 0.01) -> void:
	_check((got is float or got is int) and absf(float(got) - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


func _sample(shot: Dictionary, at: float) -> Dictionary:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	return Cuts.sample(shot, at, false)


func _ids(shot: Dictionary) -> Array:
	var ids := []
	for track: Dictionary in shot.tracks:
		ids.append(track.id)
	return ids


func _samples() -> void:
	# 上の段の絵は、フィルタオブジェクトの子画面の中で描き、その絵全体に効果を掛ける。
	var result := _sample(_shot([_band("単色化", 2)]), 0.5)
	_check(result.portraits.is_empty(), "上の段の絵は外では描かない：%d" % result.portraits.size())
	_check(result.compositions.size() == 1 and result.compositions[0].id == "filter_2", "子画面が1つ")
	var entry: Dictionary = result.compositions[0] if not result.compositions.is_empty() else {}
	_check(_ids(entry.get("shot", {"tracks": []})) == ["picture"], "子画面に上の段の絵が入る：%s" % [_ids(entry.get("shot", {"tracks": []}))])
	var names := []
	for item: Dictionary in entry.get("filters", []):
		names.append(item.filter_name)
	_check(names == ["単色化"], "子画面に掛ける効果：%s" % [names])
	_check(not result.order.is_empty() and result.order[0].kind == Cuts.COMPOSITION, "子画面を一番先（奥）に描く")
	_check(entry.get("placement") == Transform2D.IDENTITY and float(entry.get("opacity", 0.0)) == 1.0, "子画面は舞台にそのまま重ねる")
	# 下の段の物は外で描き、効果は掛からない。
	result = _sample(_shot([_band("単色化", 2)], [_picture("upper", 1), _picture("lower", 3, 0.0, 2.0, 600.0)]), 0.5)
	_check(result.portraits.size() == 1 and result.portraits[0].id == "lower", "下の段の絵は外で描く")
	_check(result.order.size() == 2 and result.order[1].id == "lower", "下の段の絵は子画面の後（手前）に描く：%s" % [result.order])
	# 出ていない時刻・無効・対応していない効果では分けない。
	result = _sample(_shot([_band("単色化", 2, {}, {}, 1.0, 2.0)]), 0.5)
	_check(result.compositions.is_empty() and result.portraits.size() == 1, "フィルタオブジェクトが出る前は分けない")
	result = _sample(_shot([_band("単色化", 2, {}, {}, 1.0, 2.0)]), 1.5)
	_check(result.compositions.size() == 1, "出ている間は分ける")
	var off := _band("単色化", 2)
	off.enabled = false
	result = _sample(_shot([off]), 0.5)
	_check(result.compositions.is_empty() and result.portraits.size() == 1, "無効にしたフィルタオブジェクトは掛からない")
	# 音と選択画面は子画面に入れない（鳴り直さないように）。カメラは両方に入れる。
	var sound := {"id": "sound", "kind": "audio", "layer": 1, "start": 0.0, "end": 2.0, "source": "res://missing.ogg"}
	var camera := {"id": "camera", "kind": "camera", "layer": 1, "start": 0.0, "end": 2.0, "properties": {}}
	var split: Dictionary = Cuts._filter_object_split(_shot([_band("単色化", 3), sound, camera], [_picture("picture", 2)]), 0.5, 2.0, {})
	_check(_ids(split.compositions[0].shot) == ["camera", "picture"], "子画面の中：%s" % [_ids(split.compositions[0].shot)])
	_check(_ids(split.outer) == ["sound", "camera"], "外：%s" % [_ids(split.outer)])
	# 2つあれば、下の段のものが上のもの（とその上の絵）全体に掛かる。上のものは子画面の中でさらに分ける。
	result = _sample(_shot([_band("単色化", 2), _band("色調補正", 4)], [_picture("top", 1), _picture("middle", 3)]), 0.5)
	_check(result.compositions.size() == 1 and result.compositions[0].id == "filter_4", "一番下のフィルタオブジェクトで分ける")
	var inner: Dictionary = result.compositions[0].shot if not result.compositions.is_empty() else {"tracks": []}
	_check(_ids(inner) == ["top", "filter_2", "middle"], "子画面の中：%s" % [_ids(inner)])
	var nested := Cuts.sample(inner, 0.5, false)
	_check(nested.compositions.size() == 1 and nested.compositions[0].id == "filter_2" and nested.portraits.size() == 1
		and nested.portraits[0].id == "middle", "子画面の中でも上のフィルタオブジェクトで分ける")
	# 効果の値はキーで動き、フィルタオブジェクトの帯の時刻で読む。帯は 1〜2 秒、0〜1 秒で強さ 0→100。
	var moving := _band("単色化", 2, {}, {}, 1.0, 2.0)
	moving.keys = {"filter_03_01": [[0.0, 0.0], [1.0, 100.0]]}
	result = _sample(_shot([moving]), 1.5)
	var item: Dictionary = result.compositions[0].filters[0] if not result.compositions.is_empty() else {}
	_about(item.get("properties", {}).get("filter_03_01"), 50.0, "効果の値は帯の時刻で読む")
	_about(item.get("at"), 0.5, "効果の経過秒は帯の時刻")
	# 段の順を持たない古い作品では分けない（今までどおり）。
	var legacy := _shot([_band("単色化", 2)])
	legacy.erase("layer_order")
	result = Cuts.sample(legacy, 0.5, false)
	_check(result.compositions.is_empty(), "段の順を持たない作品では分けない")


func _pixels(label: String) -> void:
	var blue := {"filter_03_01": 100.0}
	var blue_options := {"色": "0000ff", "輝度を保持する": false}
	# 単色化（青、輝度を保持しない）を下の段に置くと、上の絵全体が青一色になる。絵の外は変えない。
	_show(_shot([_band("単色化", 2, blue, blue_options)]))
	var got: Array = await _read([TL, TR, FAR])
	_check(_near(got[0], Color(0, 0, 1)) and _near(got[1], Color(0, 0, 1)), "%s：フィルタオブジェクトで絵が青 %s %s" % [label, got[0], got[1]])
	_check(_near(got[2], background), "%s：絵の外は変えない %s" % [label, got[2]])
	# 下の段の絵には掛からない。
	_show(_shot([_band("単色化", 2, blue, blue_options)], [_picture("upper", 1), _picture("lower", 3, 0.0, 2.0, 600.0)]))
	got = await _read([TL, LEFT])
	_check(_near(got[0], Color(0, 0, 1)), "%s：上の段の絵は青 %s" % [label, got[0]])
	_check(_near(got[1], RED), "%s：下の段の絵は元の色 %s" % [label, got[1]])
	# 出ていない時刻では元の色のまま。
	_show(_shot([_band("単色化", 2, blue, blue_options, 1.0, 2.0)]))
	got = await _read([TL])
	_check(_near(got[0], RED), "%s：フィルタオブジェクトが出る前は元の色 %s" % [label, got[0]])
	# 2つ重ねる：上の段（2）で青、下の段（4）で赤。上の絵も真ん中の絵も赤になる。
	var red_options := {"色": "ff0000", "輝度を保持する": false}
	_show(_shot([_band("単色化", 2, blue, blue_options), _band("単色化", 4, blue, red_options)],
		[_picture("top", 1), _picture("middle", 3, 0.0, 2.0, 600.0)]))
	got = await _read([TL, LEFT, FAR])
	_check(_near(got[0], Color(1, 0, 0)) and _near(got[1], Color(1, 0, 0)), "%s：2つ重ねると全体が赤 %s %s" % [label, got[0], got[1]])
	_check(_near(got[2], background), "%s：2つ重ねても絵の外は変えない %s" % [label, got[2]])
	# 消すと子画面と効果を外し、元の色に戻る。
	_show(_shot([]))
	got = await _read([TL])
	_check(_near(got[0], RED), "%s：外すと元の色 %s" % [label, got[0]])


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
