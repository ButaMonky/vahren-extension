extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const CONTROLS := [
	["視線の動き", "視線の位置（%）", "Gaze", "gaze"],
	["まばたきの動き", "まばたきの位置（%）", "Blink", "blink"],
	["口の開きの動き", "口の開きの位置（%）", "MouthOpen", "open"],
]

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var shot := {"duration": 2.0, "tracks": [
		{"id": "actor", "kind": "portrait", "source": "actor.json", "start": 0.0, "end": 2.0,
			"properties": {"clip": "body", "expression_motion": "face", "expression_progress": 50.0,
				"gaze_motion": "gaze", "blink_motion": "blink", "mouth_open_motion": "open"},
			"keys": {"gaze_progress": [[0.0, 0.0], [2.0, 100.0]],
				"blink_progress": [[0.0, 0.0], [1.0, 100.0], [2.0, 0.0]],
				"mouth_open_progress": [[0.0, 0.0], [2.0, 50.0]]}}
	]}
	var problem := Cuts.validate(shot)
	if not _check(problem.is_empty(), "視線・まばたき・口の開きのクリップとキーを受け付ける: " + problem):
		_finish()
		return
	var rig := _rig_fixture()
	var middle := _evaluate(rig, shot, 1.0)
	_check(middle.bones.body.origin.is_equal_approx(Vector2(10, 0)), "体の動きを維持")
	_check(middle.bones.eye.origin.is_equal_approx(Vector2(14, 0)), "視線は横位置だけを動かす")
	_check(middle.bones.eye.y.is_equal_approx(Vector2(0, 0.25)), "まばたきは同じ骨の縦倍率だけを動かす")
	_check(middle.bones.mouth.origin.is_equal_approx(Vector2(10, 14)), "口は独自の曲線で開く")
	_check(middle.bones.brow.origin.is_equal_approx(Vector2(10, -2.0)), "従来の表情の動きも併用")
	var first := _evaluate(rig, shot, 0.0)
	_check(first.bones.eye.y.is_equal_approx(Vector2(0, 1)) and first.bones.mouth.origin.y == 10,
		"再生位置を戻すと独立した初期値に戻る")
	for channel: String in ["gaze_progress", "blink_progress", "mouth_open_progress"]:
		var invalid := shot.duplicate(true)
		invalid.tracks[0].keys[channel][0][1] = 101.0
		_check(not Cuts.validate(invalid).is_empty(), "100%を超える値を拒否 " + channel)
	if DisplayServer.get_name() != "headless":
		await _author(shot)
	_finish()


func _rig_fixture() -> Dictionary:
	return {"bones": [
		{"id": "body"}, {"id": "eye", "parent": "body"},
		{"id": "mouth", "parent": "body", "y": 10.0}, {"id": "brow", "parent": "body"}],
		"clips": {
			"body": {"duration": 2.0, "tracks": {"body": {"x": [[0.0, 0.0], [2.0, 20.0]]}}},
			"face": {"duration": 1.0, "tracks": {"brow": {"y": [[0.0, 0.0], [1.0, -4.0]]},
				"mouth": {"y": [[0.0, 10.0], [1.0, 14.0]]}}},
			"gaze": {"duration": 1.0, "tracks": {"eye": {"x": [[0.0, 0.0], [1.0, 8.0]]}}},
			"blink": {"duration": 1.0, "tracks": {"eye": {"scale_y": [[0.0, 1.0], [1.0, 0.25]]}}},
			"open": {"duration": 1.0, "tracks": {"mouth": {"y": [[0.0, 10.0], [1.0, 26.0]]}}},
		}}


func _evaluate(rig: Dictionary, shot: Dictionary, seconds: float) -> Dictionary:
	var pose: Dictionary = Cuts.sample(shot, seconds).portraits[0].pose
	return Rig.sample(rig, pose.clip, seconds, "near", null, "", "", true,
		{"clip": pose.expression_motion, "progress": pose.expression_progress}, Cuts.expression_axes(pose))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)
	return ok


func _finish() -> void:
	print("表情の独立操作　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)

func _author(shot: Dictionary) -> void:
	var folder := "user://expression-axes-%s" % Time.get_ticks_usec()
	var originals := folder.path_join("original")
	DirAccess.make_dir_recursive_absolute(originals)
	var path := originals.path_join("actor.json")
	if not _check(_save_art(path), "顔の各部品と骨の動きがある素材を保存"):
		return
	shot.tracks[0].source = path
	var properties: Dictionary = shot.tracks[0].properties
	properties.merge({"x": 920.0, "y": 500.0, "scale": 8.0}, true)
	for row: Array in CONTROLS:
		properties.erase(row[2].to_snake_case() + "_motion")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = shot
	root.add_child(editor)
	editor._open_events()
	var workbench: Control = editor.get_child(editor.get_child_count() - 1)._shot
	workbench.select_track(0)
	for row: Array in CONTROLS:
		_select_channel(workbench, row[0])
		var picker := workbench.find_child(row[2] + "MotionBaseValue", true, false) as OptionButton
		_check(_pick(picker, row[3]), "素材にある動きを選ぶ " + row[0])
		_select_channel(workbench, row[1])
		var input := workbench.find_child(row[2] + "ProgressBaseValue", true, false) as SpinBox
		_check(input != null and input.min_value == 0.0 and input.max_value == 100.0,
			"独立した数値の範囲 " + row[1])
	workbench.seek(1.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var capture := OS.get_environment("VAHREN_EXPRESSION_AXES_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	var doc := Author.new()
	var saved := folder.path_join("scenario.json")
	if not _check(editor.doc.save(saved) == OK and doc.open(saved) == OK, "操作してから保存・再読込"):
		editor.queue_free()
		return
	editor.queue_free()
	await process_frame
	var copied := folder.path_join("copy")
	if not _check(doc.export_portable(copied) == OK, "動きと顔の画像を同梱して持ち出す: " + doc.problem):
		return
	var received := folder.path_join("received")
	if not _check(DirAccess.rename_absolute(copied, received) == OK and
		DirAccess.rename_absolute(originals, folder.path_join("offline")) == OK and
		doc.open(received.path_join("シナリオ.json")) == OK, "元の素材が無くても移した作品を開ける"):
		return
	var event: Dictionary = doc.data.events[0]
	var moved: Dictionary = event.nodes[0].shot
	_check(moved.tracks[0].properties.gaze_motion == "gaze" and moved.tracks[0].properties.blink_motion == "blink"
		and moved.tracks[0].properties.mouth_open_motion == "open", "3つの選択が移した作品にも残る")
	var player := Player.new()
	root.add_child(player)
	player.begin(event, {})
	player.set_process(false)
	var first := await _pixels(player._canvas, 0.0)
	var middle := await _pixels(player._canvas, 1.0)
	_check(_blue(first[0]) and _blue(first[1]) and _red(first[2]), "戦略の演出で開いている目と閉じた口")
	_check(_blue(middle[3]) and not _blue(middle[4]) and _red(middle[5]), "視線の移動・まばたき・口の開きが同じ場面で効く")
	_check(await _pixels(player._canvas, 0.0) == first, "巻き戻すと戦略演出の画素が復元")
	player.queue_free()
	await process_frame
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	game.sim.gimmicks.setup(game.sim, [{"name": "表情の独立操作", "tracks": [
		{"type": "cutscene", "at": 0.0, "shot": moved}]}])
	game.gimmick_view.setup(game.view, game.camera)
	game.gimmick_view.update(0.0, 0.0)
	if _check(game.gimmick_view._cutscene != null, "戦闘ギミックから台本を開く"):
		_check(await _pixels(game.gimmick_view._cutscene, 1.0) == middle, "視線・まばたき・口の画素が戦略の演出と一致")
	game.queue_free()
	await process_frame


func _save_art(path: String) -> bool:
	var rig := _rig_fixture()
	rig.merge({"format": Rig.FORMAT, "version": Rig.VERSION, "name": "目と口の動き", "parts": [
		{"id": "face_art", "bone": "body", "image": "head.png", "pivot": [14, 12], "order": 0},
		{"id": "eye_art", "bone": "eye", "image": "eye.png", "pivot": [0, 0], "order": 1},
		{"id": "mouth_art", "bone": "mouth", "image": "mouth.png", "pivot": [0, 0], "order": 2},
	]})
	var head := Image.create_empty(36, 39, false, Image.FORMAT_RGBA8)
	for y in head.get_height():
		for x in head.get_width():
			if Vector2((x - 17.5) / 17.5, (y - 19.0) / 19.0).length_squared() <= 1.0:
				head.set_pixel(x, y, Color("#817396") if y < 9 else Color("#ddaa88"))
	if head.save_png(path.get_base_dir().path_join("head.png")) != OK:
		return false
	for item: Array in [["eye.png", Vector2i(4, 4), Color("#70cfff")],
			["mouth.png", Vector2i(6, 2), Color("#d44036")]]:
		var image := Image.create_empty(item[1].x, item[1].y, false, Image.FORMAT_RGBA8)
		image.fill(item[2])
		if image.save_png(path.get_base_dir().path_join(item[0])) != OK:
			return false
	return Rig.save_file(path, rig) == OK


func _select_channel(workbench: Control, label: String) -> void:
	for menu: OptionButton in workbench.find_children("*", "OptionButton", true, false):
		if _pick(menu, label):
			return


func _pick(menu: OptionButton, label: String) -> bool:
	if menu == null:
		return false
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			menu.select(i)
			menu.item_selected.emit(i)
			return true
	return false


func _pixels(canvas: Control, seconds: float) -> PackedColorArray:
	canvas.seek(seconds)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var stage: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var result := PackedColorArray()
	for point: Vector2 in [Vector2(930, 504), Vector2(930, 520), Vector2(934, 590),
			Vector2(1043, 504), Vector2(1043, 520), Vector2(1012, 620)]:
		result.append(image.get_pixelv(Vector2i((stage * point) * scale)))
	return result


func _blue(color: Color) -> bool:
	return color.b > 0.85 and color.g > 0.65 and color.r < 0.60


func _red(color: Color) -> bool:
	return color.r > 0.75 and color.g < 0.4 and color.b < 0.4
