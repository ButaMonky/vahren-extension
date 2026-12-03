# 粒子ガイドの作図から保存・移設・通常戦闘の描画までを実画面で通す。
extends "res://tests/editor_cutscene_particles.gd"

const FLOOR_Y := 540.0
const BEFORE := 0.3
const AFTER := 0.9
const GUIDE_SAMPLE := Vector2(730, FLOOR_Y)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "ウィンドウのあるGodotで実行する")
	else:
		root.size = Vector2i(STAGE)
		folder = "user://cutscene-collision-%d" % Time.get_ticks_usec()
		DirAccess.make_dir_recursive_absolute(folder)
		await _check_authoring()
		_remove_fixture(folder)
	await process_frame
	print("粒子衝突の制作画面　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _art() -> Dictionary:
	var path := folder.path_join("background.png")
	var image := Image.create_empty(480, 270, false, Image.FORMAT_RGBA8)
	image.fill(BACKDROP)
	# 自作の石床。横の目地と表面の色を変え、火花が触れる上端を見えるようにする。
	image.fill_rect(Rect2i(0, 134, 480, 136), Color("#202833"))
	image.fill_rect(Rect2i(0, 135, 480, 3), Color("#68747b"))
	var slabs := [Color("#404951"), Color("#46515a"), Color("#3a454f"), Color("#49525a")]
	for row in 6:
		for column in range(-1, 7):
			var x := maxi(0, column * 80 + (row % 2) * 40 + 1)
			var right := mini(480, column * 80 + (row % 2) * 40 + 79)
			if right > x:
				image.fill_rect(Rect2i(x, 139 + row * 22, right - x, 21), slabs[posmod(row + column * 3, slabs.size())])
	image.save_png(path)
	return {"duration": 3.0, "tracks": [
		{"id": "stage", "kind": "background", "source": path, "start": 0.0, "end": 3.0, "properties": {}, "keys": {}},
		{"id": "sparks", "kind": "particle", "start": 0.0, "end": 3.0, "keys": {},
			"properties": {"x": 960.0, "y": 280.0, "size": 60.0, "color": "#ff9b39"},
			"emitter": {"rate": 1, "lifetime": 2.0, "angle": 180.0, "spread": 0.0,
				"speed": 480.0, "gravity": 0.0, "seed": 68}},
	]}


func _check_authoring() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = _art()
	root.add_child(editor)
	editor._open_events()
	var work = editor.get_child(editor.get_child_count() - 1)._shot
	var canvas: Control = work._canvas
	await process_frame
	work.select_track(1)
	if work.find_child("ParticleCollisionAddSegment", true, false) == null:
		_press(work._fields, "素材と時間", true)
	await process_frame
	var line := work.find_child("ParticleCollisionAddSegment", true, false) as Button
	if not _check(line != null and not line.disabled, "粒子の素材と時間に作図ボタンがある"):
		editor.free()
		return
	var floor_start := Vector2(600, FLOOR_Y)
	var floor_end := Vector2(1310, FLOOR_Y)
	line.pressed.emit()
	await process_frame
	_drag_guide(canvas, floor_start, floor_end)
	var emitter: Dictionary = work.shot.tracks[1].emitter
	if not _check(emitter.get("colliders", []).size() == 1, "下見でドラッグして線分を作図する"):
		editor.free()
		return
	var floor_shape: Dictionary = emitter.colliders[0]
	_check(floor_shape.shape == "segment" and _near(floor_shape.a, floor_start)
		and _near(floor_shape.b, floor_end), "線分の両端は演出座標に変換される")

	var end_x := work.find_child("ParticleCollisionBX", true, false) as SpinBox
	end_x.value = 1320.0
	_check(float(floor_shape.b[0]) == 1320.0, "線分の座標を数値で修正できる")
	var rectangle := work.find_child("ParticleCollisionAddRect", true, false) as Button
	rectangle.pressed.emit()
	await process_frame
	_drag_guide(canvas, Vector2(1500, 700), Vector2(1380, 580))
	if not _check(emitter.colliders.size() == 2 and emitter.colliders[1].shape == "rect",
			"逆向きのドラッグでも四角を作図できる"):
		editor.free()
		return
	var redraw := work.find_child("ParticleCollisionRedraw", true, false) as Button
	redraw.pressed.emit()
	await process_frame
	_drag_guide(canvas, Vector2(1360, 550), Vector2(1520, 700))
	_check(emitter.colliders.size() == 2 and _near(emitter.colliders[1].a, Vector2(1360, 550))
		and _near(emitter.colliders[1].b, Vector2(1520, 700)), "四角を描き直せる")
	var list := work.find_child("ParticleCollisionList", true, false) as OptionButton
	list.select(0)
	list.item_selected.emit(0)
	var response := work.find_child("ParticleCollisionResponse", true, false) as OptionButton
	var restitution := work.find_child("ParticleCollisionRestitution", true, false) as SpinBox
	restitution.value = 1.0

	_drag_time(work, BEFORE)
	var before_time: float = work.time
	var before := _points(work.shot, before_time)
	_release_time(work)
	_check(absf(before_time - BEFORE) < 0.02 and before.size() == 1
		and absf(before[0].y - (280.0 + 480.0 * before_time)) < 0.2, "衝突前の粒子は元の軌道を進む")

	_drag_time(work, AFTER)
	var at: float = work.time
	var bounced := _points(work.shot, at)
	_release_time(work)
	if not _check(absf(at - AFTER) < 0.02 and bounced.size() == 1
			and absf(bounced[0].y - (2.0 * FLOOR_Y - 280.0 - 480.0 * at)) < 0.3,
			"衝突後に粒子が跳ね返る"):
		editor.free()
		return
	restitution.value = 0.5
	var reduced := _points(work.shot, at)
	_check(reduced.size() == 1 and reduced[0].y > bounced[0].y, "跳ね返りの強さが現在の時刻に反映される")
	restitution.value = 1.0
	_select(response, "止まる")
	var stopped := _points(work.shot, at)
	_check(stopped.size() == 1 and absf(stopped[0].y - FLOOR_Y) < 0.1, "止まるに切り替えると衝突位置に留まる")
	_select(response, "消える")
	_check(_points(work.shot, at).is_empty(), "消えるに切り替えると衝突後の粒子が見えなくなる")
	_select(response, "跳ね返る")

	var contact := Vector2(bounced[0].x, bounced[0].y)
	var sample_points := [contact, GUIDE_SAMPLE]
	var with_guide := await _pixels(canvas, sample_points)
	await _capture("VAHREN_267_EDITOR_CAPTURE")
	var guide := work.find_child("ParticleCollisionGuide", true, false) as CheckButton
	guide.button_pressed = false
	var visible_after := await _pixels(canvas, sample_points)
	_check(_same_color(with_guide[0], visible_after[0]) and not _same_color(with_guide[1], visible_after[1]),
		"ガイドの表示を切っても跳ね返った粒子は変わらない")
	_drag_time(work, BEFORE)
	var visible_before := await _pixels(canvas, sample_points)
	_release_time(work)
	_drag_time(work, AFTER)
	_check(_points(work.shot, work.time) == bounced and await _pixels(canvas, sample_points) == visible_after
		and visible_after[0].r > visible_before[0].r + 0.2, "巻き戻して戻った瞬間も座標と画素が同じ")
	_release_time(work)

	var path := folder.path_join("scenario.json")
	var saved := Author.new()
	if not _check(editor.doc.save(path) == OK and saved.open(path) == OK,
			"戦略作品として保存して開き直す"):
		editor.free()
		return
	var loaded: Dictionary = saved.data.events[0].nodes[0].shot
	_check(_points(loaded, at) == bounced and loaded.tracks[1].emitter.colliders.size() == 2,
		"線分と四角と衝突結果が作品に残る")
	var portable := folder.path_join("exported")
	var moved := folder.path_join("moved")
	if not _check(saved.export_portable(portable) == OK and DirAccess.rename_absolute(portable, moved) == OK
			and DirAccess.remove_absolute(folder.path_join("background.png")) == OK,
			"素材同梱で書き出し、別フォルダーに移して元の背景を取り除く"):
		editor.free()
		return
	editor.free()
	var moved_path := moved.path_join("シナリオ.json")
	var reopened := Author.new()
	if not _check(reopened.open(moved_path) == OK, "移したフォルダーの作品を開く"):
		return
	var moved_shot: Dictionary = reopened.data.events[0].nodes[0].shot
	_check(_points(moved_shot, at) == bounced and FileAccess.file_exists(moved_shot.tracks[0].source),
		"移した作品で衝突結果と同梱した背景を使える")
	var game := Player.new()
	root.add_child(game)
	game.begin(reopened.data.events[0], {})
	game.set_process(false)
	game._canvas.seek(at)
	var strategic := await _pixels(game._canvas, sample_points)
	_check(_same_color(strategic[0], visible_after[0]) and _same_color(strategic[1], visible_after[1]),
		"戦略で再生しても同じ粒子を描き、編集用ガイドは見えない")
	game.free()
	await _check_collision_battle(moved_path, moved_shot, at, visible_after)


func _check_collision_battle(path: String, shot: Dictionary, at: float, editor_pixels: PackedColorArray) -> void:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var map_editor := current_scene
	map_editor.new_tab(24, 18)
	map_editor.set_mode("gimmick")
	var tool = map_editor.tools[map_editor._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_start(1.0)
	tool.seek(0.0)
	var menu: PopupMenu = tool._add_track.get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(i))
			break
	if not _check(_press(tool._props, "演出を読み込む…"), "地図の戦略演出へ保存済みの作品を取り込む"):
		return
	var file := _window(map_editor._ui, "FileDialog") as FileDialog
	if not _check(file != null, "地図の作品選択画面が開く"):
		return
	file.file_selected.emit(ProjectSettings.globalize_path(path))
	await process_frame
	await process_frame
	var chooser := _window(map_editor._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(chooser != null, "取り込む演出を選べる"):
		return
	chooser.confirmed.emit()
	await process_frame
	var map_path := ProjectSettings.globalize_path(folder.path_join("collision-map.json"))
	if not _check(map_editor._export_map(map_path), "演出を取り込んだ戦場を書き出す"):
		return

	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": map_path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	var sim = battle.sim
	var limit := roundi((1.0 + at) / sim.dt)
	for i in range(sim.tick, limit):
		sim.step()
	battle.paused = false
	battle._process(0.0)
	var canvas: Control = battle.gimmick_view._cutscene
	if _check(canvas != null and canvas.visible and absf(canvas.seconds - at) < 0.02,
			"通常戦闘で保存した演出と粒子が表示される"):
		var expected := _points(shot, canvas.seconds)
		var actual := Cuts.particle_points(canvas._pose.particles[0]) if not canvas._pose.particles.is_empty() else PackedVector3Array()
		_check(actual.size() == 1 and actual == expected and actual[0].y < FLOOR_Y,
			"通常戦闘で同じ反射軌道、座標と透明度を得る")
		if not actual.is_empty():
			var pixels := await _pixels(canvas, [Vector2(actual[0].x, actual[0].y), GUIDE_SAMPLE])
			_check(_same_color(pixels[0], editor_pixels[0]) and _same_color(pixels[1], editor_pixels[1]),
				"通常戦闘で同じ粒子を描き、ガイドを描かない")
			await _capture("VAHREN_267_BATTLE_CAPTURE")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


func _drag_guide(canvas: Control, start: Vector2, finish: Vector2) -> void:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view() * canvas._camera_pose()
	var from := transform * start
	var to := transform * finish
	_mouse_click(from, true)
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = to
	event.global_position = to
	event.relative = to - from
	root.push_input(event, true)
	_mouse_click(to, false)


func _near(point: Array, expected: Vector2) -> bool:
	return point.size() == 2 and Vector2(float(point[0]), float(point[1])).distance_to(expected) < 1.0


func _capture(variable: String) -> void:
	var path := OS.get_environment(variable)
	if path.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path) == OK, "確認画像を保存する")


func _remove_fixture(path: String) -> void:
	for directory in DirAccess.get_directories_at(path):
		_remove_fixture(path.path_join(directory))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
