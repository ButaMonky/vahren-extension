extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const EventView := preload("res://scripts/strategy/scenario_event_view.gd")
const GimmickView := preload("res://scripts/gimmick_view.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1366, 768) if "small" in OS.get_cmdline_user_args() else Vector2i(1920, 1080)
	var shot := {"duration": 2.0, "tracks": [
		{"id": "camera", "kind": "camera", "start": 0.0, "end": 2.0,
			"keys": {"x": [[0.0, 960.0], [1.0, 1160.0]], "y": [[0.0, 540.0], [1.0, 640.0]]}},
		{"id": "sky", "kind": "background", "start": 0.0, "end": 2.0, "pan_follow": 0.0},
		{"id": "hill", "kind": "background", "start": 0.0, "end": 2.0, "pan_follow": 0.5},
		{"id": "gate", "kind": "background", "start": 0.0, "end": 2.0},
		{"id": "caption", "kind": "caption", "start": 0.0, "end": 2.0,
			"properties": {"text": "山の向こうへ", "x": 960.0, "y": 880.0}},
	]}
	_check(Cuts.validate(shot).is_empty(), "背景三層と既存の追従指定を読み込む")
	var invalid := shot.duplicate(true)
	invalid.tracks[1].pan_follow = -0.1
	_check(not Cuts.validate(invalid).is_empty(), "負の追従量を拒む")
	invalid.tracks[1].pan_follow = "50%"
	_check(not Cuts.validate(invalid).is_empty(), "文字の追従量を拒む")
	invalid.tracks[1].pan_follow = 2.01
	_check(not Cuts.validate(invalid).is_empty(), "上限を超える追従量を拒む")
	invalid = shot.duplicate(true)
	invalid.tracks[4].pan_follow = 0.2
	_check(not Cuts.validate(invalid).is_empty(), "字幕に背景の追従量を設定できない")

	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	editor.edit_shot(shot.duplicate(true))
	editor.select_track(2)
	await process_frame
	var field := editor.find_child("StoryBackgroundPanFollow", true, false) as SpinBox
	_check(field != null and is_equal_approx(field.value, 50.0), "背景の欄で追従量を百分率で表示する")
	if field != null:
		field.value = 25.0
		_check(is_equal_approx(float(editor.shot.tracks[2].pan_follow), 0.25), "画面から追従量を変更する")
		_check(editor.undo_edit() and float(editor.shot.tracks[2].pan_follow) == 0.5, "履歴から追従量を戻せる")
		_check(editor.redo_edit() and float(editor.shot.tracks[2].pan_follow) == 0.25, "履歴から追従量をやり直せる")
		var restored: Dictionary = JSON.parse_string(JSON.stringify(editor.shot, "", false, true))
		editor.edit_shot(restored)
		editor.select_track(2)
		await process_frame
		field = editor.find_child("StoryBackgroundPanFollow", true, false)
		_check(field != null and is_equal_approx(field.value, 25.0), "書き出した追従量を開き直す")
	editor.select_track(4)
	await process_frame
	_check(editor.find_child("StoryBackgroundPanFollow", true, false) == null, "字幕の欄には追従量を出さない")
	editor.queue_free()
	await process_frame

	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.present(shot)
	canvas.seek(1.0)
	_check(canvas.has_method("_background_camera"), "本番の共通描画で背景ごとにカメラの移動量を計算する")
	if canvas.has_method("_background_camera"):
		_check_positions(canvas)
	_check(Vector2(canvas._pose.captions[0].pose.x, canvas._pose.captions[0].pose.y) == Vector2(960, 880),
		"字幕はカメラの移動で位置を変えない")
	canvas.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless":
		await _check_rendered_paths(shot)
	print("背景のカメラ追従  成功 %d  失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_positions(canvas: Canvas) -> void:
	var camera := canvas._camera_pose()
	var frames: Array = canvas._pose.backgrounds
	_check(canvas.call("_background_camera", frames[0], camera).origin == Vector2.ZERO, "空はカメラ移動に追従しない")
	_check(canvas.call("_background_camera", frames[1], camera).origin == Vector2(-100, -50), "山は半分だけ移動する")
	_check(canvas.call("_background_camera", frames[2], camera) == camera, "旧背景は従来どおり移動する")
	canvas.seek(0.0)
	camera = canvas._camera_pose()
	_check(canvas.call("_background_camera", canvas._pose.backgrounds[1], camera).origin == Vector2.ZERO,
		"巻き戻すと背景の位置も戻る")


func _check_rendered_paths(shot: Dictionary) -> void:
	var folder := OS.get_temp_dir().path_join("vahren-parallax-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var files: Array[String] = []
	var colors: Array[Color] = [Color.CORNFLOWER_BLUE, Color.SEA_GREEN, Color.SANDY_BROWN]
	for index in colors.size():
		var image := Image.create_empty(16, 9, false, Image.FORMAT_RGBA8)
		image.fill(colors[index])
		var file := folder.path_join("layer%d.png" % index)
		_check(image.save_png(file) == OK, "下見の色見本を作る")
		files.append(file)
		shot.tracks[index + 1].source = file
		shot.tracks[index + 1].properties = {"x": 550.0, "y": [150.0, 390.0, 640.0][index], "scale": 0.07}

	var view := EventView.new()
	root.add_child(view)
	var doc := {"id": "pass", "name": "山道", "start": "opening", "nodes": [
		{"id": "opening", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "到着"},
	]}
	_check(view.begin(doc, {}), "戦略イベントの再生経路で演出を開く")
	view.set_process(false)
	var strategy_canvas: Canvas = view._canvas
	await _check_pixels(strategy_canvas, colors, "戦略")
	view.queue_free()
	await process_frame

	var gimmick := GimmickView.new()
	root.add_child(gimmick)
	gimmick._items = [{"tr": {"shot": shot}}]
	gimmick._update_cutscene(0, 0.0, false)
	await _check_pixels(gimmick._cutscene, colors, "戦闘")
	gimmick.queue_free()
	await process_frame
	for file in files:
		DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(folder)


func _check_pixels(canvas: Canvas, colors: Array[Color], context: String) -> void:
	canvas.seek(0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var start := root.get_texture().get_image()
	var logical_to_pixels := Vector2(start.get_size()) / root.get_visible_rect().size
	var stage := Transform2D(0.0, logical_to_pixels, 0.0, Vector2.ZERO) * canvas._stage_view()
	var old_positions := [Vector2(590, 180), Vector2(590, 420), Vector2(590, 670)]
	for index in colors.size():
		_check(_pixel_matches(start, stage * old_positions[index], colors[index]), "%sの移動前に背景%dを描く" % [context, index])
	canvas.seek(1.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var after := root.get_texture().get_image()
	var shifts := [Vector2.ZERO, Vector2(-100, -50), Vector2(-200, -100)]
	for index in colors.size():
		_check(_pixel_matches(after, stage * (old_positions[index] + shifts[index]), colors[index]),
			"%sで異なる移動量を実際に描く %d" % [context, index])
		if index > 0:
			_check(not _pixel_matches(after, stage * old_positions[index], colors[index]),
				"%sで移動前の位置に背景が残らない %d" % [context, index])
	var corners := Rect2i(Vector2i(stage * Vector2(800, 815)), Vector2i(Vector2(320, 105) * Vector2(stage.x.x, stage.y.y)))
	_check(start.get_region(corners).get_data() == after.get_region(corners).get_data(), context + "の字幕の画素が動かない")


func _pixel_matches(image: Image, point: Vector2, color: Color) -> bool:
	var pixel := image.get_pixelv(Vector2i(point))
	return Vector3(pixel.r, pixel.g, pixel.b).distance_to(Vector3(color.r, color.g, color.b)) < 0.12


func _check(ok: bool, description: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: " + description)
