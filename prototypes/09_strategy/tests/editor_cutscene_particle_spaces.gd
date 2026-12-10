# 三つの座標を制作・二画面の下見・移設先の通常戦闘で照合する。
extends "res://tests/check_battle_cutscene.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const RIVER := Vector2(12.5, 9.5)
const MAP_LIGHT := Vector2(9.5, 9.5)
const SNOW := Vector2(300, 180)
const CAMERA_SPARK := Vector2(1310, 230)
const AT := 0.6


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://particle-space-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _make_source(source) and await _assign_spaces(source):
		var path := await _map_with_particles(folder, source)
		if not path.is_empty():
			var moved := _package(folder, source, path)
			if not moved.is_empty():
				await _portable_battle(moved)
	root.get_node("Bridge").battle_request = {}
	root.get_node("Bridge").core = null
	_remove(folder)
	print("粒子の座標の画面　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _assign_spaces(source: String) -> bool:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "保存していた演出を開く"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks[0].erase("keys")
	shot.tracks[0].properties = {"opacity": 0.0}
	shot.tracks[1].properties = {"opacity": 0.0}
	shot.tracks.append({"id": "move_camera", "kind": "camera", "start": 0.0, "end": 2.0, "keys":
		{"x": [[0.0, 960.0], [1.0, 1160.0]], "zoom": [[0.0, 1.0], [1.0, 1.25]]}})
	shot.tracks.append(_particle("snow", SNOW, Color.CYAN))
	shot.tracks.append(_particle("spark", CAMERA_SPARK, Color.YELLOW))
	shot.tracks.append(_particle("smoke", Vector2(Cuts.CHANNELS.particle.x, Cuts.CHANNELS.particle.y), Color.MAGENTA))
	var light := _particle("map_light", Vector2(Cuts.CHANNELS.particle.x, Cuts.CHANNELS.particle.y), Color.BLUE)
	light.space = "battle"
	light.anchor = {"cell": [9, 9]}
	light.blend = "add"
	shot.tracks.append(light)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.edit_shot(shot)
	editor.select_track(Workbench.KeyTools.track_index(editor.shot, "snow"))
	_open_settings(editor)
	_check(_choose(editor, "StoryParticleSpace", "画面に固定"), "雪の帯で画面固定を選ぶ")
	editor.select_track(Workbench.KeyTools.track_index(editor.shot, "smoke"))
	if not _check(_choose(editor, "StoryParticleSpace", "戦場の地点・マス"), "煙を戦場の座標にする"):
		editor.queue_free()
		return false
	var cell_x := editor.find_child("StoryParticleAnchorX", true, false) as SpinBox
	var cell_y := editor.find_child("StoryParticleAnchorY", true, false) as SpinBox
	if not _check(cell_x != null and cell_y != null, "マスの横と縦を入力できる"):
		editor.queue_free()
		return false
	cell_x.value = 12
	cell_y.value = 9
	_check(editor._current().anchor.cell == [12, 9], "マスの中心を指定した内容を保存")
	if not _check(_choose(editor, "StoryParticleAnchorKind", "名前付き地点"), "河原の煙を名前付き地点に固定"):
		editor.queue_free()
		return false
	var point := editor.find_child("StoryParticleAnchorPoint", true, false) as LineEdit
	point.text = "river"
	point.text_submitted.emit(point.text)
	editor.seek(0.1)
	var first := await _pixels()
	var start := _spark_at(editor._canvas)
	editor.seek(AT)
	var later := await _pixels()
	var finish := _spark_at(editor._canvas)
	var fixed := _stage_at(editor._canvas, SNOW)
	_check(start.distance_to(finish) > 35 and editor._canvas._pose.particles[0].get("space") == "screen",
		"演出カメラを動かしても画面固定の帯を維持")
	if _headed():
		_check(_cyan(_at(first, fixed)) and _cyan(_at(later, fixed))
			and _yellow(_at(first, start)) and _yellow(_at(later, finish)),
			"演出カメラのパン・拡大に黄色だけが追従し、雪は画面に固定")
		_check(not _pink(_at(later, _stage_at(editor._canvas, Vector2(960, 780)))),
			"戦略演出に戦場の煙の画素が出ない")
	_check(editor._canvas._particle_map_views.is_empty() and editor._canvas._particle_layer == null,
		"戦場のない戦略演出では地点を仮置きせず、加算の描画面も作らない")
	var saved := doc.save(source.path_join(SOURCE)) == OK
	editor.queue_free()
	await process_frame
	return _check(saved, "三つの基準を作業ファイルに保存")


func _particle(id: String, at: Vector2, color: Color) -> Dictionary:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"continuous": false, "bursts": [[0, 1]], "lifetime": 2.0, "speed": 0.0, "gravity": 0.0,
		"lifetime_curves": {"opacity": [[0.0, 100.0], [1.0, 100.0]]},
		"sprite": Cuts.ParticleSprites.pack_png(image.save_png_to_buffer(), Vector2(0.5, 0.5)).sprite}, true)
	return {"id": id, "kind": "particle", "start": 0.0, "end": 2.0, "emitter": emitter,
		"properties": {"x": at.x, "y": at.y, "size": 46.0}}


func _map_with_particles(folder: String, source: String) -> String:
	var author := Editor.Document.new()
	_check(author.open(source.path_join(SOURCE)) == OK
		and author.data.events[0].nodes[0].shot.tracks.any(func(track: Dictionary) -> bool:
			return track.id == "smoke" and track.get("anchor", {}).get("point") == "river"), "名前付き地点を再読込")
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var ed := current_scene
	ed.new_tab(24, 18)
	ed.map.points["river"] = RIVER
	ed.set_mode("gimmick")
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_start(0.0)
	var menu: PopupMenu = tool._add_track.get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(i))
			break
	if not _check(_press(tool._props, "演出を読み込む…"), "地図のギミックで作成済みの演出を読み込む"):
		return ""
	var file := _last_window(ed._ui, "FileDialog") as FileDialog
	file.file_selected.emit(source.path_join(SOURCE))
	await process_frame
	await process_frame
	var choose := _last_window(ed._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(choose != null, "シナリオの場面を選べる"):
		return ""
	choose.confirmed.emit()
	await process_frame
	ed.map.points.erase("river")
	tool._build_props()
	_check(tool._props.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.text.contains("smoke") and label.text.contains("river")), "欠けた地点の名前と該当の帯を地図の欄へ表示")
	ed.map.points["river"] = RIVER
	tool._build_props()
	_check(not tool._props.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.text.contains("smoke") and label.text.contains("river")), "地点を戻し設定欄を開き直すと案内が消える")
	var split = ed.split_view
	split.set_enabled(true)
	split.set_linked(false)
	for kind: String in ["top", "iso"]:
		split.activate_kind(kind)
		split.look_at(RIVER)
	tool.seek(AT)
	var canvas = tool._gv._cutscene
	var before := await _pixels()
	var expected := _panes(ed)
	_check(_positions_match(canvas, expected), "真上と斜めの投影から河原の地点を取得")
	if _headed():
		_check(expected[0].distance_to(expected[1]) > 100 and _pink(_at(before, expected[0]))
			and _pink(_at(before, expected[1])) and _cyan(_at(before, _stage_at(canvas, SNOW))),
			"真上・斜めの各地点と画面固定の雪を同じ下見に表示")
		var additive := _panes(ed, MAP_LIGHT)
		_check(_at(before, additive[0]).b > 0.9 and _at(before, additive[1]).b > 0.9,
			"マスに固定した加算の粒子も両方の地図に出る")
	split.activate_kind("top")
	split.look_at(RIVER + Vector2(2.0, 0.0))
	ed.set_zoom_scale(ed.camera.zoom.x * 1.3)
	split.sync()
	var after := await _pixels()
	var moved := _panes(ed)
	_check(expected[0].distance_to(moved[0]) > 10 and expected[1].is_equal_approx(moved[1])
		and _positions_match(canvas, moved), "真上だけパン・拡大すると、その地点だけが移動")
	if _headed():
		_check(_pink(_at(after, moved[0])) and _pink(_at(after, moved[1])), "表示した粒子もそれぞれの地点に追従")
	tool.seek(1.15)
	tool.seek(AT)
	var rewind := await _pixels()
	_check(_positions_match(tool._gv._cutscene, moved), "巻き戻した下見が同じ地点を解決")
	if _headed():
		_check(_at(after, moved[0]) == _at(rewind, moved[0]) and _at(after, moved[1]) == _at(rewind, moved[1]),
			"前後へシークしても両方の地点の画素が戻る")
	var capture := OS.get_environment("VAHREN_PARTICLE_SPACE_CAPTURE")
	if _headed() and not capture.is_empty():
		_check(rewind.save_png(capture) == OK, "真上と斜めの実画面を保存")
	var path := folder.path_join(MAP)
	return path if _check(ed._export_map(path), "地点・粒子を含む地図を書き出す") else ""


func _portable_battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, AT)
	battle._process(0.0)
	var view = battle.gimmick_view
	if _check(_visible(view) and battle.sim.map.points.get("river") == RIVER, "移設先の通常戦闘で地点と演出を読み込む"):
		var world: Vector2 = battle.view.world(RIVER.x, RIVER.y, battle.view.renderer.ground_at(RIVER.x, RIVER.y))
		battle.camera.position = world
		battle.camera.force_update_scroll()
		var initial := await _pixels()
		var first: Vector2 = battle.view.get_global_transform_with_canvas() * world
		var snow := _stage_at(view._cutscene, SNOW)
		battle.camera.position += Vector2(85.0, -40.0)
		battle.camera.zoom = Vector2(3, 3)
		battle.camera.force_update_scroll()
		var moved := await _pixels()
		var second: Vector2 = battle.view.get_global_transform_with_canvas() * world
		_check(first.distance_to(second) > 30.0 and _positions_match(view._cutscene, [second]),
			"実戦カメラでもパン・拡大後を投影")
		if _headed():
			_check(_pink(_at(initial, first)) and _pink(_at(moved, second))
				and _cyan(_at(initial, snow)) and _cyan(_at(moved, snow)), "実戦カメラを動かすと河原の煙だけが移動し雪は固定")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


func _open_settings(editor: Control) -> void:
	if editor.find_child("StoryParticleSpace", true, false) != null:
		return
	for button: Button in editor._fields.find_children("*", "Button", true, false):
		if button.text.contains("素材と時間"):
			button.pressed.emit()
			return


func _choose(editor: Control, id: String, label: String) -> bool:
	var picker := editor.find_child(id, true, false) as OptionButton
	if picker == null:
		return false
	for i in picker.item_count:
		if picker.get_item_text(i) == label:
			picker.select(i)
			picker.item_selected.emit(i)
			return true
	return false


func _pixels() -> Image:
	await process_frame
	if not _headed():
		await process_frame
		return Image.new()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _headed() -> bool:
	return DisplayServer.get_name() != "headless"


func _positions_match(canvas: Control, expected: Array) -> bool:
	var projections: Array = canvas._particle_map_views.get("smoke", [])
	if projections.size() != expected.size():
		return false
	for i in expected.size():
		if not projections[i].at.is_equal_approx(expected[i]):
			return false
	return true


func _panes(ed: Node, cell := RIVER) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for kind: String in ["top", "iso"]:
		var pane = ed.split_view.pane(kind)
		result.append(pane.get_global_transform_with_canvas() * pane.project_ground(cell))
	return result


func _stage_at(canvas: Control, logical: Vector2) -> Vector2:
	return canvas.get_global_transform_with_canvas() * (canvas._stage_view() * logical)


func _spark_at(canvas: Control) -> Vector2:
	return _stage_at(canvas, canvas._camera_pose() * CAMERA_SPARK)


func _at(image: Image, point: Vector2) -> Color:
	var px := Vector2i(point)
	return image.get_pixelv(px) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(px) else Color.BLACK


func _cyan(color: Color) -> bool:
	return color.r < 0.2 and color.g > 0.85 and color.b > 0.85


func _yellow(color: Color) -> bool:
	return color.r > 0.85 and color.g > 0.85 and color.b < 0.2


func _pink(color: Color) -> bool:
	return color.r > 0.85 and color.g < 0.2 and color.b > 0.85
