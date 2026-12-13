# #1563 O2：時間制御(オブジェクト) と 画像合成(オブジェクト) を確かめる。
# 時刻の決め方・範囲・描く順は計算で、まとめた絵とグループ制御は実際に描いた画素で確かめる。
# 画素の試験は xvfb-run で動かす（headless では描画されないので、計算だけ確かめる）。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Control2 := preload("res://scripts/strategy/cutscene_object_control.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Blank := preload("res://scripts/strategy/cutscene_blank_menu.gd")
const STAGE := Vector2i(1920, 1080)
const BACKDROP := Color("#10171f")
const TIME := Cuts.TIME_CONTROL_OBJECT
const COMPOSITE := Cuts.IMAGE_COMPOSITE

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
	_time_position()
	_time_range()
	_time_drop_and_repeat()
	_time_exempt()
	await _time_pixels()
	_composite_range()
	await _composite_pixels()
	_round_trip()
	await _editor()
	print("時間制御(オブジェクト)と画像合成(オブジェクト)　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _near(a: float, b: float, limit := 0.01) -> bool:
	return absf(a - b) <= limit


func _square(width: int, height: int, color: Color) -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(color)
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


# X が 0 秒で 0、2 秒で 200 へ直線で動く立ち絵（1 秒で 100 px 進むので、見せている時刻がそのまま分かる）。
func _walker(id: String, layer: int, source := "red.png", y := 300.0) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": {"x": 400.0, "y": y, "scale": 1.0}, "keys": {"x": [[0.0, 400.0], [2.0, 600.0]]}}


func _time(layer: int, position_keys: Array, properties := {}, start := 0.0, end := 2.0) -> Dictionary:
	var track := {"id": "time%d" % layer, "kind": TIME, "layer": layer, "start": start, "end": end,
		"properties": properties, "keys": {}}
	if not position_keys.is_empty():
		track.keys.position = position_keys
	return track


func _x(shot: Dictionary, at: float, index := 0) -> float:
	var portraits: Array = Cuts.sample(shot, at).portraits
	return float(portraits[index].pose.x) if index < portraits.size() else NAN


# 位置：0→長さで普通の速さ、一定で止まる、半分の傾きでスロー。物の区間の外では効かない。
func _time_position() -> void:
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [
		_time(1, [[0.0, 0.0, "linear"], [2.0, 120.0]]), _walker("a", 2)]}
	_check(Cuts.validate(shot).is_empty(), "時間制御の帯は正しい")
	_check(_near(_x(shot, 0.5), 450.0) and _near(_x(shot, 1.5), 550.0), "0→長さの直線移動は普通の速さ")
	shot.tracks[0] = _time(1, [], {"position": 30.0})
	_check(_near(_x(shot, 0.2), 450.0) and _near(_x(shot, 1.5), 450.0), "位置が一定ならその時刻（30フレーム＝0.5秒）で止まる")
	shot.tracks[0] = _time(1, [[0.0, 0.0, "linear"], [2.0, 60.0]])
	_check(_near(_x(shot, 1.0), 450.0) and _near(_x(shot, 2.0 - 0.001), 500.0, 0.1), "半分の傾きでスロー（1秒で0.5秒ぶん進む）")
	shot.tracks[0] = _time(1, [], {"position": 30.0}, 0.0, 1.0)
	_check(_near(_x(shot, 0.8), 450.0) and _near(_x(shot, 1.5), 550.0), "物の区間の外では元の時刻")
	# 途中から始まる時間制御：位置は時間制御の物の頭から数える。
	shot.tracks[0] = _time(1, [], {"position": 0.0}, 1.0, 2.0)
	_check(_near(_x(shot, 1.6), 500.0) and _near(_x(shot, 0.5), 450.0), "位置は時間制御の物の頭から数える")
	# 見せる時刻が下の物の区間の外なら、その物は出ない。
	shot.tracks[1].start = 1.0
	shot.tracks[1].keys.x = [[0.0, 500.0], [1.0, 600.0]]
	shot.tracks[0] = _time(1, [], {"position": 0.0}, 0.0, 2.0)
	_check(Cuts.sample(shot, 1.5).portraits.is_empty(), "見せる時刻が下の物より前なら出ない")
	# 入れ子：上の時間制御で半分、その下の時間制御でさらに半分。
	shot.tracks = [_time(1, [[0.0, 0.0, "linear"], [4.0, 120.0]], {}, 0.0, 4.0),
		_time(2, [[0.0, 0.0, "linear"], [4.0, 120.0]], {}, 0.0, 4.0), _walker("a", 3)]
	_check(_near(_x(shot, 2.0), 450.0), "時間制御の中の時間制御は重なる（4分の1の速さ）")


# 対象レイヤー数で範囲を決める。0 は下の段すべて。
func _time_range() -> void:
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [
		_time(1, [], {"position": 30.0, "layers": 1.0}), _walker("a", 2), _walker("b", 3, "red.png", 500.0)]}
	_check(_near(_x(shot, 1.5, 0), 450.0) and _near(_x(shot, 1.5, 1), 550.0), "対象レイヤー数の中だけ時刻が変わる")
	shot.tracks[0].properties.layers = 0.0
	_check(_near(_x(shot, 1.5, 1), 450.0), "対象レイヤー数0は下の段すべて")
	# 上の段には効かない。
	shot.tracks[0].layer = 3
	shot.tracks[2].layer = 1
	_check(_near(_x(shot, 1.5, 1), 550.0) and _near(_x(shot, 1.5, 0), 550.0), "上の段には効かない")
	# 範囲にあるグループ制御も変えた時刻で読む。
	shot.tracks = [_time(1, [], {"position": 30.0}),
		{"id": "group", "kind": Cuts.GROUP_CONTROL, "layer": 2, "start": 0.0, "end": 2.0, "properties": {},
			"keys": {"x": [[0.0, 0.0], [2.0, 200.0]]}},
		{"id": "a", "kind": "portrait", "layer": 3, "source": "red.png", "start": 0.0, "end": 2.0, "properties": {"x": 400.0, "y": 300.0}}]
	_check(_near(_x(shot, 1.5), 450.0), "範囲のグループ制御も同じ時刻で動く")


# コマ落ち：N フレームごとにしか進まない。繰り返し：位置の範囲を普通の速さでくり返す。
func _time_drop_and_repeat() -> void:
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [
		_time(1, [[0.0, 0.0, "linear"], [2.0, 120.0]], {"frame_drop": 6.0}), _walker("a", 2)]}
	_check(_near(_x(shot, 0.09), 400.0) and _near(_x(shot, 0.11), 410.0) and _near(_x(shot, 0.19), 410.0),
		"コマ落ち6は6フレームずつ進む")
	shot.tracks[0].properties.frame_drop = 1.0
	_check(_near(_x(shot, 0.09), 409.0), "コマ落ち1は普通に進む")
	shot.tracks[0] = _time(1, [[0.0, 0.0, "linear"], [2.0, 30.0]], {"repeat": 1.0})
	_check(_near(_x(shot, 0.25), 425.0) and _near(_x(shot, 0.75), 425.0) and _near(_x(shot, 1.25), 425.0),
		"繰り返しは位置の範囲（0〜30フレーム）を普通の速さでくり返す")
	shot.tracks[0].properties.repeat = 0.0
	_check(_near(_x(shot, 1.0), 425.0), "繰り返しを外すと範囲を物の長さに引き伸ばす")


# 音と台詞は時間制御の範囲でも親の時刻のまま。
func _time_exempt() -> void:
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [
		_time(1, [], {"position": 0.0}),
		{"id": "voice", "kind": "audio", "layer": 2, "source": "a.ogg", "start": 0.0, "end": 3.0, "properties": {}},
		{"id": "line", "kind": "text", "layer": 3, "start": 0.0, "end": 3.0, "speaker": "語り手",
			"properties": {"text": "こんにちは", "reveal_speed": 10.0}}]}
	var pose := Cuts.sample(shot, 1.0)
	_check(pose.audio.size() == 1 and _near(float(pose.audio[0].offset), 1.0), "音は時間制御を受けない")
	_check(pose.texts.size() == 1 and _near(float(pose.texts[0].offset), 1.0), "台詞は時間制御を受けない")


func _time_pixels() -> void:
	var textures := {"red.png": _square(60, 60, Color.RED)}
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [_time(1, [], {"position": 30.0}), _walker("a", 2)]}
	var image := await _show(shot, 1.5, textures)
	if image:
		_check(_pixel(image, Vector2i(450, 270), Color.RED) and _pixel(image, Vector2i(550, 270), BACKDROP),
			"描いた絵も止めた時刻の位置")


func _composite(layer: int, properties := {}, end := 2.0) -> Dictionary:
	return {"id": "comp%d" % layer, "kind": COMPOSITE, "layer": layer, "start": 0.0, "end": end, "properties": properties}


func _still(id: String, layer: int, source: String, x: float, y: float, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": "portrait", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": y, "scale": 1.0}}
	track.merge(extra, true)
	return track


# 範囲（対象レイヤー数・下の画像合成の直前まで）と、描く順（範囲の最下位の段）。
func _composite_range() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "back", "kind": "background", "layer": 1, "source": "bg.png", "start": 0.0, "end": 2.0, "properties": {}},
		_composite(2, {"layers": 2.0}), _still("a", 3, "red.png", 400, 300), _still("b", 4, "green.png", 400, 500),
		_still("c", 5, "blue.png", 400, 700)]}
	_check(Cuts.validate(shot).is_empty(), "画像合成の帯は正しい")
	var pose := Cuts.sample(shot, 0.5)
	_check(pose.portraits.size() == 1 and pose.portraits[0].id == "c", "範囲の物は親では描かない")
	_check(pose.compositions.size() == 1 and pose.compositions[0].id == "comp2", "まとめた絵を1枚足す")
	var inner: Dictionary = pose.compositions[0].shot
	_check(inner.tracks.map(func(t: Dictionary) -> String: return t.id) == ["a", "b"], "まとめる中身は範囲の対象だけ")
	_check(pose.order.map(func(o: Dictionary) -> String: return o.id) == ["back", "comp2", "c"], "範囲の最下位の段の位置で描く")
	# 対象を外した物は、範囲の中でも親で描く。
	shot.tracks[3].heading = {Control2.COMPOSITE_TARGET_FLAG: false}
	pose = Cuts.sample(shot, 0.5)
	_check(pose.portraits.map(func(p: Dictionary) -> String: return p.id) == ["b", "c"], "画像合成の対象を外した物は親で描く")
	_check(pose.order.map(func(o: Dictionary) -> String: return o.id) == ["back", "b", "comp2", "c"], "外した物があっても最下位の段に置く")
	shot.tracks[3].erase("heading")
	# 0 は下すべて。ただし下に画像合成があればその直前まで。
	shot.tracks[1].properties.layers = 0.0
	shot.tracks[3] = _composite(4)
	shot.tracks.append(_still("d", 6, "green.png", 400, 500))
	pose = Cuts.sample(shot, 0.5)
	_check(pose.compositions.size() == 2, "画像合成を2つ置ける")
	_check(pose.compositions[0].shot.tracks.map(func(t: Dictionary) -> String: return t.id) == ["a"], "下の画像合成の直前まで")
	_check(pose.compositions[1].shot.tracks.map(func(t: Dictionary) -> String: return t.id) == ["c", "d"], "下の画像合成は残りの段")
	# 区間の外ではまとめない。
	shot.tracks[1].end = 0.4
	pose = Cuts.sample(shot, 0.5)
	_check(pose.portraits.map(func(p: Dictionary) -> String: return p.id) == ["a"], "画像合成の区間の外では普通に描く")
	# 上のグループ制御は、まとめた絵に効き、中の物には効かない。
	shot = {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "group", "kind": Cuts.GROUP_CONTROL, "layer": 1, "start": 0.0, "end": 2.0, "properties": {"x": 200.0}},
		_composite(2), _still("a", 3, "red.png", 400, 300)]}
	pose = Cuts.sample(shot, 0.5)
	var placement: Transform2D = pose.compositions[0].placement
	_check(_near(placement.origin.x, 200.0) and _near(placement.origin.y, 0.0), "グループ制御はまとめた絵を動かす")
	var inside := Cuts.sample(pose.compositions[0].shot, 0.5)
	_check(_near(float(inside.portraits[0].pose.x), 400.0), "中の物にはグループ制御が掛からない")
	# 範囲の中のグループ制御は、中の物に効く。
	shot.tracks[0].layer = 3
	shot.tracks[2].layer = 4
	pose = Cuts.sample(shot, 0.5)
	inside = Cuts.sample(pose.compositions[0].shot, 0.5)
	_check(_near(pose.compositions[0].placement.origin.x, 0.0) and _near(float(inside.portraits[0].pose.x), 600.0),
		"範囲の中のグループ制御はまとめる前の物に効く")
	# 標準描画：X・Y は画面の中央が 0、透明度と合成モード。
	shot.tracks = [_composite(1, {"x": -100.0, "y": 50.0, "opacity": 0.5}), _still("a", 2, "red.png", 400, 300)]
	shot.tracks[0].blend = "add"
	_check(Cuts.validate(shot).is_empty(), "画像合成に合成モードを付けられる")
	pose = Cuts.sample(shot, 0.5)
	_check(_near(pose.compositions[0].placement.origin.x, -100.0) and _near(pose.compositions[0].placement.origin.y, 50.0)
		and _near(pose.compositions[0].opacity, 0.5) and pose.compositions[0].blend == "add", "標準描画の位置・透明度・合成モード")


func _composite_pixels() -> void:
	var textures := {"red.png": _square(60, 60, Color.RED), "green.png": _square(60, 60, Color.GREEN),
		"blue.png": _square(60, 60, Color.BLUE)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "group", "kind": Cuts.GROUP_CONTROL, "layer": 1, "start": 0.0, "end": 2.0, "properties": {"x": 200.0, "layers": 2.0}},
		_composite(2, {"layers": 1.0}), _still("a", 3, "red.png", 400, 300), _still("c", 4, "blue.png", 400, 700)]}
	var image := await _show(shot, 0.5, textures)
	if image:
		_check(_pixel(image, Vector2i(600, 270), Color.RED) and _pixel(image, Vector2i(400, 270), BACKDROP),
			"まとめた絵にグループ制御が効いて動く")
		_check(_pixel(image, Vector2i(400, 670), Color.BLUE), "範囲の外の物は普通に描く")
	# 透明度 50%：まとめた絵全体が半透明になる（重なった中の物どうしは不透明のまま重なる）。
	shot.tracks = [_composite(1, {"opacity": 0.5}), _still("a", 2, "red.png", 400, 300), _still("b", 3, "green.png", 430, 300)]
	image = await _show(shot, 0.5, textures)
	if image:
		var half_red := BACKDROP.lerp(Color.RED, 0.5)
		var half_green := BACKDROP.lerp(Color.GREEN, 0.5)
		_check(_pixel(image, Vector2i(385, 270), half_red, 0.08), "まとめた絵の透明度（赤だけの所）")
		_check(_pixel(image, Vector2i(420, 270), half_green, 0.08), "重なった所は下の段（緑）だけが半透明で見える")


# 保存形式（JSON）に書いて読み直しても残る。壊れた値は知らせる。
func _round_trip() -> void:
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": [
		_time(1, [[0.0, 0.0, "linear"], [2.0, 60.0]], {"repeat": 1.0, "frame_drop": 3.0, "layers": 2.0}),
		_composite(2, {"x": 10.0, "layers": 1.0}), _still("a", 3, "a.png", 0, 0, {"heading": {Control2.COMPOSITE_TARGET_FLAG: false}})]}
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(loaded).is_empty(), "読み直した作品は正しい")
	_check(loaded.tracks[0].properties == shot.tracks[0].properties and loaded.tracks[1].properties == shot.tracks[1].properties,
		"時間制御と画像合成の値が残る")
	_check(not Control2.composite_target(loaded.tracks[2]), "画像合成の対象の切り替えが残る")
	var before: Dictionary = Cuts.sample(shot, 1.0).portraits[0].pose
	var after: Dictionary = Cuts.sample(loaded, 1.0).portraits[0].pose
	_check(_near(float(before.x), float(after.x)) and _near(float(before.y), float(after.y)), "読み直しても同じ結果")
	for broken_value: Array in [["layers", 1.5], ["repeat", 2.0], ["frame_drop", -1.0], ["position", -5.0]]:
		var broken := loaded.duplicate(true)
		broken.tracks[0].properties[broken_value[0]] = broken_value[1]
		_check(not Cuts.validate(broken).is_empty(), "壊れた値は知らせる（%s）" % broken_value[0])
	var minimal := {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "t", "kind": TIME, "layer": 1, "start": 0.0, "end": 2.0}, {"id": "c", "kind": COMPOSITE, "layer": 2, "start": 0.0, "end": 2.0}]}
	_check(Cuts.validate(minimal).is_empty(), "項目の無い帯も既定値で読む")
	_check(Cuts.settings_for(minimal.tracks[0]).keys() == ["position", "repeat", "frame_drop", "layers"], "時間制御の項目の並び")


# 編集画面：右クリックの「オブジェクト制御」から置ける。項目の欄が出る。
func _editor() -> void:
	root.size = STAGE
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "base", "kind": "portrait", "layer": 1, "source": "", "start": 0.0, "end": 4.0, "properties": {}}]})
	await process_frame
	for item: Array in [["時間制御(オブジェクト)", TIME, 3], ["画像合成(オブジェクト)", COMPOSITE, 4]]:
		var menu := Blank.build(board, item[2], 1.0, true)
		var control := _sub(_sub(menu, Blank.MEDIA), "オブジェクト制御")
		var index := _index(control, item[0])
		_check(index >= 0 and not control.is_item_disabled(index), "%sを置ける" % item[0])
		if index >= 0:
			control.index_pressed.emit(index)
		var added: Dictionary = board._current()
		_check(added.get("kind") == item[1] and added.get("layer") == item[2], "%sを右クリックした段に置く" % item[0])
		_check(board._property_rows.has("layers"), "%sの対象レイヤー数の欄" % item[0])
		if item[1] == TIME:
			var length := float(added.end) - float(added.start)
			_check(added.keys.get("position", []) == [[0.0, 0.0, "linear"], [length, snappedf(length * 60.0, 0.0001)]],
				"位置は置いた長さで0→長さ（普通の速さ）")
			_check(board._property_rows.has("position") and board._property_rows.has("repeat") and board._property_rows.has("frame_drop"),
				"位置・繰り返し・コマ落ちの欄")
			_check(Cuts.validate(board.shot).is_empty(), "置いた作品は正しい")
		else:
			_check(board._property_rows.has("x") and board._property_rows.has("opacity"), "画像合成の標準描画の欄")
		menu.free()
	board.undo_edit()
	_check(not board.shot.tracks.any(func(t: Dictionary) -> bool: return t.kind == COMPOSITE), "元に戻すと消える")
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
