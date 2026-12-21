# #1563 O8：映像の物すべてに AviUtl2 の「標準描画」（X・Y・Z・中心X/Y/Z・X/Y/Z軸回転・拡大率・縦横比・透明度・合成モード）を持たせる。
# 実際に描いた画素で、回転・中心・拡大・透明度・合成・Z を確かめる。項目の並び、保存、編集画面とゲームの経路も確かめる。
# 画素の試験は xvfb-run で動かす（headless では描画されないので、計算だけ確かめる）。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const STAGE := Vector2i(1920, 1080)
const BACKDROP := Color("#10171f")
const GREY := Color(0.4, 0.4, 0.4)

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
	_defaults()
	await _rotate_text()
	await _rotate_window()
	await _center_and_scale()
	await _opacity()
	await _blend()
	await _depth_and_tilt()
	await _group_on_top()
	_round_trip()
	await _rows()
	print("標準描画　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _square(width: int, height: int, color: Color) -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _show(shot: Dictionary, at: float, textures: Dictionary) -> Image:
	_check(Cuts.validate(shot).is_empty(), "作品は正しい（%s）" % Cuts.validate(shot))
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


func _near(image: Image, point: Vector2i, color: Color, tolerance := 0.06) -> bool:
	var pixel := image.get_pixelv(point)
	return absf(pixel.r - color.r) <= tolerance and absf(pixel.g - color.g) <= tolerance and absf(pixel.b - color.b) <= tolerance


# 明るい画素の外枠（白い文字や色の付いた物の広がり）。
func _bounds(image: Image, test: Callable) -> Rect2i:
	var low := Vector2i(STAGE)
	var high := Vector2i(-1, -1)
	for y in range(0, STAGE.y, 2):
		for x in range(0, STAGE.x, 2):
			if test.call(image.get_pixel(x, y)):
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x), maxi(high.y, y))
	return Rect2i(low, high - low) if high.x >= 0 else Rect2i()


func _portrait(id: String, layer: int, source: String, x: float, y: float, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": "portrait", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": y, "scale": 1.0}}
	track.merge(extra, true)
	return track


func _background(id: String, layer: int, source: String, properties: Dictionary, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": "background", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": properties}
	track.merge(extra, true)
	return track


func _window(id: String, layer: int, color: String, properties := {}, extra := {}) -> Dictionary:
	var values := {"x": 760.0, "y": 490.0, "width": 400.0, "height": 100.0, "radius": 0.0,
		"color": color, "border_color": color}
	values.merge(properties, true)
	var track := {"id": id, "kind": "message_window", "layer": layer, "start": 0.0, "end": 2.0, "properties": values}
	track.merge(extra, true)
	return track


func _text(id: String, layer: int, properties := {}) -> Dictionary:
	var values := {"text": "■■■■■■", "x": 960.0, "y": 540.0, "color": "#ffffffff", "outline_size": 0.0}
	values.merge(properties, true)
	return {"id": id, "kind": "text", "layer": layer, "start": 0.0, "end": 2.0, "properties": values}


# 全部の映像の物が同じ項目を持ち、既定値では今までと同じ行列（単位行列）になる。
func _defaults() -> void:
	for kind: String in Cuts.STANDARD_DRAW_KINDS:
		var channels := Cuts.settings_for({"kind": kind})
		_check(Cuts.STANDARD_DRAW_ORDER.all(func(prop: String) -> bool: return channels.has(prop)),
			"%s は標準描画の全項目を持つ" % kind)
		var pose := Cuts._track_channels({"kind": kind})
		_check(Cuts.standard_extra(kind, pose) == Transform2D.IDENTITY, "%s の既定値は今までと同じ描き方" % kind)
	_check(Cuts.STANDARD_DRAW_ORDER == ["x", "y", "z", "center_x", "center_y", "center_z",
		"rotation_x", "rotation_y", "rotation", "scale", "aspect", "opacity"], "並びは AviUtl2 の標準描画と同じ")
	_check(is_equal_approx(Cuts.shown_value("text", "opacity", 0.25), 75.0)
		and is_equal_approx(Cuts.stored_value("text", "opacity", 75.0), 0.25), "透明度は 100 −（不透明度 × 100）")
	_check(is_equal_approx(Cuts.shown_value("portrait", "scale", 6.0), 600.0)
		and is_equal_approx(Cuts.stored_value("portrait", "scale", 250.0), 2.5), "拡大率は % で見せ、倍で保存する")


# テキストを Z軸回転で 90 度回すと、横長の文字列が縦長になる。
func _rotate_text() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [_text("line", 1)]}
	var flat := await _show(shot, 0.5, {})
	shot.tracks[0].properties.rotation = 90.0
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.texts[0].has("group_transform") and pose.texts[0].pose.x == 960.0, "テキストは描く行列で回す")
	var turned := await _show(shot, 0.5, {})
	if flat and turned:
		var bright := func(c: Color) -> bool: return c.r > 0.8 and c.g > 0.8 and c.b > 0.8
		var a := _bounds(flat, bright)
		var b := _bounds(turned, bright)
		_check(a.size.x > a.size.y * 2 and b.size.y > b.size.x * 2 and absi(a.size.x - b.size.y) < 12,
			"テキストを90度回すと縦に並ぶ（%s → %s）" % [a, b])


# 窓は中心で回す。
func _rotate_window() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [_window("box", 1, "#ff0000ff")]}
	var flat := await _show(shot, 0.5, {})
	shot.tracks[0].properties.rotation = 90.0
	var turned := await _show(shot, 0.5, {})
	if flat and turned:
		_check(_near(flat, Vector2i(800, 540), Color.RED) and _near(flat, Vector2i(960, 400), BACKDROP), "回す前の窓は横長")
		_check(_near(turned, Vector2i(960, 400), Color.RED) and _near(turned, Vector2i(960, 700), Color.RED)
			and _near(turned, Vector2i(800, 540), BACKDROP), "窓を90度回すと中心のまま縦長になる")


# 中心をずらすと、回転・拡大の支点が動く（絵は逆へずれる）。一枚絵の立ち絵の支点は AviUtl2 の画像ファイルと同じく絵の中央。
func _center_and_scale() -> void:
	var textures := {"red.png": _square(100, 100, Color.RED)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [_portrait("a", 1, "red.png", 960, 600)]}
	shot.tracks[0].properties.scale = 2.0
	var image := await _show(shot, 0.5, textures)
	if image:
		# 絵の中央 (960, 600) を支点に、縦横とも 200 に広がる：x は 860〜1060、y は 500〜700。
		_check(_near(image, Vector2i(1050, 600), Color.RED) and _near(image, Vector2i(870, 600), Color.RED)
			and _near(image, Vector2i(840, 600), BACKDROP)
			and _near(image, Vector2i(960, 520), Color.RED) and _near(image, Vector2i(960, 680), Color.RED)
			and _near(image, Vector2i(960, 480), BACKDROP) and _near(image, Vector2i(960, 720), BACKDROP),
			"中心0の2倍は絵の中央を支点に広がる")
	shot.tracks[0].properties.center_x = 50.0
	image = await _show(shot, 0.5, textures)
	if image:
		# 支点が絵の右辺の中点になる：x は 960 + 2 ×（−100〜0）＝ 760〜960。
		_check(_near(image, Vector2i(780, 600), Color.RED) and _near(image, Vector2i(940, 600), Color.RED)
			and _near(image, Vector2i(990, 600), BACKDROP), "中心Xをずらすと支点の側へ広がる")
	# 中心をずらして回すと、中心の点のまわりを回る。
	shot.tracks[0].properties = {"x": 960.0, "y": 600.0, "scale": 1.0, "center_y": -50.0, "rotation": 90.0}
	image = await _show(shot, 0.5, textures)
	if image:
		# 中心Y −50 で絵の上辺の中点が (960, 600) に来る（回す前の絵は x 910〜1010、y 600〜700）。
		# その点で右回りに90度回すと、絵は支点の左へ倒れて x 860〜960、y 550〜650 になる。
		_check(_near(image, Vector2i(940, 600), Color.RED) and _near(image, Vector2i(880, 640), Color.RED)
			and _near(image, Vector2i(990, 600), BACKDROP) and _near(image, Vector2i(960, 670), BACKDROP),
			"中心を絵の上辺の中点にして回す")
	# 縦横比 50：横が半分。
	shot.tracks[0].properties = {"x": 960.0, "y": 600.0, "scale": 1.0, "aspect": 50.0}
	image = await _show(shot, 0.5, textures)
	if image:
		# 絵の中央 (960, 600) のまわりで横幅だけ 50 に縮む：x は 935〜985。
		_check(_near(image, Vector2i(970, 600), Color.RED) and _near(image, Vector2i(990, 600), BACKDROP),
			"縦横比を上げると横幅が縮む（向きは未確認）")


# 透明度：テキスト・窓・背景・立ち絵が同じ不透明度で薄くなる。
func _opacity() -> void:
	var textures := {"red.png": _square(100, 100, Color.RED)}
	var half := BACKDROP.lerp(Color.RED, 0.5)
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_background("back", 1, "red.png", {"x": 100.0, "y": 100.0, "scale": 0.1, "opacity": 0.5}),
		# 一枚絵の立ち絵は X・Y が絵の中央。足元を (600, 300) に置いていた 100px の絵と同じ所に置く。
		_portrait("a", 2, "red.png", 600, 250, {"properties": {"x": 600.0, "y": 250.0, "scale": 1.0, "opacity": 0.5}}),
		_window("box", 3, "#ff0000ff", {"y": 700.0, "opacity": 0.5})]}
	var image := await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(150, 150), half, 0.08), "背景の透明度")
		_check(_near(image, Vector2i(600, 250), half, 0.08), "立ち絵の透明度")
		_check(_near(image, Vector2i(960, 750), half, 0.08), "窓の透明度")


# 合成モード：加算は明るく、減算は暗く、乗算は掛ける。背景・窓・テキスト・立ち絵で確かめる。
func _blend() -> void:
	var textures := {"grey.png": _square(64, 64, GREY), "front.png": _square(100, 100, GREY)}
	var base := _background("floor", 1, "grey.png", {"x": 0.0, "y": 0.0, "scale": 1.0})
	for mode: String in ["add", "subtract", "multiply", "screen"]:
		var expected: Color = {"add": Color(0.8, 0.8, 0.8), "subtract": Color.BLACK,
			"multiply": Color(0.16, 0.16, 0.16), "screen": Color(0.64, 0.64, 0.64)}[mode]
		var shot := {"duration": 2.0, "layer_order": "free", "tracks": [base,
			_window("box", 2, "#666666ff", {}, {"blend": mode}),
			# 一枚絵の立ち絵は X・Y が絵の中央。足元を (400, 300) に置いていた 100px の絵と同じ所に置く。
			_portrait("a", 3, "front.png", 400, 250, {"blend": mode}),
			_background("over", 4, "front.png", {"x": 1500.0, "y": 100.0, "scale": 0.05}, {"blend": mode})]}
		var image := await _show(shot, 0.5, textures)
		if image:
			_check(_near(image, Vector2i(960, 540), expected, 0.07), "窓の%s（%s）" % [mode, image.get_pixel(960, 540)])
			_check(_near(image, Vector2i(400, 250), expected, 0.07), "立ち絵の%s（%s）" % [mode, image.get_pixel(400, 250)])
			_check(_near(image, Vector2i(1540, 120), expected, 0.07), "背景の%s（%s）" % [mode, image.get_pixel(1540, 120)])
			_check(_near(image, Vector2i(300, 800), GREY, 0.04), "合成の外は元の色（%s）" % mode)
	# テキストの加算：白い文字は灰色の上で白のまま、透明な所は灰色のまま。
	var lit := {"duration": 2.0, "layer_order": "free", "tracks": [base, _text("line", 2, {"color": "#666666ff"})]}
	lit.tracks[1].blend = "add"
	var image := await _show(lit, 0.5, textures)
	if image:
		var brighter := _bounds(image, func(c: Color) -> bool: return c.r > 0.7)
		_check(brighter.has_area(), "テキストの加算で文字の所が明るくなる")
		_check(_near(image, Vector2i(300, 800), GREY, 0.04), "テキストの加算でも文字の外は元の色")


# Z：奥へ置くと小さく見える（1024 / (1024 + Z)、画面中央が基準）。X軸回転は縦が縮む。
# 一枚絵の立ち絵は X・Y が絵の中央。足元を (960, 640) に置いていた 200px の絵と同じ所（中央 (960, 540)）に置く。
func _depth_and_tilt() -> void:
	var textures := {"red.png": _square(200, 200, Color.RED)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [_portrait("a", 1, "red.png", 960, 540)]}
	shot.tracks[0].properties.z = 1024.0
	var image := await _show(shot, 0.5, textures)
	if image:
		# 絵の中央 (960, 540) は画面中央なので動かず、大きさは 100：y は 490〜590（足元は 590）。
		_check(_near(image, Vector2i(960, 560), Color.RED) and _near(image, Vector2i(960, 600), BACKDROP)
			and _near(image, Vector2i(1030, 560), BACKDROP), "Z=1024 で半分の大きさ")
	shot.tracks[0].properties = {"x": 960.0, "y": 540.0, "scale": 1.0, "rotation_x": 60.0}
	image = await _show(shot, 0.5, textures)
	if image:
		# 絵の中央を通る横の軸で倒すので、縦は中央 540 のまわりで 100 に縮む：y は 490〜590。
		_check(_near(image, Vector2i(1040, 560), Color.RED) and _near(image, Vector2i(960, 480), BACKDROP)
			and _near(image, Vector2i(960, 600), BACKDROP),
			"X軸回転60度で縦が半分（平行投影、未確認）")
	shot.tracks[0].properties = {"x": 960.0, "y": 540.0, "scale": 1.0, "rotation_y": 60.0}
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(1000, 450), Color.RED) and _near(image, Vector2i(1030, 450), BACKDROP),
			"Y軸回転60度で横が半分")


# グループ制御は標準描画の外側から重なる。
func _group_on_top() -> void:
	var textures := {"red.png": _square(100, 100, Color.RED)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "group", "kind": Cuts.GROUP_CONTROL, "layer": 1, "start": 0.0, "end": 2.0, "properties": {"x": 200.0}},
		# 一枚絵の立ち絵は X・Y が絵の中央。足元を (760, 600) に置いていた 100px の絵と同じ所に置く。
		_portrait("a", 2, "red.png", 760, 550, {"properties": {"x": 760.0, "y": 550.0, "scale": 1.0, "center_x": 50.0}}),
		_window("box", 3, "#ff0000ff", {"x": 560.0, "y": 800.0, "width": 200.0, "rotation": 90.0})]}
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.portraits[0].pose.x == 960.0 and pose.portraits[0].pose.has("draw_transform"), "立ち絵は位置と行列の両方")
	var image := await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(880, 550), Color.RED) and _near(image, Vector2i(940, 550), Color.RED)
			and _near(image, Vector2i(980, 550), BACKDROP),
			"中心をずらした立ち絵をグループで動かす")
		_check(_near(image, Vector2i(860, 780), Color.RED) and _near(image, Vector2i(700, 850), BACKDROP),
			"回した窓をグループで動かす")


# 保存（JSON）に書いて読み直しても、項目と合成モードが残り、同じ行列になる。
func _round_trip() -> void:
	var values := {"x": 300.0, "y": 400.0, "z": 120.0, "center_x": 12.5, "center_y": -8.0, "center_z": 30.0,
		"rotation_x": 20.0, "rotation_y": -35.0, "rotation": 45.0, "scale": 1.5, "aspect": -20.0, "opacity": 0.6}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_portrait("a", 1, "a.png", 0, 0, {"properties": values.duplicate(), "blend": "subtract"}),
		_text("b", 2, values.duplicate()),
		_window("c", 3, "#ffffffff", values.duplicate(), {"blend": "multiply"})]}
	shot.tracks[1].keys = {"rotation_y": [[0.0, 0.0, "linear"], [1.0, 90.0]], "aspect": [[0.0, 10.0]]}
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(loaded).is_empty(), "読み直した作品は正しい（%s）" % Cuts.validate(loaded))
	_check(loaded.tracks[0].properties == shot.tracks[0].properties and loaded.tracks[0].blend == "subtract"
		and loaded.tracks[2].blend == "multiply", "項目と合成モードが残る")
	var a := Cuts.sample(shot, 0.5)
	var b := Cuts.sample(loaded, 0.5)
	_check(Cuts.draw_transform(a.portraits[0].pose).is_equal_approx(Cuts.draw_transform(b.portraits[0].pose))
		and Transform2D(a.texts[0].group_transform).is_equal_approx(b.texts[0].group_transform)
		and Transform2D(a.message_windows[0].group_transform).is_equal_approx(b.message_windows[0].group_transform),
		"読み直しても同じ行列")
	var broken := loaded.duplicate(true)
	broken.tracks[1].properties.aspect = 150.0
	_check(not Cuts.validate(broken).is_empty(), "縦横比は −100〜100")
	broken = loaded.duplicate(true)
	broken.tracks[0].blend = "wrong"
	_check(not Cuts.validate(broken).is_empty(), "知らない合成モードは知らせる")


func _labels(board: Control) -> Array[String]:
	var rows := board.find_child("StoryPropertyRows", true, false) as Control
	var result: Array[String] = []
	if rows == null:
		return result
	for node: Node in rows.find_children("*", "", true, false):
		if node.name.begins_with("StoryPropertyLabel_"):
			result.append(String(node.name).trim_prefix("StoryPropertyLabel_"))
		elif node.name == &"StoryLayerBlend":
			result.append("blend")
	return result


# 編集画面：どの種類も標準描画の行が AviUtl2 の並びで出て、最後に合成モード。編集画面とゲームは同じ計算を使う。
func _rows() -> void:
	root.size = STAGE
	var child := {"duration": 2.0, "layer_order": "free", "tracks": []}
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [
		_background("back", 1, "", {"x": 0.0, "y": 0.0, "scale": 1.0}),
		_portrait("actor", 2, "", 960, 900),
		_text("words", 3),
		_window("box", 4, "#101828e8"),
		{"id": "nest", "kind": Cuts.COMPOSITION, "layer": 5, "start": 0.0, "end": 2.0, "shot": child},
		{"id": "dust", "kind": Cuts.PARTICLE, "layer": 6, "start": 0.0, "end": 2.0, "emitter": emitter, "properties": {}}]}
	_check(Cuts.validate(shot).is_empty(), "編集画面の作品は正しい（%s）" % Cuts.validate(shot))
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(shot)
	await process_frame
	var expected: Array = Cuts.STANDARD_DRAW_ORDER + ["blend"]
	for index in shot.tracks.size():
		board.select_track(index)
		await process_frame
		var labels := _labels(board)
		var drawn := labels.filter(func(prop: String) -> bool: return expected.has(prop))
		_check(drawn == expected and labels.slice(0, expected.size()) == expected,
			"%s の描画の行は AviUtl2 の並び（%s）" % [shot.tracks[index].kind, ",".join(labels.slice(0, 14))])
	# 透明度の欄は AviUtl2 と同じ向き。欄に 30 を入れると不透明度 0.7 で保存する。
	board.select_track(3)
	await process_frame
	var opacity := board.find_child("StoryPropertyValue_opacity", true, false) as Range
	_check(opacity != null and is_equal_approx(opacity.value, 0.0), "窓の透明度は既定で0")
	if opacity:
		opacity.value = 30.0
		_check(is_equal_approx(float(board.shot.tracks[3].properties.opacity), 0.7), "透明度30は不透明度0.7で保存する")
	var caption := board.find_child("StoryPropertyLabel_opacity", true, false) as Button
	_check(caption != null and caption.text == "透明度", "行の名前は透明度")
	# 合成モードの行で選ぶと帯に保存する。
	var picker := board.find_child("StoryLayerBlend", true, false) as OptionButton
	if _check_value(picker != null, "窓にも合成モードの行がある"):
		var at := Cuts.LAYER_BLENDS.keys().find("add")
		picker.select(at)
		picker.item_selected.emit(at)
		_check(board.shot.tracks[3].get("blend") == "add", "合成モードを帯に保存する")
	# 編集画面の下見とゲームは同じ計算（Cuts.sample）と同じ描き方（cutscene_canvas）を通る。
	board.shot.tracks[2].properties.rotation = 30.0
	board.shot.tracks[1].properties.center_x = 10.0
	board._canvas.present(board.shot)
	board._canvas.seek(0.5)
	_canvas.present(board.shot)
	_canvas.seek(0.5)
	var edited: Dictionary = board._canvas._pose
	var played: Dictionary = _canvas._pose
	_check(Cuts.draw_transform(edited.portraits[0].pose) == Cuts.draw_transform(played.portraits[0].pose)
		and Cuts.draw_transform(played.portraits[0].pose) != Transform2D.IDENTITY
		and edited.texts[0].group_transform == played.texts[0].group_transform, "編集画面とゲームで同じ行列")
	board.free()
	await process_frame


func _check_value(ok: bool, label: String) -> bool:
	_check(ok, label)
	return ok
