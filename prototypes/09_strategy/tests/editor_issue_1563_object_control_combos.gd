# #1563 O2 の続き：オブジェクト制御の物どうしの組み合わせを、AviUtl2 の説明書どおりにする。
# - 画像合成でまとめた絵が、上のカメラ制御の対象になる（中の物には上のカメラ制御は掛からない）。
# - 画像合成の範囲の中のカメラ制御は、まとめる前の物に効く。
# - 時間制御(オブジェクト)の範囲にあるカメラ制御は、変えた時刻で値を読む。
# - クリッピングオブジェクト（下の物を自分の形で切り抜く）と、グループ制御・カメラ制御・画像合成の組み合わせ。
# - 上のオブジェクトでクリッピングは、カメラ制御で並べ直しても土台と組のまま。グループ制御へのクリッピングはできない。
# 画素の試験は xvfb-run で動かす（headless では描画されないので、計算だけ確かめる）。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const STAGE := Vector2i(1920, 1080)
const BACKDROP := Color("#10171f")
const LIGHT := {"camera": false, "link": true, "light": true, "upper": false}
const UPPER := {"camera": true, "link": true, "light": false, "upper": true}

var passed := 0
var failed := 0
var _viewport: SubViewport
var _canvas: Canvas
var _drawn := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _run() -> void:
	_drawn = DisplayServer.get_name() != "headless"
	_viewport = SubViewport.new()
	_viewport.size = STAGE
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_canvas = Canvas.new()
	_canvas.size = STAGE
	_viewport.add_child(_canvas)
	_composite_camera()
	await _composite_camera_pixels()
	_composite_inner_camera()
	_time_camera()
	await _upper_with_camera()
	await _clip_object()
	await _clip_object_controls()
	print("オブジェクト制御の組み合わせ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 単色の四角。part が "left" なら左半分、"right" なら右半分だけ不透明にする。
func _square(width: int, height: int, color: Color, part := "") -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var rect := Rect2i(0, 0, width, height)
	if part == "left":
		rect = Rect2i(0, 0, width / 2, height)
	elif part == "right":
		rect = Rect2i(width / 2, 0, width - width / 2, height)
	image.fill_rect(rect, color)
	return ImageTexture.create_from_image(image)


func _show(shot: Dictionary, at: float, textures: Dictionary) -> Image:
	_canvas.present(shot)
	for name: String in textures:
		_canvas._textures[name] = textures[name]
	_canvas.seek(at)
	if not _drawn:
		return null
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _pixel(image: Image, point: Vector2i, color: Color, tolerance := 0.06) -> bool:
	var pixel := image.get_pixelv(point)
	return absf(pixel.r - color.r) <= tolerance and absf(pixel.g - color.g) <= tolerance and absf(pixel.b - color.b) <= tolerance


func _camera(layer: int, properties: Dictionary, start := 0.0, end := 2.0) -> Dictionary:
	return {"id": "camera%d" % layer, "kind": Cuts.CAMERA_CONTROL, "layer": layer, "start": start, "end": end,
		"properties": properties}


func _composite(layer: int, properties := {}) -> Dictionary:
	return {"id": "comp%d" % layer, "kind": Cuts.IMAGE_COMPOSITE, "layer": layer, "start": 0.0, "end": 2.0,
		"properties": properties}


func _group(layer: int, properties := {}) -> Dictionary:
	return {"id": "group%d" % layer, "kind": Cuts.GROUP_CONTROL, "layer": layer, "start": 0.0, "end": 2.0,
		"properties": properties}


# 一枚絵の立ち絵は AviUtl2 の画像ファイルと同じく X・Y が絵の中央。画素を見る試験は、前に足元で置いていた所と
# 同じ所に絵が来るよう、y を足元から「絵の高さ÷2」だけ上げて渡す。
func _portrait(id: String, layer: int, source: String, x: float, y: float, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": "portrait", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": y, "scale": 1.0}}
	track.merge(extra, true)
	return track


func _size(transform: Transform2D) -> float:
	return sqrt(absf(transform.determinant()))


func _ids(list: Array) -> Array:
	return list.map(func(item: Dictionary) -> String: return item.id)


# 1. 画像合成でまとめた絵が、上のカメラ制御の対象になる。中の物には上のカメラ制御は掛からない。
func _composite_camera() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {"z": -2048.0}), _composite(2), _portrait("a", 3, "red.png", 400, 300 - 30)]}
	_check(Cuts.validate(shot).is_empty(), "カメラ制御と画像合成の作品は正しい")
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.compositions.size() == 1 and pose.portraits.is_empty(), "中の物は親では描かない")
	var placement: Transform2D = pose.compositions[0].placement
	_check(absf(_size(placement) - 0.5) < 1e-4 and (placement * Vector2(960, 540)).distance_to(Vector2(960, 540)) < 0.05,
		"まとめた絵は2倍遠いカメラで半分の大きさ（画面の中央を中心に）")
	var inside := Cuts.sample(pose.compositions[0].shot, 0.5)
	_check(inside.portraits.size() == 1 and Cuts.draw_transform(inside.portraits[0].pose) == Transform2D.IDENTITY
		and float(inside.portraits[0].pose.x) == 400.0, "中の物には上のカメラ制御が掛からない")
	# 画像合成の見出しで「カメラ制御の対象」を外すと、まとめた絵にもカメラは掛からない。
	shot.tracks[1].heading = {"camera": false, "link": true, "light": false, "upper": false}
	pose = Cuts.sample(shot, 0.5)
	_check(absf(_size(pose.compositions[0].placement) - 1.0) < 1e-4, "対象を外した画像合成にはカメラを掛けない")
	shot.tracks[1].erase("heading")
	# まとめた絵の Z は、カメラ制御の対象ではカメラから見た奥行き（今までの Z と同じ大きさ）。
	shot.tracks[0].properties = {}
	shot.tracks[1].properties = {"z": 1024.0}
	pose = Cuts.sample(shot, 0.5)
	_check(absf(_size(pose.compositions[0].placement) - 0.5) < 1e-4, "まとめた絵の Z は奥行き")
	# 奥行きの順：まとめた絵も、範囲の最下位で遠い物から描く。
	shot.tracks.append(_portrait("near", 4, "green.png", 960, 640))
	shot.tracks[1].properties = {"z": 1024.0, "layers": 1.0}
	pose = Cuts.sample(shot, 0.5)
	_check(_ids(pose.order) == ["comp2", "near"], "遠いまとめた絵が先")
	shot.tracks[1].properties = {"z": -500.0, "layers": 1.0}
	pose = Cuts.sample(shot, 0.5)
	_check(_ids(pose.order) == ["near", "comp2"] and pose.get("camera_sorted", false), "近いまとめた絵は手前へ並べ直す")


func _composite_camera_pixels() -> void:
	var textures := {"red.png": _square(60, 60, Color.RED)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {"z": -2048.0}), _composite(2), _portrait("a", 3, "red.png", 400, 300 - 30)]}
	var image := await _show(shot, 0.5, textures)
	if image:
		# 赤の中心 (400, 270) は、画面の中央へ半分寄って (680, 405) に見える。
		_check(_pixel(image, Vector2i(680, 405), Color.RED) and _pixel(image, Vector2i(400, 270), BACKDROP),
			"まとめた絵にカメラ制御が効いて小さく見える")


# 範囲の中のカメラ制御は、まとめる前の物に効く。範囲の外の物には効かず、上のカメラ制御の範囲も切らない。
func _composite_inner_camera() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_composite(1, {"layers": 2.0}), _camera(2, {"z": -2048.0}), _portrait("a", 3, "red.png", 400, 300 - 30),
		_portrait("c", 5, "blue.png", 400, 700 - 30)]}
	var pose := Cuts.sample(shot, 0.5)
	_check(_ids(pose.compositions[0].shot.tracks) == ["camera2", "a"], "範囲の中のカメラ制御をまとめる中身に入れる")
	var inside := Cuts.sample(pose.compositions[0].shot, 0.5)
	_check(absf(_size(Cuts.draw_transform(inside.portraits[0].pose)) - 0.5) < 1e-4, "範囲の中のカメラ制御は中の物に効く")
	_check(absf(_size(pose.compositions[0].placement) - 1.0) < 1e-4, "範囲の中のカメラ制御はまとめた絵には効かない")
	_check(pose.portraits.size() == 1 and Cuts.draw_transform(pose.portraits[0].pose) == Transform2D.IDENTITY,
		"範囲の外の物には中のカメラ制御が効かない")
	# 上のカメラ制御：まとめた絵と範囲の外の物に効き、範囲の中のカメラ制御で範囲が切れない。
	shot.tracks.push_front(_camera(0, {"z": -2048.0}))
	shot.tracks[0].layer = 1
	for index in range(1, shot.tracks.size()):
		shot.tracks[index].layer = int(shot.tracks[index].layer) + 1
	pose = Cuts.sample(shot, 0.5)
	_check(absf(_size(pose.compositions[0].placement) - 0.5) < 1e-4, "上のカメラ制御はまとめた絵に効く")
	_check(absf(_size(Cuts.draw_transform(pose.portraits[0].pose)) - 0.5) < 1e-4, "上のカメラ制御は範囲の外の物にも効く")
	inside = Cuts.sample(pose.compositions[0].shot, 0.5)
	_check(absf(_size(Cuts.draw_transform(inside.portraits[0].pose)) - 0.5) < 1e-4, "中の物は中のカメラ制御だけ（重ねて掛けない）")


# 2. 時間制御の範囲にあるカメラ制御は、変えた時刻で値を読む。
func _time_camera() -> void:
	var hold := {"id": "time1", "kind": Cuts.TIME_CONTROL_OBJECT, "layer": 1, "start": 0.0, "end": 2.0,
		"properties": {}, "keys": {"position": [[0.0, 0.0, "linear"], [2.0, 0.0]]}}
	var camera := _camera(2, {})
	camera.keys = {"z": [[0.0, -1024.0, "linear"], [1.0, -2048.0]]}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [camera, _portrait("a", 3, "a.png", 960, 540)]}
	shot.tracks[0].layer = 1
	shot.tracks[1].layer = 2
	var size := _size(Cuts.draw_transform(Cuts.sample(shot, 0.5).portraits[0].pose))
	_check(absf(size - 1024.0 / 1536.0) < 1e-3, "時間制御なしはその時刻のカメラ")
	shot.tracks = [hold, _camera(2, {}), _portrait("a", 3, "a.png", 960, 540)]
	shot.tracks[1].keys = camera.keys
	size = _size(Cuts.draw_transform(Cuts.sample(shot, 0.5).portraits[0].pose))
	_check(absf(size - 1.0) < 1e-3, "時間制御で止めた時刻（0 秒）のカメラで写す")
	# 範囲の外（対象レイヤー数 1）のカメラ制御は元の時刻のまま。
	hold.properties = {"layers": 1.0}
	shot.tracks[0] = hold
	shot.tracks[1].layer = 3
	shot.tracks[2].layer = 4
	shot.tracks.insert(1, _portrait("held", 2, "a.png", 0, 0))
	size = _size(Cuts.draw_transform(Cuts.sample(shot, 0.5).portraits[1].pose))
	_check(absf(size - 1024.0 / 1536.0) < 1e-3, "時間制御の範囲の外のカメラ制御は元の時刻")
	# 出ている区間も変えた時刻で決める：0.5 秒から出るカメラは、0 秒で止めた範囲では出ない。
	hold.properties = {}
	shot.tracks = [hold, _camera(2, {"z": -2048.0}, 0.5, 2.0), _portrait("a", 3, "a.png", 960, 540)]
	size = _size(Cuts.draw_transform(Cuts.sample(shot, 1.0).portraits[0].pose))
	_check(absf(size - 1.0) < 1e-3, "変えた時刻で区間の外のカメラ制御は効かない")
	# 目標レイヤーの物も、変えた時刻の位置で読む。
	shot.tracks = [hold, _camera(2, {"target_layer": 4.0, "layers": 1.0}), _portrait("a", 3, "a.png", 1460, 540),
		_portrait("target", 4, "b.png", 1460, 540, {"keys": {"x": [[0.0, 1460.0, "linear"], [2.0, 1860.0]]}})]
	var frame: Dictionary = Cuts.sample(shot, 1.0).portraits[0]
	var point := Cuts.draw_transform(frame.pose) * Vector2(frame.pose.x, frame.pose.y)
	_check(point.distance_to(Vector2(960, 540)) < 0.05, "目標レイヤーの物は変えた時刻（0 秒）の位置を向く")


# 3. 上のオブジェクトでクリッピング：カメラ制御で奥行きの順に並べ直しても、土台のすぐ後ろに残す。
func _upper_with_camera() -> void:
	var textures := {"base.png": _square(200, 200, Color.BLUE, "left"), "red.png": _square(400, 400, Color.RED),
		"green.png": _square(200, 200, Color.GREEN)}
	var far := _portrait("clip", 3, "red.png", 960, 740 - 200, {"heading": UPPER.duplicate()})
	far.properties.z = 300.0
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {}), _portrait("base", 2, "base.png", 960, 640 - 100), far]}
	var pose := Cuts.sample(shot, 0.5)
	_check(_ids(pose.order) == ["base", "clip"], "遠い物でも、切り抜く物は土台のすぐ後ろ")
	var image := await _show(shot, 0.5, textures)
	_check(_canvas._upper_base_of == {"clip": "base"}, "カメラ制御の範囲でも組になる")
	if image:
		_check(_pixel(image, Vector2i(930, 600), Color.RED) and _pixel(image, Vector2i(1000, 600), BACKDROP),
			"土台の不透明な所だけに描く")
	# ほかの物が間に来る奥行きでも、組は離れない。
	var middle := _portrait("middle", 4, "green.png", 1400, 640 - 100)
	middle.properties.z = 150.0
	shot.tracks.append(middle)
	pose = Cuts.sample(shot, 0.5)
	var order := _ids(pose.order)
	_check(order.find("clip") == order.find("base") + 1, "間の奥行きの物が来ても組は離れない")
	# グループ制御へのクリッピングはできない：グループ制御に切り替えを付けても、対象は普通に描く。
	shot = {"duration": 2.0, "layer_order": "free", "tracks": [
		_portrait("base", 1, "base.png", 960, 640 - 100), _group(2, {}), _portrait("a", 3, "red.png", 960, 740 - 200)]}
	shot.tracks[1].heading = UPPER.duplicate()
	image = await _show(shot, 0.5, textures)
	_check(_canvas._upper_runs.is_empty(), "グループ制御には上のオブジェクトでクリッピングが効かない")
	if image:
		_check(_pixel(image, Vector2i(800, 400), Color.RED), "グループ制御の対象は切り抜かずに描く")


# 4. クリッピングオブジェクト：自分の形で、すぐ下の物を切り抜く。自分は見えない。
func _clip_object() -> void:
	var textures := {"mask.png": _square(200, 200, Color.BLUE, "left"), "mask_right.png": _square(200, 200, Color.BLUE, "right"),
		"red.png": _square(400, 400, Color.RED), "green.png": _square(60, 60, Color.GREEN)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_portrait("mask", 1, "mask.png", 960, 640 - 100, {"heading": LIGHT.duplicate()}),
		_portrait("target", 2, "red.png", 960, 740 - 200)]}
	_check(Cuts.validate(shot).is_empty(), "クリッピングオブジェクトの作品は正しい")
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.get("clip_masks", []) == [{"masks": ["mask"], "targets": ["target"]}], "すぐ下の物を切り抜く組")
	var image := await _show(shot, 0.5, textures)
	_check(_canvas._upper_runs.has("target") and _canvas._upper_base_of.has("mask"), "画面でも組にする")
	if image:
		_check(_pixel(image, Vector2i(900, 500), Color.RED), "形の不透明な所に描く")
		_check(_pixel(image, Vector2i(1000, 500), BACKDROP), "形の透明な所には描かない")
		_check(_pixel(image, Vector2i(800, 400), BACKDROP), "形の外には描かない")
	# 形そのものは見えない：切り抜く物が無い所は背景のまま。
	shot.tracks[1] = _portrait("target", 2, "green.png", 900, 500 - 30)
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_pixel(image, Vector2i(900, 480), Color.GREEN) and _pixel(image, Vector2i(900, 600), BACKDROP),
			"クリッピングオブジェクトの形は見えない")
	# 続けて置いたクリッピングオブジェクトは合わせた形で切り抜く。
	shot.tracks = [_portrait("mask", 1, "mask.png", 960, 640 - 100, {"heading": LIGHT.duplicate()}),
		_portrait("mask2", 2, "mask_right.png", 960, 640 - 100, {"heading": LIGHT.duplicate()}),
		_portrait("target", 3, "red.png", 960, 740 - 200)]
	pose = Cuts.sample(shot, 0.5)
	_check(pose.get("clip_masks", []) == [{"masks": ["mask", "mask2"], "targets": ["target"]}], "続けた形を1組にする")
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_pixel(image, Vector2i(900, 500), Color.RED) and _pixel(image, Vector2i(1000, 500), Color.RED),
			"合わせた形の両方に描く")
		_check(_pixel(image, Vector2i(800, 400), BACKDROP), "合わせた形の外には描かない")
	# 下に何も無いクリッピングオブジェクトは、組にせず今まで通り描く（未確認）。
	shot.tracks = [_portrait("mask", 1, "mask.png", 960, 640 - 100, {"heading": LIGHT.duplicate()})]
	pose = Cuts.sample(shot, 0.5)
	_check(not pose.has("clip_masks"), "下に物が無ければ組にしない")


# クリッピングオブジェクトの下がグループ制御・カメラ制御なら、その対象の全てを切り抜く。画像合成ならまとめた絵。
func _clip_object_controls() -> void:
	var textures := {"mask.png": _square(200, 200, Color.BLUE, "left"), "red.png": _square(400, 400, Color.RED),
		"green.png": _square(400, 400, Color.GREEN), "blue.png": _square(60, 60, Color.BLUE)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_portrait("mask", 1, "mask.png", 960, 640 - 100, {"heading": LIGHT.duplicate()}), _group(2, {"layers": 2.0}),
		_portrait("a", 3, "red.png", 960, 740 - 200), _portrait("b", 4, "green.png", 960, 940 - 200),
		_portrait("c", 5, "blue.png", 300, 300 - 30)]}
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.get("clip_masks", []) == [{"masks": ["mask"], "targets": ["a", "b"]}], "グループ制御の対象の全てを切り抜く")
	var image := await _show(shot, 0.5, textures)
	if image:
		# a（赤、y 340〜740）と b（緑、y 540〜940）は、形（x 860〜960、y 440〜640）の中だけに出る。
		_check(_pixel(image, Vector2i(900, 500), Color.RED) and _pixel(image, Vector2i(900, 600), Color.GREEN),
			"グループ制御の対象がどちらも形の中に描かれる")
		_check(_pixel(image, Vector2i(900, 700), BACKDROP) and _pixel(image, Vector2i(1000, 500), BACKDROP),
			"グループ制御の対象は形の外に描かれない")
		_check(_pixel(image, Vector2i(300, 270), Color.BLUE), "グループ制御の範囲の外の物は切り抜かない")
	# グループ制御の対象を外した物は切り抜かない。
	shot.tracks[3].heading = {"camera": true, "link": false, "light": false, "upper": false}
	pose = Cuts.sample(shot, 0.5)
	_check(pose.get("clip_masks", []) == [{"masks": ["mask"], "targets": ["a"]}], "グループ制御の対象を外した物は切り抜かない")
	shot.tracks[3].erase("heading")
	# カメラ制御：対象の全てを切り抜く。
	shot.tracks[1] = _camera(2, {"layers": 2.0})
	pose = Cuts.sample(shot, 0.5)
	_check(pose.get("clip_masks", []) == [{"masks": ["mask"], "targets": ["a", "b"]}], "カメラ制御の対象の全てを切り抜く")
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_pixel(image, Vector2i(900, 500), Color.RED) and _pixel(image, Vector2i(900, 600), Color.GREEN)
			and _pixel(image, Vector2i(900, 700), BACKDROP), "カメラ制御の対象が形の中だけに描かれる")
	# 画像合成：まとめた絵を切り抜く相手にする（画面での切り抜きは未対応。報告書に記録）。
	shot.tracks[1] = _composite(2, {"layers": 2.0})
	pose = Cuts.sample(shot, 0.5)
	_check(pose.get("clip_masks", []) == [{"masks": ["mask"], "targets": ["comp2"]}], "画像合成はまとめた絵を切り抜く相手にする")
