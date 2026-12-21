# #1563 O1・O2：物の見出しの切り替え（上のオブジェクトでクリッピング・カメラ制御の対象・グループ制御の対象）と、
# グループ制御の物を、実際に描いた画素で確かめる。編集画面での保存と、元に戻す操作も確かめる。
# 画素の試験は xvfb-run で動かす（headless では描画されないので、計算だけ確かめる）。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Blank := preload("res://scripts/strategy/cutscene_blank_menu.gd")
const STAGE := Vector2i(1920, 1080)
const BACKDROP := Color("#10171f")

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
	await _clipping()
	await _camera_target()
	await _group_control()
	await _group_text()
	_round_trip()
	await _editor()
	print("見出しの切り替えとグループ制御　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 単色の四角。half が真なら左半分だけ不透明にする。
func _square(width: int, height: int, color: Color, half := false) -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(0, 0, width / 2 if half else width, height), color)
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


func _near(image: Image, point: Vector2i, color: Color, tolerance := 0.06) -> bool:
	var pixel := image.get_pixelv(point)
	return absf(pixel.r - color.r) <= tolerance and absf(pixel.g - color.g) <= tolerance and absf(pixel.b - color.b) <= tolerance


# 一枚絵の立ち絵は AviUtl2 の画像ファイルと同じく X・Y が絵の中央。下の試験は、前に足元で置いていた所と
# 同じ所に絵が来るよう、y を足元から「絵の高さ÷2」だけ上げて渡す。
func _portrait(id: String, layer: int, source: String, x: float, y: float, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": "portrait", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": y, "scale": 1.0}}
	track.merge(extra, true)
	return track


# 上のオブジェクトでクリッピング：土台の不透明な所だけに描く。土台は今まで通り見える。
func _clipping() -> void:
	var textures := {"base.png": _square(200, 200, Color.BLUE, true), "red.png": _square(400, 400, Color.RED),
		"green.png": _square(400, 400, Color.GREEN)}
	var upper := {"heading": {"camera": false, "link": true, "light": false, "upper": true}}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_portrait("base", 1, "base.png", 960, 640 - 100),
		_portrait("clip", 2, "red.png", 960, 740 - 200, upper)]}
	_check(Cuts.validate(shot).is_empty(), "見出しの切り替えを保存した作品は正しい")
	var image := await _show(shot, 0.5, textures)
	_check(_canvas._upper_base_of == {"clip": "base"}, "1つ上の段の物を土台にする")
	if image:
		_check(_near(image, Vector2i(900, 500), Color.RED), "土台の不透明な所に描く")
		_check(_near(image, Vector2i(1000, 500), BACKDROP), "土台の透明な所には描かない")
		_check(_near(image, Vector2i(800, 400), BACKDROP), "土台の外には描かない")
	# 切り替えを外すと普通に描く。
	shot.tracks[1].erase("heading")
	image = await _show(shot, 0.5, textures)
	_check(_canvas._upper_runs.is_empty(), "切り替えなしでは組にしない")
	if image:
		_check(_near(image, Vector2i(1000, 500), Color.RED) and _near(image, Vector2i(800, 400), Color.RED), "切り替えなしは普通に描く")
	# 続けて切り替えた段は同じ土台を使い、後の段ほど手前に描く。
	shot.tracks[1].merge(upper, true)
	shot.tracks.append(_portrait("chain", 3, "green.png", 960, 590 - 200, upper.duplicate(true)))
	image = await _show(shot, 0.5, textures)
	_check(_canvas._upper_base_of == {"clip": "base", "chain": "base"}, "続けた段は同じ土台")
	if image:
		_check(_near(image, Vector2i(900, 520), Color.GREEN) and _near(image, Vector2i(900, 620), Color.RED), "土台の中で段の順に重ねる")
		_check(_near(image, Vector2i(1000, 520), BACKDROP), "続けた段も土台の外は描かない")
	# 背景を土台にする。背景は左上が座標で、絵の大きさは画面×拡大率。
	var background := {"id": "window", "kind": "background", "layer": 1, "source": "base.png", "start": 0.0, "end": 2.0,
		"properties": {"x": 760.0, "y": 340.0, "scale": 0.25}}
	shot.tracks = [background, _portrait("inside", 2, "red.png", 960, 800 - 200, upper.duplicate(true))]
	image = await _show(shot, 0.5, textures)
	_check(_canvas._upper_base_of == {"inside": "window"}, "背景を土台にできる")
	if image:
		_check(_near(image, Vector2i(800, 400), Color.RED), "背景の不透明な所に描く")
		_check(_near(image, Vector2i(1100, 400), BACKDROP), "背景の透明な所には描かない")
		_check(_near(image, Vector2i(700, 400), BACKDROP), "背景の外には描かない")
	# 1つ上の段が空いていると、普通に描く（未確認：AviUtl2 で何も描かないかは実機で確かめる）。
	shot.tracks[1].layer = 3
	image = await _show(shot, 0.5, textures)
	_check(_canvas._upper_runs.is_empty(), "1つ上が空なら組にしない")


# カメラ制御の対象を外した物は、カメラを掛けずに描く。
func _camera_target() -> void:
	var textures := {"red.png": _square(100, 100, Color.RED)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "camera", "kind": "camera", "layer": 1, "start": 0.0, "end": 2.0, "properties": {"x": 1160.0, "y": 540.0, "zoom": 1.0}},
		_portrait("actor", 2, "red.png", 960, 600 - 50)]}
	var image := await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(760, 550), Color.RED) and _near(image, Vector2i(960, 550), BACKDROP), "対象の物はカメラで動く")
	shot.tracks[1].heading = {"camera": false, "link": true, "light": false, "upper": false}
	image = await _show(shot, 0.5, textures)
	_check(not _canvas._follows_camera(_canvas._pose.portraits[0]), "切り替えを外すとカメラに従わない")
	if image:
		_check(_near(image, Vector2i(960, 550), Color.RED) and _near(image, Vector2i(760, 550), BACKDROP), "対象外の物は画面に固定")
	# 背景も同じ。
	shot.tracks[1] = {"id": "back", "kind": "background", "layer": 2, "source": "red.png", "start": 0.0, "end": 2.0,
		"properties": {"x": 900.0, "y": 500.0, "scale": 0.05}, "heading": {"camera": false, "link": true, "light": false, "upper": false}}
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(940, 520), Color.RED) and _near(image, Vector2i(740, 520), BACKDROP), "対象外の背景は画面に固定")


func _group(layer: int, properties: Dictionary, start := 0.0, end := 1.0) -> Dictionary:
	return {"id": "group%d" % layer, "kind": Cuts.GROUP_CONTROL, "layer": layer, "start": start, "end": end, "properties": properties}


# グループ制御：下の段の物に位置・拡大率・回転・透明度を重ねる。時間と対象レイヤー数の範囲だけで効く。
func _group_control() -> void:
	var textures := {"red.png": _square(60, 60, Color.RED), "green.png": _square(60, 60, Color.GREEN),
		"blue.png": _square(60, 60, Color.BLUE)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_group(1, {"x": 200.0, "layers": 2.0}),
		_portrait("a", 2, "red.png", 400, 300 - 30),
		_portrait("b", 3, "green.png", 400, 500 - 30, {"heading": {"camera": true, "link": false, "light": false, "upper": false}}),
		_portrait("c", 4, "blue.png", 400, 700 - 30)]}
	_check(Cuts.validate(shot).is_empty(), "グループ制御の帯は正しい")
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.portraits[0].pose.x == 600.0 and pose.portraits[1].pose.x == 400.0 and pose.portraits[2].pose.x == 400.0,
		"範囲の物だけ動き、対象外と範囲外は動かない")
	_check(Cuts.sample(shot, 1.5).portraits[0].pose.x == 400.0, "帯の時間の外では効かない")
	var image := await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(600, 270), Color.RED) and _near(image, Vector2i(400, 270), BACKDROP), "下の段を動かす")
		_check(_near(image, Vector2i(400, 470), Color.GREEN), "グループ制御の対象を外した物は動かない")
		_check(_near(image, Vector2i(400, 670), Color.BLUE), "対象レイヤー数の外は動かない")
	image = await _show(shot, 1.5, textures)
	if image:
		_check(_near(image, Vector2i(400, 270), Color.RED) and _near(image, Vector2i(600, 270), BACKDROP), "時間の外では元の位置")
	# 0 は下のレイヤー全て。
	shot.tracks[0].properties.layers = 0.0
	_check(Cuts.sample(shot, 0.5).portraits[2].pose.x == 600.0, "対象レイヤー数0は下の段すべて")
	# 拡大率と透明度は画面の中央を原点に、グループの位置を中心に掛ける。
	shot.tracks = [_group(1, {"scale": 2.0, "opacity": 0.5}), _portrait("a", 2, "red.png", 960, 590 - 30)]
	pose = Cuts.sample(shot, 0.5)
	var moved: Dictionary = pose.portraits[0].pose
	# 絵の中央 560 は画面中央 540 から 20 下 → 2倍で 40 下（580）。足元は前と同じ 640。
	_check(is_equal_approx(moved.y, 580.0) and is_equal_approx(moved.scale, 2.0) and is_equal_approx(moved.opacity, 0.5), "拡大率と透明度を重ねる")
	image = await _show(shot, 0.5, textures)
	if image:
		var half := BACKDROP.lerp(Color.RED, 0.5)
		_check(_near(image, Vector2i(910, 630), half, 0.08) and _near(image, Vector2i(1010, 530), half, 0.08), "2倍の大きさで半透明")
		_check(_near(image, Vector2i(890, 630), BACKDROP), "拡大した外側は描かない")
	# 回転：右回りに90度。
	shot.tracks[0].properties = {"rotation": 90.0}
	pose = Cuts.sample(shot, 0.5)
	moved = pose.portraits[0].pose
	# 絵の中央 (960, 560) は画面中央の 20 下 → 右回りに90度で 20 左（940, 540）。
	_check(is_equal_approx(moved.x, 940.0) and is_equal_approx(moved.y, 540.0) and is_equal_approx(moved.rotation, 90.0), "回転は位置と向きの両方")
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(940, 540), Color.RED) and _near(image, Vector2i(960, 590), BACKDROP), "回した位置に描く")
	# 入れ子：外側の範囲の中に内側のグループ制御があると、両方が重なる。
	shot.tracks = [_group(1, {"x": 100.0}), _group(2, {"x": 50.0, "layers": 1.0}),
		_portrait("a", 3, "red.png", 400, 300 - 30), _portrait("b", 4, "green.png", 400, 500 - 30)]
	pose = Cuts.sample(shot, 0.5)
	_check(pose.portraits[0].pose.x == 550.0 and pose.portraits[1].pose.x == 500.0, "入れ子のグループ制御は重なる")
	shot.tracks[0].properties = {"scale": 2.0}
	shot.tracks[2].properties.x = 1000.0
	shot.tracks[2].properties.y = 600.0 - 30.0
	pose = Cuts.sample(shot, 0.5)
	# 内側で +50、外側で中央から2倍：960 + (1000 + 50 - 960) * 2 = 1140、540 + (570 - 540) * 2 = 600（絵の中央）。
	_check(is_equal_approx(pose.portraits[0].pose.x, 1140.0) and is_equal_approx(pose.portraits[0].pose.y, 600.0)
		and is_equal_approx(pose.portraits[0].pose.scale, 2.0), "内側の移動に外側の拡大が掛かる")
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(1090, 550), Color.RED) and _near(image, Vector2i(1190, 650), Color.RED)
			and _near(image, Vector2i(1070, 600), BACKDROP), "入れ子の結果を描く")
	# 背景も中心を基準に動かす。
	shot.tracks = [_group(1, {"x": 100.0, "scale": 0.5}), {"id": "back", "kind": "background", "layer": 2, "source": "red.png",
		"start": 0.0, "end": 2.0, "properties": {"x": 0.0, "y": 0.0, "scale": 0.5}}]
	moved = Cuts.sample(shot, 0.5).backgrounds[0].pose
	_check(is_equal_approx(moved.scale, 0.25) and is_equal_approx(moved.x, 1060.0 - 960.0 * 0.25 - 240.0) \
		and is_equal_approx(moved.y, 540.0 - 135.0 - 135.0), "背景は絵の中心を動かす")


# テキストは描くときの行列で動かす。
func _group_text() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_group(1, {"x": 300.0}),
		{"id": "line", "kind": "text", "layer": 2, "start": 0.0, "end": 2.0,
			"properties": {"text": "■■■■", "x": 960.0, "y": 540.0, "color": "#ffffffff", "outline_size": 0.0}}]}
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.texts[0].group_transform == Transform2D(0.0, Vector2(300, 0)) and pose.texts[0].pose.x == 960.0, "テキストは行列で動かす")
	var moved := await _show(shot, 0.5, {})
	var still := await _show(shot, 1.5, {})
	if moved and still:
		var shift := _bright_center(moved) - _bright_center(still)
		_check(absf(shift - 300.0) < 2.0, "テキストを描く位置が動く（%.1f px）" % shift)


func _bright_center(image: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(440, 600, 2):
		for x in range(0, STAGE.x, 2):
			if image.get_pixel(x, y).r > 0.8:
				total += x
				count += 1
	return total / maxi(1, count)


# 保存形式（JSON）に書いて読み直しても、切り替えとグループ制御が残る。
func _round_trip() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_group(1, {"x": 12.5, "y": -3.0, "z": 40.0, "scale": 1.5, "opacity": 0.75, "rotation": 30.0, "layers": 2.0}),
		_portrait("base", 2, "a.png", 0, 0, {"heading": {"camera": false, "link": false, "light": false, "upper": false}}),
		_portrait("clip", 3, "b.png", 0, 0, {"heading": {"camera": false, "link": true, "light": false, "upper": true}})]}
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(loaded).is_empty(), "読み直した作品は正しい")
	_check(Cuts.heading_flags(loaded.tracks[1]) == shot.tracks[1].heading and Cuts.heading_flags(loaded.tracks[2]).upper, "切り替えが残る")
	_check(loaded.tracks[0].properties == shot.tracks[0].properties, "グループ制御の値が残る")
	_check(Cuts.sample(loaded, 0.5).portraits[1].pose == Cuts.sample(shot, 0.5).portraits[1].pose, "読み直しても同じ位置")
	var broken := loaded.duplicate(true)
	broken.tracks[1].heading = {"camera": "yes"}
	_check(not Cuts.validate(broken).is_empty(), "壊れた切り替えは知らせる")
	broken = loaded.duplicate(true)
	broken.tracks[0].properties.layers = 1.5
	_check(not Cuts.validate(broken).is_empty(), "対象レイヤー数は整数")


# 編集画面：見出しを押すと作品に保存され、元に戻すと消える。グループ制御を右クリックから置ける。
func _editor() -> void:
	root.size = STAGE
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "base", "kind": "portrait", "layer": 1, "source": "", "start": 0.0, "end": 4.0, "properties": {}},
		{"id": "clip", "kind": "portrait", "layer": 2, "source": "", "start": 0.0, "end": 4.0, "properties": {}}]})
	await process_frame
	board.select_track(1)
	await process_frame
	board._inspector.toggle_heading("upper")
	var track: Dictionary = board.shot.tracks[1]
	_check(track.get("heading", {}) == {"camera": false, "link": true, "light": false, "upper": true}, "押すと作品に保存する")
	_check(board.is_edit_dirty() and board.can_undo_edit(), "保存が必要な変更として履歴に入る")
	_check(board._canvas.shot.tracks[1].has("heading"), "下見にも渡す")
	board.undo_edit()
	_check(not board.shot.tracks[1].has("heading"), "元に戻すと消える")
	board.redo_edit()
	_check(board.shot.tracks[1].has("heading"), "やり直すと戻る")
	board._inspector.toggle_heading("camera")
	_check(not board.shot.tracks[1].has("heading"), "既定に戻すと保存しない")
	var menu := Blank.build(board, 3, 1.0, true)
	var media := _sub(menu, Blank.MEDIA)
	var control := _sub(media, "オブジェクト制御")
	var index := _index(control, "グループ制御")
	_check(index >= 0 and not control.is_item_disabled(index), "グループ制御を置ける")
	if index >= 0:
		control.index_pressed.emit(index)
	var added: Dictionary = board._current()
	_check(added.get("kind") == Cuts.GROUP_CONTROL and added.layer == 3, "右クリックした段に置く")
	_check(board._property_rows.has("layers") and board._property_rows.has("scale") and board._property_rows.has("z"), "設定の項目")
	menu.free()
	board.free()
	await process_frame


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	var index := _index(parent, label)
	return parent.get_item_submenu_node(index) if index >= 0 else null


func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1
