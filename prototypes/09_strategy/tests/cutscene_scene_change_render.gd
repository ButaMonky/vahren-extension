# シーンチェンジ（AviUtl2 のシーンチェンジオブジェクト「シーンチェンジ」）を確かめる。
# 説明書どおり、始まりをカットの境目に置くと、上の段の絵が前の場面から後の場面へ替わる。
# 始まる時に終わった物（前の場面）は、シーンチェンジの終わりまで延ばして描く。
# 採時の分け方と、再生用と編集下見の Canvas の両方の実際の画素を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

# 前の場面は画面いっぱいの赤、後の場面は画面いっぱいの青。シーンチェンジは 1〜1.5 秒。
const RED := Color(0.8, 0.2, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const LEFT := Vector2(300, 540)
const RIGHT := Vector2(1620, 540)
const MIDDLE := Vector2(960, 540)
const EDGE := Vector2(60, 540)
const CORNER := Vector2(60, 60)
const TOLERANCE := 4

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
	folder = "user://scene-change-render-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	for pair: Array in [["old.png", RED], ["new.png", BLUE]]:
		var image := Image.create_empty(1920, 1080, false, Image.FORMAT_RGBA8)
		image.fill(pair[1])
		image.save_png(folder.path_join(pair[0]))
	_samples()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show({"duration": 2.0, "layer_order": "free", "tracks": []})
		background = (await _read([MIDDLE]))[0]
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


# 画面いっぱいの 1920×1080 の絵を、絵の中央が舞台の中央に来るように置く。
func _picture(id: String, file: String, start: float, end: float, layer := 1) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": start, "end": end,
		"source": folder.path_join(file), "properties": {"x": 960.0, "y": 540.0, "scale": 1.0}}


func _change(kind: String, options := {}, properties := {}, layer := 3) -> Dictionary:
	var band := {"id": "scene_%d" % layer, "kind": Filters.TRANSITION, "layer": layer, "start": 1.0, "end": 1.5}
	# 「名前(シーンチェンジ)」は台本のもの、それ以外は「シーンチェンジ」の種類。
	if kind.ends_with("(シーンチェンジ)"):
		Filters.initialize(band, kind)
	else:
		Filters.initialize(band, "シーンチェンジ")
		band.filter_options["種類"] = kind
	band.filter_options.merge(options, true)
	band.properties.merge(properties, true)
	return band


# 前の場面（0〜1 秒、段1）と後の場面（1〜2 秒、段2）にシーンチェンジ（段3）を置く。
func _shot(change: Variant, extra: Array = []) -> Dictionary:
	var tracks: Array = [_picture("old", "old.png", 0.0, 1.0, 1), _picture("new", "new.png", 1.0, 2.0, 2)]
	if change != null:
		tracks.append(change)
	tracks.append_array(extra)
	tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	return {"duration": 2.0, "layer_order": "free", "tracks": tracks}


func _sample(shot: Dictionary, at: float) -> Dictionary:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	return Cuts.sample(shot, at, false)


func _drawn(shot: Dictionary, at: float) -> Array:
	var ids := []
	for entry: Dictionary in Cuts.sample(shot, at, false).portraits:
		ids.append(entry.id)
	return ids


func _about(got: Variant, expected: float, label: String, tolerance := 0.01) -> void:
	_check((got is float or got is int) and absf(float(got) - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


func _samples() -> void:
	var result := _sample(_shot(_change("クロスフェード")), 1.25)
	_check(result.portraits.is_empty(), "上の段の絵は外では描かない")
	_check(result.compositions.size() == 2, "前の場面と後の場面の子画面：%d" % result.compositions.size())
	if result.compositions.size() == 2:
		var before: Dictionary = result.compositions[0]
		var after: Dictionary = result.compositions[1]
		_check(before.get("hidden", false) and not after.get("hidden", false), "前の場面の子画面は見せない")
		_check(_drawn(before.shot, 1.25) == ["old"], "前の場面は終わった物を延ばして描く：%s" % [_drawn(before.shot, 1.25)])
		_check(_drawn(after.shot, 1.25) == ["new"], "後の場面は今の物：%s" % [_drawn(after.shot, 1.25)])
		var item: Dictionary = after.filters[0]
		_check(item.get("before_id") == before.id, "後の場面の効果が前の場面を読む")
		_about(item.get("at"), 0.25, "経過秒")
		_about(item.get("span"), 0.5, "長さ")
		_check(result.order.size() == 2 and result.order[0].id == before.id and result.order[1].id == after.id, "並び：%s" % [result.order])
	# 始まりより前に終わった物は前の場面に入れない。始まりをまたいで出ている物は両方に入る。
	var gone := _picture("gone", "old.png", 0.0, 0.5, 1)
	var through := _picture("through", "old.png", 0.0, 2.0, 2)
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [gone, through,
		_picture("new", "new.png", 1.0, 2.0, 4), _change("クロスフェード", {}, {}, 5)]}
	result = _sample(shot, 1.25)
	if result.compositions.size() == 2:
		_check(_drawn(result.compositions[0].shot, 1.25) == ["through"], "前の場面：%s" % [_drawn(result.compositions[0].shot, 1.25)])
		_check(_drawn(result.compositions[1].shot, 1.25) == ["through", "new"], "後の場面：%s" % [_drawn(result.compositions[1].shot, 1.25)])
	else:
		_check(false, "またぐ物の場面が分かれない")
	# 下の段の物は外で描く。出ていない時刻・無効では分けない。
	result = _sample(_shot(_change("クロスフェード"), [_picture("lower", "old.png", 0.0, 2.0, 4)]), 1.25)
	_check(result.portraits.size() == 1 and result.portraits[0].id == "lower", "下の段の物は外で描く")
	result = _sample(_shot(_change("クロスフェード")), 0.5)
	_check(result.compositions.is_empty(), "始まる前は分けない")
	result = _sample(_shot(_change("クロスフェード")), 1.75)
	_check(result.compositions.is_empty(), "終わった後は分けない")
	var off := _change("クロスフェード")
	off.enabled = false
	result = _sample(_shot(off), 1.25)
	_check(result.compositions.is_empty(), "無効にしたシーンチェンジは掛からない")


func _pixels(label: String) -> void:
	var half := RED.lerp(BLUE, 0.5)
	var cases := [
		["クロスフェード", {}, 1.25, [[MIDDLE, half]]],
		["クロスフェード", {}, 0.5, [[MIDDLE, RED]]],
		["クロスフェード", {}, 1.75, [[MIDDLE, BLUE]]],
		["暗転", {}, 1.125, [[MIDDLE, RED.lerp(Color.BLACK, 0.5)]]],
		["暗転", {}, 1.25, [[MIDDLE, Color.BLACK]]],
		["ホワイトアウト", {}, 1.25, [[MIDDLE, Color.WHITE]]],
		["スライド", {}, 1.25, [[LEFT, RED], [RIGHT, BLUE]]],
		["スライド", {"反転": true}, 1.25, [[LEFT, BLUE], [RIGHT, RED]]],
		["押し出し", {}, 1.25, [[LEFT, RED], [RIGHT, BLUE]]],
		["回転", {}, 1.125, [[MIDDLE, RED], [EDGE, null]]],
		["回転", {}, 1.375, [[MIDDLE, BLUE], [EDGE, null]]],
		["縮小回転", {}, 1.25, [[MIDDLE, RED], [CORNER, BLUE]]],
		["キューブ回転", {}, 1.25, [[LEFT, RED], [RIGHT, BLUE]]],
		["キューブ回転", {}, 1.0, [[LEFT, RED], [RIGHT, RED]]],
		["スワップ", {}, 1.01, [[MIDDLE, RED]]],
		["スワップ", {}, 1.49, [[MIDDLE, BLUE]]],
		["ランダムライン", {}, 1.01, [[MIDDLE, RED]]],
		["ランダムライン", {}, 1.49, [[MIDDLE, BLUE]]],
		["スライス", {}, 1.01, [[MIDDLE, RED]]],
		["スライス", {}, 1.49, [[MIDDLE, BLUE]]],
		["ぼかし", {}, 1.25, [[MIDDLE, half]]],
		["放射ブラー", {}, 1.25, [[MIDDLE, half]]],
		["発光(シーンチェンジ)", {}, 1.0, [[MIDDLE, RED]]],
		["発光(シーンチェンジ)", {}, 1.49, [[MIDDLE, BLUE]]],
		["レンズブラー(シーンチェンジ)", {}, 1.125, [[MIDDLE, RED]]],
		["レンズブラー(シーンチェンジ)", {}, 1.375, [[MIDDLE, BLUE]]],
		["ドア(シーンチェンジ)", {}, 1.0, [[MIDDLE, RED], [EDGE, RED]]],
		["ドア(シーンチェンジ)", {}, 1.25, [[MIDDLE, BLUE], [EDGE, RED]]],
		["ドア(シーンチェンジ)", {"手前に開く": true}, 1.25, [[MIDDLE, BLUE]]],
		["起き上がる(シーンチェンジ)", {}, 1.01, [[MIDDLE, RED]]],
		["起き上がる(シーンチェンジ)", {}, 1.49, [[MIDDLE, BLUE]]],
		["リール回転(シーンチェンジ)", {}, 1.0, [[MIDDLE, RED]]],
		["リール回転(シーンチェンジ)", {}, 1.49, [[MIDDLE, BLUE]]],
		["図形ワイプ(シーンチェンジ)", {}, 1.0, [[MIDDLE, RED]]],
		["図形ワイプ(シーンチェンジ)", {}, 1.49, [[MIDDLE, BLUE], [CORNER, BLUE]]],
		["ページめくり(シーンチェンジ)", {}, 1.0, [[LEFT, RED], [RIGHT, RED]]],
		["ページめくり(シーンチェンジ)", {}, 1.125, [[RIGHT, RED]]],
		["ページめくり(シーンチェンジ)", {}, 1.375, [[LEFT, BLUE]]],
		["ページめくり(シーンチェンジ)", {}, 1.49, [[LEFT, BLUE], [RIGHT, BLUE]]],
		["図形で隠す(シーンチェンジ)", {}, 1.0, [[MIDDLE, RED]]],
		["図形で隠す(シーンチェンジ)", {"色": "ffffff"}, 1.25, [[MIDDLE, Color.WHITE]]],
		["図形で隠す(シーンチェンジ)", {}, 1.495, [[MIDDLE, BLUE]]],
		["図形で隠す(放射)(シーンチェンジ)", {}, 1.0, [[MIDDLE, RED]]],
		["図形で隠す(放射)(シーンチェンジ)", {"色": "ffffff"}, 1.25, [[MIDDLE, Color.WHITE]]],
		["図形で隠す(放射)(シーンチェンジ)", {}, 1.495, [[MIDDLE, BLUE]]],
		["砕け散る(シーンチェンジ)", {}, 1.0, [[MIDDLE, RED], [CORNER, RED]]],
		["砕け散る(シーンチェンジ)", {}, 1.495, [[MIDDLE, BLUE]]],
	]
	for case: Array in cases:
		_show(_shot(_change(case[0], case[1])), case[2])
		var points := []
		for check: Array in case[3]:
			points.append(check[0])
		var got: Array = await _read(points)
		for i in got.size():
			var expected: Variant = case[3][i][1]
			var want: Color = background if expected == null else expected
			_check(_near(got[i], want), "%s：%s %s 秒 %s の色 %s（期待 %s）" % [label, case[0], case[2], case[3][i][0], got[i], want])
	# 発光は真ん中で一番明るい。ページめくりのめくれた紙は陰で暗い。
	_show(_shot(_change("発光(シーンチェンジ)")), 1.25)
	var bright: Array = await _read([MIDDLE])
	_check(bright[0].r > RED.r + 0.1, "%s：発光は真ん中で明るい %s" % [label, bright[0]])
	_show(_shot(_change("ページめくり(シーンチェンジ)")), 1.125)
	var page: Array = await _read([LEFT])
	_check(page[0].r < RED.r - 0.05 and page[0].r > 0.3, "%s：めくれた紙は前の場面を暗くしたもの %s" % [label, page[0]])
	# 砕け散る：途中では破片が飛んで、すき間から後の場面が見える。
	var grid := []
	for gy in 9:
		for gx in 16:
			grid.append(Vector2(60 + gx * 120, 60 + gy * 120))
	for at: float in [1.05, 1.25]:
		_show(_shot(_change("砕け散る(シーンチェンジ)")), at)
		var torn: Array = await _read(grid)
		var reds := torn.filter(func(c: Color) -> bool: return _near(c, RED)).size()
		var blues := torn.filter(func(c: Color) -> bool: return _near(c, BLUE)).size()
		_check(reds > 0 and blues > 0, "%s：砕け散る %s 秒は前と後の場面が混ざる（赤 %d・青 %d）" % [label, at, reds, blues])
	# 下の段の物はシーンチェンジに関係なく上に描く。
	var lower := _picture("lower", "old.png", 0.0, 2.0, 4)
	# 1920×1080 の 0.05 倍（96×54）を、絵の中央 y=613 に置くので y 586〜640 に出る。
	lower.properties = {"x": 1620.0, "y": 613.0, "scale": 0.05}
	_show(_shot(_change("スライド"), [lower]), 1.25)
	var got: Array = await _read([Vector2(1620, 620)])
	_check(_near(got[0], RED), "%s：下の段の物はそのまま %s" % [label, got[0]])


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
