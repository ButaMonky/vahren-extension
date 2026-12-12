# 演出の粒子を時刻で進め、巻き戻し、保存してゲームの演出から開く試験。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const STAGE := Vector2(1920, 1080)
const BACKDROP := Color("#243348")
const PARTICLE_COLOR := Color("#ff9b39")

var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_motion()
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(STAGE)
		folder = "user://cutscene-particles-%d" % Time.get_ticks_usec()
		DirAccess.make_dir_recursive_absolute(folder)
		await _check_authoring()
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	await process_frame
	print("演出の粒子　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 誕生したときの発生位置、速度と重力、寿命に沿う透明度を解析値と比べる。
func _check_motion() -> void:
	var track := {
		"id": "embers", "kind": "particle", "start": 1.0, "end": 2.75,
		"emitter": {"rate": 2, "lifetime": 1.0, "angle": 90.0, "spread": 0.0,
			"speed": 100.0, "gravity": 20.0, "seed": 5},
		"properties": {"size": 12.0, "opacity": 0.8, "color": "#ff8040"},
		"keys": {"x": [[0.0, 100.0], [1.0, 140.0]], "y": [[0.0, 200.0], [1.0, 220.0]],
			"size": [[0.0, 12.0], [1.0, 20.0]], "color": [[0.0, "#ff0000"], [1.0, "#0000ff"]]},
	}
	var shot := {"duration": 3.0, "tracks": [track]}
	if not _check(Cuts.validate(shot).is_empty(), "粒子の設定とキーを検査できる"):
		return
	_check(_points(shot, 0.99).is_empty(), "帯の開始前に粒子はない")
	var initial := _points(shot, 1.0)
	_check(initial.size() == 1 and _has_point(initial, Vector3(100, 200, 0.8)), "帯の始まりで最初の粒子が出る")
	var middle: Dictionary = Cuts.sample(shot, 1.75).particles[0]
	var active := Cuts.particle_points(middle)
	_check(active.size() == 2 and _has_point(active, Vector3(175, 205.625, 0.2))
		and _has_point(active, Vector3(145, 210.625, 0.6)),
		"二粒の初期位置・加速・個別の寿命と透明度が合う")
	_check(is_equal_approx(float(middle.pose.size), 18.0) and _same_color(middle.pose.color, Color.RED.lerp(Color.BLUE, 0.75)),
		"大きさと色は今の再生位置のキーで変わる")
	var after := _points(shot, 2.0)
	_check(after.size() == 2 and not _has_point(after, Vector3(200, 210, 0)), "寿命に届いた粒は消える")
	_check(_points(shot, 2.75).is_empty(), "場面の途中で終わる帯は終点で消える")
	track.end = 3.0
	_check(not _points(shot, 3.0).is_empty(), "場面の終点と同じ長さの帯は最終コマも表示する")
	track.emitter.spread = 60.0
	var random_pose := _points(shot, 1.9)
	_points(shot, 2.8)
	_check(_points(shot, 1.9) == random_pose, "途中から戻っても同じ種の粒は同じ並びと位置に戻る")
	track.emitter.seed = 86
	_check(_points(shot, 1.9) != random_pose, "種を変更すると方向の散らばりが変わる")
	for bad: Array in [["rate", 0], ["lifetime", 4.5], ["angle", 361], ["spread", 181],
			["speed", -1], ["gravity", -1201], ["seed", 0.5]]:
		var before: Variant = track.emitter[bad[0]]
		track.emitter[bad[0]] = bad[1]
		_check(not Cuts.validate(shot).is_empty(), "%s の範囲外の値は保存できない" % bad[0])
		track.emitter[bad[0]] = before
	track.emitter.rate = 60
	track.emitter.lifetime = 4.0
	track.end = 7.0
	shot.duration = 7.0
	_check(_points(shot, 6.25).size() == 240, "発生数と寿命の上限でも同時表示は240粒まで")


func _points(shot: Dictionary, at: float) -> PackedVector3Array:
	var frames: Array = Cuts.sample(shot, at).particles
	return Cuts.particle_points(frames[0]) if not frames.is_empty() else PackedVector3Array()


func _has_point(points: PackedVector3Array, exact: Vector3) -> bool:
	for point: Vector3 in points:
		if point.is_equal_approx(exact):
			return true
	return false


# 制作画面のボタン、設定欄、実際のタイムライン、ゲームの描画を通す。
func _check_authoring() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = _art()
	root.add_child(editor)
	editor._open_events()
	var panels := editor.get_child(editor.get_child_count() - 1)
	var work = panels._shot
	var canvas: Control = work._canvas
	await process_frame
	var baseline := await _pixels(canvas, [Vector2(960, 490), Vector2(700, 700)])
	if not _check(_select(work._kinds, "粒子") and _press(work, "トラックを足す"), "制作画面から粒子を足す"):
		editor.free()
		return
	if work.find_child("ParticleEmitter_rate", true, false) == null:
		_press(work._fields, "素材と時間", true)
	if not _check(work.find_child("ParticleEmitter_rate", true, false) != null, "粒子の素材と時間を開く"):
		editor.free()
		return
	var entered := true
	var values := {"rate": 3, "lifetime": 1.4, "angle": 90, "spread": 0, "speed": 170, "gravity": 0, "seed": 73}
	for key: String in values:
		var field := work.find_child("ParticleEmitter_" + key, true, false) as SpinBox
		if field == null:
			entered = false
		else:
			field.value = values[key]
	var track: Dictionary = work.shot.tracks.back()
	var saved_values: Dictionary = track.get("emitter", {})
	for key: String in values:
		entered = is_equal_approx(float(saved_values.get(key, -9999)), float(values[key])) and entered
	_check(entered and track.kind == "particle", "発生数・寿命・方向・広がり・速さ・重力・種を画面で設定する")

	var keys_ok := _channel(work, "x") and _set_number(work, work._row_title(work.channel, work._current()), 960)
	keys_ok = _channel(work, "y") and _set_number(work, work._row_title(work.channel, work._current()), 490) and keys_ok
	keys_ok = _channel(work, "opacity") and _set_number(work, work._row_title(work.channel, work._current()), 1.0) and keys_ok
	keys_ok = _channel(work, "size") and keys_ok
	for pair: Array in [[0.0, 16.0], [1.0, 48.0]]:
		work.seek(pair[0])
		keys_ok = _press(work._fields, "再生位置にキーを足す") and keys_ok
		var size_field := work.find_child("ParticleSizeKeyValue", true, false) as SpinBox
		if size_field == null:
			keys_ok = false
		else:
			size_field.value = pair[1]
	keys_ok = _channel(work, "color") and keys_ok
	work.seek(0.0)
	keys_ok = _press(work._fields, "再生位置にキーを足す") and keys_ok
	var color := _field(work._fields, "キーの値") as ColorPickerButton
	if color == null:
		keys_ok = false
	else:
		color.color = PARTICLE_COLOR
		color.color_changed.emit(PARTICLE_COLOR)
	if not _check(keys_ok and track.keys["size"].size() == 2 and track.keys.color.size() == 1,
		"大きさと色を項目から選び、キーとして設定する"):
		editor.free()
		return

	await process_frame
	_drag_time(work, 1.0)
	var at: float = work.time
	var points := _points(work.shot, at)
	if not _check(absf(at - 1.0) < 0.02 and not points.is_empty(), "タイムラインをドラッグするとその場で粒子を下見する"):
		_release_time(work)
		editor.free()
		return
	var latest := points[points.size() - 1]
	var check_at := [Vector2(latest.x, latest.y), Vector2(700, 700)]
	var pixels := await _pixels(canvas, check_at)
	_release_time(work)
	_check(pixels[0].r > baseline[0].r + 0.18 and _same_color(pixels[1], baseline[1]), "実際に粒子の色を描き、離れた背景を変えない")
	var capture := OS.get_environment("VAHREN_CUTSCENE_PARTICLES_CAPTURE")
	if not capture.is_empty():
		_check(root.get_texture().get_image().save_png(capture) == OK, "粒子の制作画面を撮る")
	work.seek(2.0)
	work.seek(at)
	_check(await _pixels(canvas, check_at) == pixels, "巻き戻して同じ時刻に戻ると画素も同じ")

	var path := folder.path_join("scenario.json")
	var saved := Author.new()
	if _check(editor.doc.save(path) == OK and saved.open(path) == OK, "演出を戦略作品として保存して開き直す"):
		var loaded: Dictionary = saved.data.events[0].nodes[0].shot
		_check(_points(loaded, at) == points and loaded.tracks.back().keys.has("size"),
			"保存した粒子の数値とキーを再現する")
		var game := Player.new()
		root.add_child(game)
		game.begin(saved.data.events[0], {})
		game.set_process(false)
		game._canvas.seek(at)
		var runtime := await _pixels(game._canvas, check_at)
		_check(_same_color(runtime[0], pixels[0]) and _same_color(runtime[1], pixels[1]), "ゲーム内の演出でも同じ時刻に同じ色を描く")
		game.free()
		editor.free()
		await _check_battle(path, loaded, pixels)
	else:
		editor.free()


# 保存した演出を地図のトラックから取り込み、通常の戦闘で再生する。
func _check_battle(path: String, shot: Dictionary, editor_pixels: PackedColorArray) -> void:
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
	if not _check(_press(tool._props, "演出を読み込む…"), "地図の戦略演出トラックで保存済みの粒子を選ぶ"):
		return
	var file := _window(map_editor._ui, "FileDialog") as FileDialog
	if not _check(file != null, "戦略作品を開く画面が出る"):
		return
	file.file_selected.emit(ProjectSettings.globalize_path(path))
	await process_frame
	await process_frame
	var chooser := _window(map_editor._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(chooser != null, "保存した作品から演出を選べる"):
		return
	chooser.confirmed.emit()
	await process_frame
	var map_path := ProjectSettings.globalize_path(folder.path_join("particle-map.json"))
	if not _check(map_editor._export_map(map_path), "粒子を取り込んだ地図をゲーム用に書き出す"):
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
	var limit := roundi(2.0 / sim.dt)
	for i in range(sim.tick, limit):
		sim.step()
	battle.paused = false
	battle._process(0.0)
	var canvas: Control = battle.gimmick_view._cutscene
	if _check(canvas != null and canvas.visible and is_equal_approx(canvas.seconds, 1.0),
			"通常戦闘の2秒で台本開始から1秒の演出が出る"):
		var expected := _points(shot, 1.0)
		var actual := Cuts.particle_points(canvas._pose.particles[0]) if not canvas._pose.particles.is_empty() else PackedVector3Array()
		_check(actual == expected, "通常戦闘で保存と同じ粒子の座標と濃さになる")
		var latest := expected[expected.size() - 1]
		var pixels := await _pixels(canvas, [Vector2(latest.x, latest.y), Vector2(700, 700)])
		_check(_same_color(pixels[0], editor_pixels[0]) and _same_color(pixels[1], editor_pixels[1]),
			"通常戦闘でも編集時と同じ色の粒子を描く")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


# 取り込みの現在の画面を探す。
func _window(parent: Node, kind: String) -> Window:
	for child in parent.get_children():
		if child.is_class(kind):
			return child
	return null


# 外部の素材を使わず、粒子と背景の色の違いが見える場面を用意する。
func _art() -> Dictionary:
	var path := folder.path_join("background.png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(BACKDROP)
	image.save_png(path)
	return {"duration": 3.0, "tracks": [
		{"id": "dock", "kind": "background", "source": path, "start": 0.0, "end": 3.0, "properties": {}, "keys": {}},
		{"id": "title", "kind": "text", "start": 0.0, "end": 3.0,
			"properties": {"x": 960.0, "y": 610.0, "text": "港を照らす火の粉"}, "keys": {}},
	]}


func _channel(work, id: String) -> bool:
	var choices := _field(work._fields, "項目") as OptionButton
	return choices != null and _select(choices, Workbench.PROPS[id])


func _set_number(work, label: String, value: float) -> bool:
	var field := _field(work._fields, label) as SpinBox
	if field == null:
		return false
	field.value = value
	return true


func _field(parent: Node, label: String) -> Node:
	for node in parent.get_children():
		if node is Label and node.text == label and node.get_index() + 1 < parent.get_child_count():
			return parent.get_child(node.get_index() + 1)
	return null


func _select(menu: OptionButton, label: String) -> bool:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			menu.select(i)
			menu.item_selected.emit(i)
			return true
	return false


func _press(parent: Node, label: String, suffix := false) -> bool:
	for child: Button in parent.find_children("*", "Button", true, false):
		if child.text == label or (suffix and child.text.ends_with(label)):
			child.pressed.emit()
			return true
	return false


# 離す前に表示を読むため、押して動かす操作と離す操作を分ける。
func _drag_time(work, at: float) -> void:
	var timeline = work._timeline
	var start: Vector2 = timeline.get_global_transform_with_canvas() * Vector2(timeline.pixel(work.time + 0.001), 10)
	var finish: Vector2 = timeline.get_global_transform_with_canvas() * Vector2(timeline.pixel(at + 0.001), 10)
	_mouse_click(start, true)
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = finish
	event.global_position = finish
	event.relative = finish - start
	root.push_input(event, true)


func _release_time(work) -> void:
	var timeline = work._timeline
	_mouse_click(timeline.get_global_transform_with_canvas() * Vector2(timeline.pixel(work.time + 0.001), 10), false)


func _mouse_click(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _pixels(canvas: Control, points: Array) -> PackedColorArray:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var colors := PackedColorArray()
	for at: Vector2 in points:
		colors.append(image.get_pixelv(Vector2i(transform * at)))
	return colors


func _same_color(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.025 and absf(a.g - b.g) < 0.025 and absf(a.b - b.b) < 0.025


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: ", label)
	return ok
