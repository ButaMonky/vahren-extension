extends SceneTree

const Cuts = preload("res://scripts/strategy/cutscene_sample.gd")
const Rig = preload("res://scripts/motion_rig.gd")

var success := 0
var failure := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var shot := {"version": 1, "duration": 2.0, "tracks": [
		{"id": "actor", "kind": "portrait", "source": "actor.motion.json", "start": 0.0, "end": 2.0,
			"properties": {"expression_motion": "face"}, "keys": {"expression_progress": [[0.0, 0.0], [2.0, 100.0]]}}
	]}
	var validation: String = Cuts.validate(shot)
	_check(validation.is_empty(), "表情の動きと位置を持つ演出を検証できる: " + validation)
	if not validation.is_empty():
		_finish()
		return
	var sampled: Dictionary = Cuts.sample(shot, 1.0).portraits[0].pose
	_check(sampled.expression_motion == "face" and is_equal_approx(sampled.expression_progress, 50.0),
		"演出の時刻から表情の位置を補間")
	var rig := {"bones": [{"id": "body"}, {"id": "eye", "parent": "body"}, {"id": "mouth", "parent": "body"}],
		"clips": {"body": {"duration": 2.0, "tracks": {"body": {"x": [[0.0, 0.0], [2.0, 20.0]]}}},
			"face": {"duration": 1.0, "loop": true, "tracks": {
				"eye": {"x": [[0.0, 0.0], [1.0, 6.0]]}, "mouth": {"y": [[0.0, 0.0], [1.0, 4.0]]}}}}}
	var selection := {"clip": sampled.expression_motion, "progress": sampled.expression_progress}
	var pose: Dictionary = Rig.sample(rig, "body", 1.0, "near", null, "", "", true, selection)
	_check(pose.bones.body.origin.is_equal_approx(Vector2(10, 0)), "体の動きを保つ")
	_check(pose.bones.eye.origin.is_equal_approx(Vector2(13, 0)) and
		pose.bones.mouth.origin.is_equal_approx(Vector2(10, 2)), "目と口が一つの値で連動")
	selection.progress = 100.0
	pose = Rig.sample(rig, "body", 1.0, "near", null, "", "", true, selection)
	_check(pose.bones.eye.origin.is_equal_approx(Vector2(16, 0)), "ループ素材も100%では終点")
	selection.progress = 0.0
	pose = Rig.sample(rig, "body", 1.0, "near", null, "", "", true, selection)
	_check(pose.bones.eye.origin.is_equal_approx(Vector2(10, 0)), "戻すと同じ位置")
	selection.clip = "missing"
	pose = Rig.sample(rig, "body", 1.0, "near", null, "", "", true, selection)
	_check(pose.bones.eye.origin.is_equal_approx(Vector2(10, 0)), "参照が消えた場合は体の動きを表示")
	shot.tracks[0].keys.expression_progress[1][1] = 100.1
	_check(not Cuts.validate(shot).is_empty(), "100%を超えるキー値を拒否")
	if DisplayServer.get_name() != "headless":
		await _author(shot, rig)
	_finish()


func _check(value: bool, label: String) -> bool:
	if value:
		success += 1
	else:
		failure += 1
		print("FAIL ", label)
	return value


func _finish() -> void:
	print("表情の動き　成功 %d、失敗 %d" % [success, failure])
	quit(1 if failure else 0)

func _author(shot: Dictionary, rig: Dictionary) -> void:
	var folder := "user://expression-driver-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	rig.merge({"format": Rig.FORMAT, "version": Rig.VERSION, "name": "Face fixture", "parts": [
		{"id": "eye_art", "bone": "eye", "image": "eye.png", "pivot": [0, 0], "x": -10.0},
		{"id": "mouth_art", "bone": "mouth", "image": "mouth.png", "pivot": [0, 0], "y": 10.0},
	]})
	for entry: Array in [["eye.png", Color("#70cfff")], ["mouth.png", Color("#fc7968")]]:
		var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(entry[1])
		image.save_png(folder.path_join(entry[0]))
	var path := folder.path_join("face.json")
	if not _check(Rig.save_file(path, rig) == OK, "save layered rig and expression clip"):
		return
	var track: Dictionary = shot.tracks[0]
	track.source = path
	track.properties = {"clip": "body", "x": 920.0, "y": 500.0, "scale": 8.0}
	track.keys.expression_progress[1][1] = 100.0
	var editor := preload("res://scripts/strategy/strategy_map_editor.gd").new()
	editor.initial_data = preload("res://scripts/data_loader.gd").load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = shot
	root.add_child(editor)
	editor._open_events()
	var workbench: Control = editor.get_child(editor.get_child_count() - 1)._shot
	workbench.select_track(0)
	_select_channel(workbench, "表情の動き")
	var choices := workbench.find_child("ExpressionMotionBaseValue", true, false) as OptionButton
	if not _check(choices != null, "find the expression clip picker"):
		editor.queue_free()
		return
	for index in choices.item_count:
		if choices.get_item_text(index) == "face":
			choices.select(index)
			choices.item_selected.emit(index)
			break
	_select_channel(workbench, "表情の位置（%）")
	var slider := workbench.find_child("ExpressionProgressBaseValue", true, false) as SpinBox
	_check(slider != null and slider.max_value == 100.0, "author control is limited to 0–100%")
	await process_frame
	await RenderingServer.frame_post_draw
	var capture := OS.get_environment("VAHREN_EXPRESSION_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	var doc := preload("res://scripts/strategy/scenario_authoring.gd").new()
	path = folder.path_join("scenario.json")
	var saved: bool = editor.doc.save(path) == OK and doc.open(path) == OK
	editor.queue_free()
	await process_frame
	if not _check(saved and doc.data.events[0].nodes[0].shot.tracks[0].properties.get("expression_motion") == "face",
		"save and reopen the selected clip"):
		return
	var player := preload("res://scripts/strategy/scenario_event_view.gd").new()
	root.add_child(player)
	player.begin(doc.data.events[0], {})
	player.set_process(false)
	var start := await _render(player._canvas, 0.0)
	var middle := await _render(player._canvas, 1.0)
	_check(start[0].b > 0.8 and start[1].r > 0.8 and middle[2].b > 0.8 and middle[3].r > 0.8
		and middle[0].b < 0.8, "body, eyes and mouth move in strategy playback")
	_check(await _render(player._canvas, 0.0) == start, "pixels match after seeking backwards")
	player.queue_free()
	await process_frame
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	game.sim.gimmicks.setup(game.sim, [{"name": "Face fixture", "tracks": [
		{"type": "cutscene", "at": 0.0, "shot": doc.data.events[0].nodes[0].shot}]}])
	game.gimmick_view.setup(game.view, game.camera)
	game.gimmick_view.update(0.0, 0.0)
	if _check(game.gimmick_view._cutscene != null, "play the shot from a battle gimmick"):
		var battle := await _render(game.gimmick_view._cutscene, 1.0)
		_check(battle[2] == middle[2] and battle[3] == middle[3], "battle and strategy have the same face pixels")
	game.queue_free()
	await process_frame


func _select_channel(workbench: Control, label: String) -> void:
	for menu: OptionButton in workbench.find_children("*", "OptionButton", true, false):
		for i in menu.item_count:
			if menu.get_item_text(i) == label:
				menu.select(i)
				menu.item_selected.emit(i)
				return


func _render(canvas: Control, seconds: float) -> PackedColorArray:
	canvas.seek(seconds)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var colors := PackedColorArray()
	for point: Vector2 in [Vector2(850, 515), Vector2(935, 595), Vector2(960, 515), Vector2(1015, 610)]:
		colors.append(image.get_pixelv(Vector2i((transform * point) * scale)))
	return colors
