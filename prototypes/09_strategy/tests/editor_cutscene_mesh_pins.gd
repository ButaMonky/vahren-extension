# 立ち絵の九点を計算し、保存・巻き戻しと演出の枠での実際の描画を確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Loader := preload("res://scripts/data_loader.gd")
const SIZE := Vector2(40, 40)
const ANCHOR := Vector2(840, 440)
const SCALE := 8.0
const MARK := Color("#39ebaa")
const BASE := Color("#bf4862")
const BACK := Color("#283444")

var _passes := 0
var _fails := 0


# 計算の後、画面がある場合だけ画素も検査する。
func _initialize() -> void:
	_run.call_deferred()


# 試験専用素材を保存し、終わったら消す。
func _run() -> void:
	var folder := "user://mesh-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("banner.json")
	var data := _rig()
	if _check(Rig.save_file(path, data) == OK, "九点のある立ち絵を保存する"):
		var loaded := Rig.load_file(path)
		var rest: Dictionary = Rig.sample(loaded, "wave", 0.0).parts[0]
		if _check(rest.has("mesh_transforms"), "九つのピンを実際にサンプルする"):
			_model(loaded, rest)
			if DisplayServer.get_name() != "headless":
				await _render(folder, path)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("九点のメッシュ　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 中央の移動と別寸法の挙動を手計算と比べる。Rigへの動的参照は改修前の失敗確認にも使う。
func _model(data: Dictionary, rest: Dictionary) -> void:
	var model = Rig
	var home: PackedVector2Array = model.mesh_positions(rest, SIZE)
	_check(home.size() == 9 and home[0] == Vector2.ZERO and home[4] == Vector2(20, 20)
		and home[7] == Vector2(20, 45) and home[8] == SIZE, "九点が行の順に並び、結び先の基準姿勢で動かない")
	var mid: PackedVector2Array = model.mesh_positions(Rig.sample(data, "wave", 0.5).parts[0], SIZE)
	var end: PackedVector2Array = model.mesh_positions(Rig.sample(data, "wave", 1.0).parts[0], SIZE)
	_check(mid[4].is_equal_approx(Vector2(21.25, 19)) and end[4].is_equal_approx(Vector2(30, 12)),
		"中心はイーズインに従って動く")
	_check(end[0] == home[0] and end[2] == home[2] and end[6] == home[6] and end[8] == home[8],
		"中央をアニメーションしても四隅を動かさない")
	_check(model.mesh_positions(Rig.sample(data, "wave", 0.5).parts[0], SIZE) == mid,
		"先へ進めてから時刻を戻しても同じ形")
	var far: Dictionary = Rig.sample(data, "wave", 1.0, "far").parts[0]
	var far_points: PackedVector2Array = model.mesh_positions(far, SIZE * 2.0)
	_check(far.image == "far.png" and far_points[4] == Vector2(50, 32) and far_points[7] == Vector2(40, 90),
		"向きで絵の大きさが変わっても割合のずれを保つ")
	var base := data.duplicate(true)
	base.parts[0].erase("mesh")
	_check(not Rig.sample(base, "wave", 0.5).parts[0].has("mesh_transforms"),
		"古い動きは九点のデータを持たない")
	var invalid := data.duplicate(true)
	invalid.parts[0].mesh[4].bone = "missing"
	_check(not Rig.validate(invalid).is_empty(), "無いボーンの指定を受け付けない")
	invalid = data.duplicate(true)
	invalid.parts[0].mesh[4].offset = [INF, 0]
	_check(not Rig.validate(invalid).is_empty(), "有限でないずれを受け付けない")
	invalid = data.duplicate(true)
	invalid.parts[0].mesh.pop_back()
	_check(not Rig.validate(invalid).is_empty(), "点が九つ未満の指定を受け付けない")
	invalid = data.duplicate(true)
	invalid.parts[0].corner_bones = ["", "", "", ""]
	_check(not Rig.validate(invalid).is_empty(), "四隅と九点は同じ絵に指定しない")


# マーカーがある画像と背景を用意し、枠なし、全辺の枠、上を開けた枠の描画を比べる。
func _render(folder: String, path: String) -> void:
	root.size = Vector2i(1920, 1080)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(BASE)
	image.fill_rect(Rect2i(16, 16, 8, 8), MARK)
	var back := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	back.fill(BACK)
	var back_path := folder.path_join("back.png")
	if not _check(image.save_png(folder.path_join("front.png")) == OK and back.save_png(back_path) == OK, "元の絵を用意する"):
		return
	var track := {"id":"portrait", "kind":"portrait", "source":path, "start":0.0, "end":1.5,
		"properties":{"x":ANCHOR.x, "y":ANCHOR.y, "scale":SCALE, "clip":"wave"}, "keys":{}}
	var shot := {"duration":1.5, "tracks":[{"id":"back", "kind":"background", "source":back_path, "start":0.0, "end":1.5}, track]}
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(shot)
	var first := await _read(canvas, Vector2(20, 20))
	canvas.seek(1.0)
	var moved := await _read(canvas, Vector2(30, 12))
	_check(_near(first, MARK) and _near(moved, MARK), "活動中の九点が中央の絵を正しい座標へ運ぶ")
	track.frame = {"mode":"inside", "x":ANCHOR.x + 80, "y":ANCHOR.y + 128, "width":224, "height":176}
	canvas.seek(1.0)
	_check(_near(await _read(canvas, Vector2(30, 12)), BACK), "閉じた枠では上にはみ出た絵を切り取る")
	track.frame.mode = "open_top"
	canvas.seek(1.0)
	_check(_near(await _read(canvas, Vector2(30, 12)), MARK)
		and _near(await _read(canvas, Vector2(39, 15)), BACK), "上を開けた枠では中央を描き、横は切り取る")
	track.erase("frame")
	canvas.seek(0.0)
	_check(_near(await _read(canvas, Vector2(20, 20)), first), "演出の表示を巻き戻すと元の絵が戻る")
	canvas.free()
	await process_frame
	track.frame = {"mode":"open_top", "x":ANCHOR.x + 80, "y":ANCHOR.y + 128, "width":224, "height":176}
	await _battle(folder, shot, MARK)


# 実際の戦闘を起動し、書き出した地図にある演出と同じ画素を確かめる。
func _battle(folder: String, shot: Dictionary, expected: Color) -> void:
	const EVENT := "mesh-test.json"
	var map: Dictionary = Loader.load_json("res://data/maps/meadow_demo.json")
	map.gimmicks = [EVENT]
	map.gimmick_scripts = {EVENT: {"format":"vahren-gimmick", "version":1, "name":"九点の演出",
		"start":{"type":"time", "t":1.0}, "tracks":[{"type":"cutscene", "at":0.0, "shot":shot}]}}
	var path := folder.path_join("map.json")
	var writer := FileAccess.open(path, FileAccess.WRITE)
	if not _check(writer != null, "演出を入れた地図を保存する"):
		return
	writer.store_string(JSON.stringify(map))
	writer.close()
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":{"map":path, "_attack_team":0, "_seed":711,
		"sides":{"0":{"role":"attack", "dir":"west"}, "1":{"role":"defend"}},
		"squads":[{"team":0, "leader":"soldier", "x":2, "y":4, "facing":[1, 0], "troops":[]},
			{"team":1, "leader":"soldier", "x":20, "y":14, "facing":[-1, 0], "troops":[]}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle._process(0.0)
	var view = battle.gimmick_view
	_check(view._cutscene == null or not view._cutscene.visible, "戦闘では指定時刻を待ってから演出を出す")
	for i in range(battle.sim.tick, roundi(2.0 / battle.sim.dt)):
		battle.sim.step()
	battle.paused = false
	battle._process(0.0)
	var canvas: Control = view._cutscene
	if _check(canvas != null and canvas.visible and is_equal_approx(canvas.seconds, 1.0),
			"通常戦闘の2秒で台本の1秒の演出に切り替わる"):
		var pixel := await _read(canvas, Vector2(30, 12))
		_check(_near(pixel, expected), "実戦でも枠から飛び出す中央が下見と同じ画素になる")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


# 写真上の座標を実際の演出画面へ変換し、描画完了後に読む。
func _read(canvas: Control, point: Vector2) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var view: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return root.get_texture().get_image().get_pixelv(Vector2i(view * (ANCHOR + SCALE * point)))


# 頂点の既定値と、中央と下端だけに異なる指定を付けた役者。
func _rig() -> Dictionary:
	var mesh := []
	for i in 9:
		mesh.append({"bone": "gust" if i == 4 else "", "offset": [0, 0.125] if i == 7 else [0, 0]})
	return {"format":Rig.FORMAT, "version":Rig.VERSION, "name":"中央の動く幕",
		"bones":[{"id":"root"}, {"id":"gust", "parent":"root", "x":4, "y":6}],
		"parts":[{"id":"banner", "bone":"root", "image":"front.png", "image_far":"far.png", "mesh":mesh}],
		"clips":{"wave":{"duration":1.0, "tracks":{"gust":{
			"x":[[0, 4, "in"], [1, 14]], "y":[[0, 6, "in"], [1, -2]]}}}}}


# 色空間と読み取りの丸め誤差は許す。
func _near(first: Color, second: Color) -> bool:
	return absf(first.r - second.r) < 0.05 and absf(first.g - second.g) < 0.05 and absf(first.b - second.b) < 0.05


# 不一致だけをログへ出す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passes += 1
	else:
		_fails += 1
		print("NG: " + label)
	return ok
