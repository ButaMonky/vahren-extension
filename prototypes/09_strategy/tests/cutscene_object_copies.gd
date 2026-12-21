# 物の写しを並べる効果（円形配置・ランダム配置）、物の砕け散る、座標の拡大縮小・座標の回転(個別オブジェクト)を確かめる。
# AviUtl2 に付いている台本と同じ考え方で、元の物は描かずに写しだけを並べる。
# 採時の物の値と、再生用と編集下見の Canvas の両方の実際の画素を見る。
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
	folder = "user://object-copies-%s" % Time.get_ticks_usec()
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


func _pose(effects: Array) -> Dictionary:
	return _frames(_shot([], [_with(effects)]), 0.5)[0].pose


func _samples() -> void:
	# 座標の拡大縮小(個別オブジェクト)：効果でずらした量を中心から拡大する。
	var pose := _pose([_effect("座標", {"effect_86_01": 100.0}), _effect("座標の拡大縮小(個別オブジェクト)", {"effect_52_01": 200.0})])
	_about(pose.x, 1160.0, "ずらした量を2倍")
	_about(pose.y, 590.0, "縦はそのまま")
	pose = _pose([_effect("座標の拡大縮小(個別オブジェクト)", {"effect_52_01": 50.0, "effect_52_02": 100.0})])
	_about(pose.x, 1010.0, "中心が離れていれば中心に寄る")
	# 座標の回転(個別オブジェクト)：効果でずらした量を中心から回す。
	pose = _pose([_effect("座標", {"effect_86_01": 100.0}), _effect("座標の回転(個別オブジェクト)", {"effect_53_01": 90.0})])
	_about(pose.x, 960.0, "回したら横のずれが無くなる", 0.01)
	_about(pose.y, 690.0, "回したら下にずれる", 0.01)


func _pixels(label: String) -> void:
	# 円形配置（回転無し、半径 200、数 4）：元の物は描かず、斜め4方向に写しを置く。物の中心は (960, 590)。
	var ring := {"effect_54_02": 200.0, "effect_54_05": 4.0}
	_show(_shot([], [_with([_effect("円形配置", ring, {"回転無し": true})])]))
	var reach := 200.0 * sqrt(0.5)
	var spots := []
	for corner: Vector2 in [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)]:
		spots.append(Vector2(960, 590) + corner * reach + Vector2(-25, -25))
	spots.append(TL)
	var got: Array = await _read(spots)
	for i in 4:
		_check(_near(got[i], RED, 6), "%s：円形配置の写し %d の左上が赤 %s" % [label, i + 1, got[i]])
	_check(_near(got[4], background), "%s：円形配置では元の物を描かない %s" % [label, got[4]])
	# 回転ありでは、写しが円の外を向く（右下の写しは 135 度回り、元の右下の白が左上の側に来る）。
	_show(_shot([], [_with([_effect("円形配置", ring)])]))
	got = await _read([Vector2(960, 590) + Vector2(1, 1) * reach + Vector2(0, -30)])
	_check(_near(got[0], WHITE, 6) or _near(got[0], BLUE, 6) or _near(got[0], GREEN, 6), "%s：回した写し %s" % [label, got[0]])
	# ランダム配置：数 0 なら何も描かない。範囲 0 なら写しは元の場所に重なる。
	_show(_shot([], [_with([_effect("ランダム配置", {"effect_55_01": 0.0})])]))
	got = await _read([TL])
	_check(_near(got[0], background), "%s：数 0 のランダム配置は何も描かない %s" % [label, got[0]])
	_show(_shot([], [_with([_effect("ランダム配置", {"effect_55_01": 3.0, "effect_55_02": 0.0})])]))
	got = await _read([TL, TR])
	_check(_near(got[0], RED) and _near(got[1], GREEN), "%s：範囲 0 の写しは元の場所 %s %s" % [label, got[0], got[1]])
	# 範囲を広げると写しが散らばる（元の場所に重ならないこともある）。数を増やすと絵のある所が増える。
	var grid := []
	for gy in 9:
		for gx in 16:
			grid.append(Vector2(60 + gx * 120, 60 + gy * 120))
	var counts := []
	for count: float in [5.0, 60.0]:
		_show(_shot([], [_with([_effect("ランダム配置", {"effect_55_01": count, "effect_55_02": 1600.0})])]))
		got = await _read(grid)
		counts.append(got.filter(func(c: Color) -> bool: return not _near(c, background)).size())
	_check(counts[1] > counts[0] and counts[0] > 0, "%s：数を増やすと写しが増える %s" % [label, counts])
	# 砕け散る：開始時間より前は元のまま。始まると破片が飛んで落ち、しばらくすると画面から消える。
	_show(_shot([], [_with([_effect("砕け散る", {"effect_74_01": 10.0})])]))
	got = await _read([TL, TR])
	_check(_near(got[0], RED) and _near(got[1], GREEN), "%s：砕け散る前は元のまま %s %s" % [label, got[0], got[1]])
	_show(_shot([], [_with([_effect("砕け散る", {"effect_74_06": 10.0})])]), 0.05)
	got = await _read([TL, Vector2(1300, 900)])
	_check(_near(got[0], RED, 12), "%s：砕け始めは元の場所の近く %s" % [label, got[0]])
	# メッシュ変形：座標が空なら元のまま。格子点を動かすと絵が引き伸ばされ、変形率 0 なら元のまま。
	_show(_shot([], [_with([_effect("メッシュ変形")])]))
	got = await _read([TL, TR, Vector2(935, 615), Vector2(985, 615)])
	_check(_near(got[0], RED, 6) and _near(got[1], GREEN, 6) and _near(got[2], BLUE, 6) and _near(got[3], WHITE, 6),
		"%s：座標が空のメッシュ変形は元のまま %s" % [label, got])
	var corners := {"filter_25_02": 2.0, "filter_25_03": 2.0}
	_show(_shot([], [_with([_effect("メッシュ変形", corners, {"座標": "-50,-50,50,-50,-150,50,150,50"})])]))
	got = await _read([Vector2(885, 635), TL])
	_check(_near(got[0], BLUE, 8), "%s：広げた左下に左下の青 %s" % [label, got[0]])
	_check(_near(got[1], RED, 8), "%s：左上は元の赤 %s" % [label, got[1]])
	corners["filter_25_01"] = 0.0
	_show(_shot([], [_with([_effect("メッシュ変形", corners, {"座標": "-50,-50,50,-50,-150,50,150,50"})])]))
	got = await _read([Vector2(885, 635)])
	_check(_near(got[0], background), "%s：変形率 0 では広げない %s" % [label, got[0]])
	# 立方体(カメラ制御)：手前の面に物の絵全体を貼る（辺の半分 100、手前の面は Z=-100 で少し大きく見える）。
	_show(_shot([], [_with([_effect("立方体(カメラ制御)", {"effect_36_01": 100.0})])]))
	got = await _read([Vector2(880, 520), Vector2(1040, 660), Vector2(960, 760)])
	_check(_near(got[0], RED, 8) and _near(got[1], WHITE, 8), "%s：立方体の手前の面に絵を貼る %s %s" % [label, got[0], got[1]])
	_check(_near(got[2], background), "%s：立方体の外は描かない %s" % [label, got[2]])
	# Y軸回転で横の面も見える（幅が広がる）。物としては回さない。
	var turned := _with([_effect("立方体(カメラ制御)", {"effect_36_01": 100.0})])
	turned.properties.rotation_y = 45.0
	_show(_shot([], [turned]))
	got = await _read([Vector2(830, 590), Vector2(1090, 590)])
	_check(not _near(got[0], background) and not _near(got[1], background), "%s：回した立方体は横の面も見える %s" % [label, got])
	# 球体(カメラ制御)：丸く描く。
	_show(_shot([], [_with([_effect("球体(カメラ制御)", {"effect_37_01": 100.0})])]))
	got = await _read([Vector2(960, 590), Vector2(1045, 590), Vector2(1035, 680), Vector2(1100, 590)])
	_check(not _near(got[0], background) and not _near(got[1], background), "%s：球の中は描く %s" % [label, got])
	_check(_near(got[2], background) and _near(got[3], background), "%s：球の角の外は描かない %s" % [label, got])
	# 簡易変形(カメラ制御)：四隅を 3D の点へ。24 個なら時間経過で前の点から後の点へ動く。
	_show(_shot([], [_with([_effect("簡易変形(カメラ制御)")])]))
	got = await _read([TL, Vector2(880, 520)])
	_check(_near(got[0], RED, 6) and _near(got[1], background), "%s：座標が空なら元のまま %s" % [label, got])
	var grow := "-50,-50,0,50,-50,0,50,50,0,-50,50,0,-100,-100,0,100,-100,0,100,100,0,-100,100,0"
	_show(_shot([], [_with([_effect("簡易変形(カメラ制御)", {"effect_39_01": 100.0}, {"座標": grow})])]))
	got = await _read([Vector2(880, 520), Vector2(1040, 660)])
	_check(_near(got[0], RED, 8) and _near(got[1], WHITE, 8), "%s：時間経過 100 で後の点まで広がる %s" % [label, got])
	_show(_shot([], [_with([_effect("簡易変形(カメラ制御)", {"effect_39_01": 0.0}, {"座標": grow})])]))
	got = await _read([Vector2(880, 520), TL])
	_check(_near(got[0], background) and _near(got[1], RED, 6), "%s：時間経過 0 は前の点のまま %s" % [label, got])
	_show(_shot([], [_with([_effect("簡易変形(カメラ制御)", {}, {"座標": "-50,-50,3000,50,-50,3000,50,50,3000,-50,50,3000"})])]))
	got = await _read([TL, Vector2(955, 585)])
	_check(_near(got[0], background) and _near(got[1], RED, 8), "%s：奥へ下げると小さくなる %s" % [label, got])
	# オブジェクト分割：分けただけなら元のまま。後の座標の拡大縮小(個別オブジェクト)は破片ひとつずつの位置を広げる。
	var split := _effect("オブジェクト分割", {"effect_51_01": 2.0, "effect_51_02": 2.0})
	_show(_shot([], [_with([split])]))
	got = await _read([TL, Vector2(955, 585), Vector2(985, 615)])
	_check(_near(got[0], RED, 6) and _near(got[1], RED, 6) and _near(got[2], WHITE, 6), "%s：分けただけなら元のまま %s" % [label, got])
	_show(_shot([], [_with([split, _effect("座標の拡大縮小(個別オブジェクト)", {"effect_52_01": 200.0})])]))
	got = await _read([Vector2(895, 525), Vector2(1025, 525), Vector2(960, 590), Vector2(1025, 655)])
	_check(_near(got[0], RED, 6) and _near(got[1], GREEN, 6) and _near(got[3], WHITE, 6), "%s：破片が広がる %s" % [label, got])
	_check(_near(got[2], background), "%s：広がった破片の間はすき間 %s" % [label, got[2]])
	# 分割の前の個別オブジェクトの効果は物ひとつに掛かる（今までどおり）。
	var pose := _pose([_effect("座標", {"effect_86_01": 100.0}), _effect("座標の拡大縮小(個別オブジェクト)", {"effect_52_01": 200.0}), split])
	_about(pose.x, 1160.0, "分割の前の個別の効果は物の位置に掛かる")
	# オフスクリーン描画：後の効果は画面の画素で掛かる。左右反転は物ではなく画面の中心（x=960）で折り返す。
	var left := _picture("picture", 1, 0.0, 2.0, 600.0)
	left.attached_effects = [_effect("反転", {}, {"左右反転": true})]
	_show(_shot([], [left]))
	got = await _read([Vector2(575, 565), Vector2(1345, 565)])
	_check(_near(got[0], GREEN, 6) and _near(got[1], background), "%s：オフスクリーンなしの反転は物の中で折り返す %s" % [label, got])
	left.attached_effects = [_effect("オフスクリーン描画"), _effect("反転", {}, {"左右反転": true})]
	_show(_shot([], [left]))
	got = await _read([Vector2(575, 565), Vector2(1345, 565), Vector2(1295, 565)])
	_check(_near(got[0], background), "%s：オフスクリーン後の反転で元の場所は空く %s" % [label, got[0]])
	_check(_near(got[1], RED, 6) and _near(got[2], GREEN, 6), "%s：オフスクリーン後の反転は画面の中心で折り返す %s" % [label, got])
	# オフスクリーン描画の前の効果は今までどおり物の画素で掛かる。
	left.attached_effects = [_effect("反転", {}, {"左右反転": true}), _effect("オフスクリーン描画")]
	_show(_shot([], [left]))
	got = await _read([Vector2(575, 565)])
	_check(_near(got[0], GREEN, 6), "%s：オフスクリーンの前の反転は物の中 %s" % [label, got[0]])
	# 粒子化：始まる前と、波の速度 0 では元のまま。右（角度 90）へ速く飛ばすと元の場所は空き、右に粒が出る。
	_show(_shot([], [_with([_effect("粒子化", {"filter_49_01": 10.0})])]))
	got = await _read([TL, TR, Vector2(935, 615), Vector2(985, 615)])
	_check(_near(got[0], RED, 6) and _near(got[1], GREEN, 6) and _near(got[2], BLUE, 6) and _near(got[3], WHITE, 6),
		"%s：粒子化の前は元のまま %s" % [label, got])
	_show(_shot([], [_with([_effect("粒子化", {"filter_49_05": 0.0})])]))
	got = await _read([TL, TR])
	_check(_near(got[0], RED, 6) and _near(got[1], GREEN, 6), "%s：波の速度 0 では飛ばない %s" % [label, got])
	_show(_shot([], [_with([_effect("粒子化", {"filter_49_06": 90.0, "filter_49_07": 5.0, "filter_49_09": 0.0, "filter_49_10": 0.0})])]))
	var trail := []
	for k in 40:
		trail.append(Vector2(1080 + k * 15, 590))
	got = await _read([TL, TR, Vector2(935, 615), Vector2(985, 615)] + trail)
	_check(got.slice(0, 4).all(func(c: Color) -> bool: return _near(c, background)), "%s：粒が飛んで元の場所は空く %s" % [label, got.slice(0, 4)])
	_check(got.slice(4).any(func(c: Color) -> bool: return not _near(c, background)), "%s：粒は右に出る" % label)
	_show(_shot([], [_with([_effect("砕け散る")])]), 1.9)
	got = await _read([TL, TR, Vector2(935, 615), Vector2(985, 615)])
	_check(got.all(func(c: Color) -> bool: return _near(c, background)), "%s：落ちきった破片は見えない %s" % [label, got])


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
