# #1563 O2・O10：カメラ制御の物。置ける・項目・保存と読み込み・対象の範囲・透視（大きさと位置）・傾き・
# 奥行きの順に描く・右ドラッグで視点を変える（履歴1回）・右クリックだけなら値が変わらない、を確かめる。
# 画素の試験は xvfb-run で動かす（headless では描画されないので、計算だけ確かめる）。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Lens := preload("res://scripts/strategy/cutscene_camera_control.gd")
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
	_fields()
	_round_trip()
	_target_range()
	await _perspective()
	_tilt_and_view()
	await _depth_order()
	_combinations()
	_orbit_math()
	await _editor()
	print("カメラ制御　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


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


func _near(image: Image, point: Vector2i, color: Color, tolerance := 0.06) -> bool:
	var pixel := image.get_pixelv(point)
	return absf(pixel.r - color.r) <= tolerance and absf(pixel.g - color.g) <= tolerance and absf(pixel.b - color.b) <= tolerance


func _camera(layer: int, properties: Dictionary, start := 0.0, end := 1.0) -> Dictionary:
	return {"id": "camera%d" % layer, "kind": Cuts.CAMERA_CONTROL, "layer": layer, "start": start, "end": end,
		"properties": properties}


func _portrait(id: String, layer: int, source: String, x: float, y: float, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": "portrait", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": y, "scale": 1.0}}
	track.merge(extra, true)
	return track


# 立ち絵の足元（基準点）が、描くときの行列でどこへ写るか。
func _foot(frame: Dictionary) -> Vector2:
	return Cuts.draw_transform(frame.pose) * Vector2(frame.pose.x, frame.pose.y)


func _size(frame: Dictionary) -> float:
	return sqrt(absf(Cuts.draw_transform(frame.pose).determinant())) * float(frame.pose.scale)


func _close(a: Vector2, b: Vector2, tolerance := 0.05) -> bool:
	return a.distance_to(b) <= tolerance


# 項目の名前・並び・既定値。
func _fields() -> void:
	var names := []
	for prop: String in Lens.FIELDS:
		names.append(Lens.FIELDS[prop][0])
	_check(names == ["X", "Y", "Z", "目標X", "目標Y", "目標Z", "目標レイヤー", "焦点レイヤー", "傾き", "深度ぼけ", "視野角", "対象レイヤー数"],
		"項目の名前と並び")
	_check(Cuts.CHANNELS[Cuts.CAMERA_CONTROL].keys() == Lens.FIELDS.keys(), "既定値の並びが項目と同じ")
	_check(Cuts.KINDS.get(Cuts.CAMERA_CONTROL) == "カメラ制御", "種類の名前")
	_check(Cuts.no_key_channels(Cuts.CAMERA_CONTROL) == ["target_layer", "focus_layer", "layers"], "キーを打てない項目")
	var settings := Cuts.settings_for({"kind": Cuts.CAMERA_CONTROL})
	_check(settings.keys() == Lens.FIELDS.keys() and is_equal_approx(settings.z, -1024.0), "設定の欄に全部の項目")
	_check(is_equal_approx(Lens.focal(0.0), 1024.0) and absf(Lens.focal(55.6) - 1024.0) < 1.0, "視野角0は標準の焦点距離")


# 保存形式（JSON）に書いて読み直しても残る。足りない項目は既定値で読む。範囲外は知らせる。
func _round_trip() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {"x": 12.5, "y": -3.0, "z": -900.0, "target_x": 5.0, "target_y": 6.0, "target_z": 7.0,
			"target_layer": 3.0, "tilt": 15.0, "depth_blur": 20.0, "fov": 60.0, "layers": 2.0}),
		_portrait("a", 2, "a.png", 900, 600)]}
	shot.tracks[0].keys = {"z": [[0.0, -900.0, "linear"], [1.0, -2000.0, "linear"]]}
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(shot).is_empty() and Cuts.validate(loaded).is_empty(), "カメラ制御の帯は正しい")
	_check(loaded.tracks[0].properties == shot.tracks[0].properties and loaded.tracks[0].keys == shot.tracks[0].keys, "値とキーが残る")
	_check(Cuts.sample(loaded, 0.5).portraits[0].pose == Cuts.sample(shot, 0.5).portraits[0].pose, "読み直しても同じ描き方")
	var sparse := {"duration": 2.0, "tracks": [_camera(1, {"z": -2048.0})]}
	var pose := Cuts._track_pose(sparse.tracks[0], 0.0)
	_check(Cuts.validate(sparse).is_empty() and pose.layers == 0.0 and pose.target_z == 0.0 and pose.fov == 0.0, "足りない項目は既定値")
	for broken: Array in [["layers", 1.5], ["target_layer", 2.5], ["focus_layer", 1.5], ["fov", 200.0], ["x", "a"], ["depth_blur", -1.0]]:
		var copy := loaded.duplicate(true)
		copy.tracks[0].properties[broken[0]] = broken[1]
		_check(not Cuts.validate(copy).is_empty(), "壊れた値を知らせる（%s）" % broken[0])
	var keyed := loaded.duplicate(true)
	keyed.tracks[0].keys = {"layers": [[0.0, 1.0, "linear"]]}
	_check(Cuts.sample(keyed, 0.5).portraits.size() == 1, "読み込みで落ちない")


# 対象の範囲：時間・対象レイヤー数・下のカメラ制御・見出しの切り替え。
func _target_range() -> void:
	var far := {"z": -2048.0, "layers": 2.0}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, far),
		_portrait("a", 2, "a.png", 1160, 540),
		_portrait("b", 3, "b.png", 1160, 540, {"heading": {"camera": false, "link": true, "light": false, "upper": false}}),
		_portrait("c", 4, "c.png", 1160, 540)]}
	var pose := Cuts.sample(shot, 0.5)
	_check(_close(_foot(pose.portraits[0]), Vector2(1060, 540)), "範囲の物は遠くから見た位置")
	_check(_close(_foot(pose.portraits[1]), Vector2(1160, 540)), "カメラ制御の対象を外した物はそのまま")
	_check(_close(_foot(pose.portraits[2]), Vector2(1160, 540)), "対象レイヤー数の外はそのまま")
	_check(_close(_foot(Cuts.sample(shot, 1.5).portraits[0]), Vector2(1160, 540)), "帯の時間の外では効かない")
	shot.tracks[0].properties.layers = 0.0
	_check(_close(_foot(Cuts.sample(shot, 0.5).portraits[2]), Vector2(1060, 540)), "対象レイヤー数0は下の段すべて")
	# 下にカメラ制御があれば、その直前まで。下のカメラ制御はその下の段に効く。
	shot.tracks[2] = _camera(3, {"z": -4096.0})
	pose = Cuts.sample(shot, 0.5)
	_check(_close(_foot(pose.portraits[0]), Vector2(1060, 540)), "上のカメラは下のカメラ制御の直前まで")
	_check(_close(_foot(pose.portraits[1]), Vector2(1010, 540)), "下のカメラ制御はその下の段を描く")
	# 何も変えない既定のカメラ制御では、今までと同じ位置・大きさ。
	shot.tracks = [_camera(1, {}), _portrait("a", 2, "a.png", 1160, 600)]
	pose = Cuts.sample(shot, 0.5)
	_check(_close(_foot(pose.portraits[0]), Vector2(1160, 600)) and absf(_size(pose.portraits[0]) - 1.0) < 1e-4, "既定のカメラは今までと同じ")


# 透視：遠いほど小さく、カメラを動かすと反対へずれる。物の Z も奥行きとして効く。
func _perspective() -> void:
	var textures := {"red.png": _square(100, 100, Color.RED)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {"z": -2048.0}),
		_portrait("a", 2, "red.png", 1160, 640)]}
	var pose := Cuts.sample(shot, 0.5)
	_check(absf(_size(pose.portraits[0]) - 0.5) < 1e-4 and _close(_foot(pose.portraits[0]), Vector2(1060, 590)), "2倍遠いと半分の大きさ")
	var image := await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(1060, 570), Color.RED) and _near(image, Vector2i(1060, 535), BACKDROP)
			and _near(image, Vector2i(1160, 600), BACKDROP), "半分の大きさで描く")
	# カメラと目標点を右へ 200px 動かすと、物は左へ 200px。
	shot.tracks[0].properties = {"x": 200.0, "target_x": 200.0}
	pose = Cuts.sample(shot, 0.5)
	_check(_close(_foot(pose.portraits[0]), Vector2(960, 640)) and absf(_size(pose.portraits[0]) - 1.0) < 1e-4, "カメラを動かすと反対へずれる")
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(960, 600), Color.RED) and _near(image, Vector2i(1160, 600), BACKDROP), "ずれた位置に描く")
	# 物の Z=1024 は、標準のカメラで 2倍遠い（カメラ制御が無いときの Z と同じ大きさ）。
	shot.tracks[0].properties = {}
	shot.tracks[1].properties.z = 1024.0
	pose = Cuts.sample(shot, 0.5)
	var without := Cuts.sample({"duration": 2.0, "layer_order": "free", "tracks": [shot.tracks[1]]}, 0.5)
	_check(absf(_size(pose.portraits[0]) - 0.5) < 1e-4 and _close(_foot(pose.portraits[0]), _foot(without.portraits[0])), "物の Z は奥行き（カメラ制御なしと同じ）")
	# カメラの後ろの物は描かない。
	shot.tracks[1].properties.z = -1500.0
	_check(float(Cuts.sample(shot, 0.5).portraits[0].pose.opacity) == 0.0, "カメラの後ろの物は描かない")
	# 横から見ると、物の面が細く見える（目標点の右へ回り込む）。
	shot.tracks[1].properties.z = 0.0
	shot.tracks[1].properties.x = 960.0
	shot.tracks[1].properties.y = 540.0
	shot.tracks[0].properties = {"x": 1024.0, "z": 0.0}
	var turned: Transform2D = Cuts.draw_transform(Cuts.sample(shot, 0.5).portraits[0].pose)
	_check(absf(turned.x.length()) < 1e-3 and absf(turned.y.length() - 1.0) < 1e-3, "真横から見ると幅がつぶれる")
	shot.tracks[0].properties = {"x": 724.08, "z": -724.08}
	turned = Cuts.draw_transform(Cuts.sample(shot, 0.5).portraits[0].pose)
	_check(absf(turned.x.length() - cos(PI / 4.0)) < 0.01 and absf(turned.y.length() - 1.0) < 0.01, "45度から見ると幅が cos45°")


# 傾き・視野角・目標レイヤー・テキストの行列。
func _tilt_and_view() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {"tilt": 90.0}),
		_portrait("a", 2, "a.png", 1160, 540)]}
	var frame: Dictionary = Cuts.sample(shot, 0.5).portraits[0]
	var turned := Cuts.draw_transform(frame.pose)
	_check(_close(_foot(frame), Vector2(960, 340)) and absf(rad_to_deg(turned.x.angle()) + 90.0) < 1e-3, "傾き90°で画面が回る")
	shot.tracks[0].properties = {"fov": 90.0}
	frame = Cuts.sample(shot, 0.5).portraits[0]
	_check(absf(_size(frame) - 540.0 / 1024.0) < 1e-3 and _close(_foot(frame), Vector2(960 + 200 * 540.0 / 1024.0, 540)), "視野角で拡大の強さ")
	# 目標レイヤー：その段の物の方を向く。物が中央に来る。
	shot.tracks = [_camera(1, {"target_layer": 3.0, "layers": 1.0}),
		_portrait("a", 2, "a.png", 1460, 540), _portrait("target", 3, "b.png", 1460, 540)]
	frame = Cuts.sample(shot, 0.5).portraits[0]
	_check(_close(_foot(frame), Vector2(960, 540)), "目標レイヤーの物を中央に見る")
	# テキストは描くときの行列。
	shot.tracks = [_camera(1, {"x": -300.0, "target_x": -300.0}),
		{"id": "line", "kind": "text", "layer": 2, "start": 0.0, "end": 2.0, "properties": {"text": "■", "x": 960.0, "y": 540.0}}]
	var text: Dictionary = Cuts.sample(shot, 0.5).texts[0]
	var moved: Transform2D = text.get("group_transform", Transform2D.IDENTITY)
	_check(_close(moved * Vector2(960, 540), Vector2(1260, 540)) and text.pose.x == 960.0, "テキストは行列で動かす")


# 奥行きの順：範囲の物は遠い物から描き、範囲の一番下の位置にまとめる。
func _depth_order() -> void:
	var textures := {"red.png": _square(200, 200, Color.RED), "green.png": _square(200, 200, Color.GREEN)}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {}),
		_portrait("near", 2, "red.png", 960, 640, {"properties": {"x": 960.0, "y": 640.0, "scale": 1.0, "z": -200.0}}),
		_portrait("far", 3, "green.png", 1000, 640)]}
	var pose := Cuts.sample(shot, 0.5)
	var ids: Array = pose.order.map(func(item: Dictionary) -> String: return item.id)
	_check(ids == ["far", "near"] and pose.get("camera_sorted", false), "遠い物から描く順に並べ直す")
	var image := await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(1010, 560), Color.RED), "近い物（上の段）が手前に見える")
	# 奥行きが同じなら段の順のまま。
	shot.tracks[1].properties.z = 0.0
	pose = Cuts.sample(shot, 0.5)
	ids = pose.order.map(func(item: Dictionary) -> String: return item.id)
	_check(ids == ["near", "far"] and not pose.get("camera_sorted", false), "同じ奥行きは段の順")
	image = await _show(shot, 0.5, textures)
	if image:
		_check(_near(image, Vector2i(1010, 560), Color.GREEN), "下の段が手前のまま")
	# 対象外の物は自分の段の位置に残り、対象は範囲の一番下にまとまる。
	shot.tracks[1].properties.z = -200.0
	shot.tracks.insert(2, {"id": "plain", "kind": "background", "layer": 3, "source": "", "start": 0.0, "end": 2.0,
		"properties": {}, "heading": {"camera": false, "link": true, "light": false, "upper": false}})
	shot.tracks[3].layer = 4
	pose = Cuts.sample(shot, 0.5)
	ids = pose.order.map(func(item: Dictionary) -> String: return item.id)
	_check(ids == ["plain", "far", "near"], "対象は範囲の最下位でまとめて描く")


# グループ制御とカメラ制御の組み合わせ：グループ制御が先、カメラは外側。
func _combinations() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		_camera(1, {"z": -2048.0}),
		{"id": "group", "kind": Cuts.GROUP_CONTROL, "layer": 2, "start": 0.0, "end": 1.0, "properties": {"x": 100.0}},
		_portrait("a", 3, "a.png", 960, 540)]}
	var frame: Dictionary = Cuts.sample(shot, 0.5).portraits[0]
	_check(_close(_foot(frame), Vector2(1010, 540)) and absf(_size(frame) - 0.5) < 1e-4, "グループ制御で動かした後にカメラで見る")
	# グループ制御の範囲にカメラ制御があっても、カメラ制御は動かない（グループ制御の対象ではない）。
	shot.tracks = [{"id": "group", "kind": Cuts.GROUP_CONTROL, "layer": 1, "start": 0.0, "end": 1.0, "properties": {"x": 100.0}},
		_camera(2, {"z": -2048.0}), _portrait("a", 3, "a.png", 960, 540)]
	frame = Cuts.sample(shot, 0.5).portraits[0]
	_check(_close(_foot(frame), Vector2(1010, 540)), "上のグループ制御は物を動かし、カメラ制御は動かさない")
	# 背景・窓・粒子・GPU粒子も効く。
	shot.tracks = [_camera(1, {"z": -2048.0}),
		{"id": "back", "kind": "background", "layer": 2, "source": "", "start": 0.0, "end": 2.0, "properties": {"x": 0.0, "y": 0.0, "scale": 1.0}},
		{"id": "window", "kind": "message_window", "layer": 3, "start": 0.0, "end": 2.0, "properties": {"x": 160.0, "y": 768.0}},
		{"id": "gpu", "kind": Cuts.GPU_PARTICLE, "layer": 4, "start": 0.0, "end": 2.0, "source": "", "gpu": {"emitter": {"kind": "point"}},
			"properties": {"x": 1160.0, "y": 540.0}}]
	var pose := Cuts.sample(shot, 0.5)
	var back: Transform2D = Cuts.draw_transform(pose.backgrounds[0].pose)
	_check(_close(back * Vector2(960, 540), Vector2(960, 540)) and absf(back.x.x - 0.5) < 1e-4, "背景は中心から縮む")
	var window: Transform2D = pose.message_windows[0].get("group_transform", Transform2D.IDENTITY)
	_check(absf(window.x.x - 0.5) < 1e-4, "窓は行列で縮む")
	_check(absf(float(pose.gpu_particles[0].pose.x) - 1060.0) < 1e-3 and absf(float(pose.gpu_particles[0].pose.scale) - 0.5) < 1e-4, "GPU粒子は値で縮む")


# 視点を回す計算。
func _orbit_math() -> void:
	var values := Lens.DEFAULTS.duplicate()
	var turned := Lens.orbit(values, 90.0, 0.0)
	_check(absf(turned.x - 1024.0) < 0.01 and absf(turned.z) < 0.01 and absf(turned.y) < 0.01, "左右に90°回る")
	var raised := Lens.orbit(values, 0.0, 30.0)
	_check(absf(Vector3(raised.x, raised.y, raised.z).length() - 1024.0) < 0.05 and raised.y < 0.0, "上下に回ると距離は同じで上から見る")
	var top := Lens.orbit(values, 0.0, 120.0)
	_check(absf(rad_to_deg(asin(-top.y / 1024.0)) - Lens.ORBIT_PITCH_LIMIT) < 0.05, "真上の手前で止まる")
	var panned := Lens.pan(values, Vector2(100, 0))
	_check(absf(panned.x + 100.0) < 0.01 and absf(panned.target_x + 100.0) < 0.01 and absf(panned.z + 1024.0) < 0.01, "平行移動はカメラと目標点をいっしょに")


# 編集画面：オブジェクト制御のメニューから置ける。プレビューの右ドラッグで視点を変える。
func _editor() -> void:
	root.size = STAGE
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "actor", "kind": "portrait", "layer": 2, "source": "", "start": 0.0, "end": 4.0, "properties": {}}]})
	await process_frame
	var menu := Blank.build(board, 1, 0.0, true)
	var control := _sub(_sub(menu, Blank.MEDIA), "オブジェクト制御")
	var index := _index(control, "カメラ制御")
	_check(index >= 0 and not control.is_item_disabled(index), "カメラ制御を置ける")
	if index >= 0:
		control.index_pressed.emit(index)
	var added: Dictionary = board._current()
	_check(added.get("kind") == Cuts.CAMERA_CONTROL and added.get("layer") == 1, "右クリックした段に置く")
	var rows := true
	for prop: String in Lens.FIELDS:
		rows = rows and board._property_rows.has(prop)
	_check(rows, "設定の欄に全部の項目")
	_check(board._property_title("target_layer", Cuts.CAMERA_CONTROL) == "目標レイヤー", "欄の名前")
	menu.free()
	await process_frame
	board.pause()
	board.seek(1.0)
	await process_frame
	var stage: Control = board._preview_stage
	var drag := stage.find_child("StoryCameraControlDrag", false, false)
	_check(drag != null, "右ドラッグの受け手がある")
	var window := stage.get_window()
	var center := stage.get_global_rect().get_center()
	var before_z := float(Cuts._track_pose(board._current(), board._key_time(board._current())).z)
	var history: int = board._history.size()
	# 右ドラッグ：目標点のまわりを回る。履歴は1回。
	_push_motion(window, center)
	_push_button(window, center, true)
	for step in 4:
		_push_motion(window, center + Vector2(20 * (step + 1), 0))
		await process_frame
	_push_button(window, center + Vector2(80, 0), false)
	await process_frame
	await process_frame
	var after := Cuts._track_pose(board._current(), board._key_time(board._current()))
	_check(absf(float(after.x)) > 1.0 and not is_equal_approx(float(after.z), before_z), "右ドラッグで視点が変わる")
	_check(absf(Vector3(after.x, after.y, after.z).length() - 1024.0) < 0.5, "目標点からの距離は同じ")
	_check(board._history.size() == history + 1, "履歴は1回だけ（%d → %d）" % [history, board._history.size()])
	_check(window.find_child("StoryPanelMenu", true, false) == null, "ドラッグではメニューを出さない")
	board.undo_edit()
	var undone := Cuts._track_pose(board._current(), board._key_time(board._current()))
	_check(is_equal_approx(float(undone.x), 0.0) and is_equal_approx(float(undone.z), before_z), "元に戻すと視点も戻る")
	# 右クリックだけ（動かさない）：値は変わらず、メニューを出す側へ渡す。
	history = board._history.size()
	var values := Cuts._track_pose(board._current(), board._key_time(board._current()))
	_push_motion(window, center)
	_push_button(window, center, true)
	_push_button(window, center, false)
	await process_frame
	await process_frame
	_check(Cuts._track_pose(board._current(), board._key_time(board._current())) == values, "右クリックだけなら値は変わらない")
	_check(board._history.size() == history, "右クリックだけなら履歴は増えない")
	var popup := window.find_child("StoryPanelMenu", true, false) as PopupMenu
	_check(popup != null, "右クリックだけならメニューを出す")
	if popup:
		popup.hide()
		popup.queue_free()
	# Shift＋右ドラッグ：カメラと目標点を平行に動かす。
	_push_motion(window, center)
	_push_button(window, center, true)
	_push_motion(window, center + Vector2(0, 40), true)
	_push_button(window, center + Vector2(0, 40), false)
	await process_frame
	var shifted := Cuts._track_pose(board._current(), board._key_time(board._current()))
	_check(not is_equal_approx(float(shifted.target_y), 0.0) and is_equal_approx(float(shifted.y), float(shifted.target_y)), "Shift＋右ドラッグで平行に動かす")
	# カメラ制御以外を選んでいるときは、今までどおり押したときにメニュー。
	board.select_track(board.shot.tracks.find_custom(func(track: Dictionary) -> bool: return track.id == "actor"))
	await process_frame
	_push_motion(window, center)
	_push_button(window, center, true)
	await process_frame
	popup = window.find_child("StoryPanelMenu", true, false) as PopupMenu
	_check(popup != null, "カメラ制御以外では押したときにメニュー")
	_push_button(window, center, false)
	if popup:
		popup.hide()
		popup.queue_free()
	board.free()
	await process_frame


func _push_motion(window: Window, at: Vector2, shift := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.shift_pressed = shift
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else 0
	window.push_input(event, true)


func _push_button(window: Window, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.position = at
	event.global_position = at
	event.pressed = down
	window.push_input(event, true)


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	var index := _index(parent, label)
	return parent.get_item_submenu_node(index) if index >= 0 else null


func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1
