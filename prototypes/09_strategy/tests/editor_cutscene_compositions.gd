# 参照する演出を画面で作り、移動した作品の戦略と戦闘で絵と音を調べる。
extends "res://tests/check_battle_cutscene.gd"

const Compositions := preload("res://scripts/strategy/cutscene_composition.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const BACK := Color("#233450")
const GOLD := Color("#e0a548")
const GREEN := Color("#31cfa0")
const FOCUS := Vector2(720, 520)
const SECOND := Vector2(1240, 500)
const OUTSIDE := Vector2(350, 320)
const ROOT_SHOT := {"event": "chapter", "node": "opening"}

var _received: Dictionary = {}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://compositions-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if await _author(source):
		var map := await _import_map(folder, source)
		if not map.is_empty():
			var portable := _package_composition(folder, source, map)
			if not portable.is_empty():
				await _play_story()
				await _play_battle(portable)
	root.get_node("Bridge").battle_request = {}
	root.get_node("Bridge").core = null
	_remove(folder)
	print("入れ子の演出を作って遊ぶ　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _author(source: String) -> bool:
	for image: Array in [["night.png", BACK], ["gold.png", GOLD], ["green.png", GREEN], ["before.png", Color.RED]]:
		var tile := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
		tile.fill(image[1])
		if tile.save_png(source.path_join(image[0])) != OK:
			return _check(false, "下見用の絵を書き出す")
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 8000
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(16000)
	wav.data = samples
	if not _check(wav.save_to_wav(source.path_join("bell.wav")) == OK, "試験用の音を保存する"):
		return false
	var fixture: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	fixture.intro_events = {}
	var inner := {"duration": 1.25, "tracks": [_track("inside", "portrait", 1.25, source.path_join("green.png"),
		{"x": SECOND.x, "y": SECOND.y + 48.0, "scale": 9.0}), _track("bell", "audio", 1.25, source.path_join("bell.wav"))]}
	var scene := {"duration": 2.0, "tracks": [_track("actor", "portrait", 2.0, source.path_join("before.png"),
		{"x": FOCUS.x, "y": FOCUS.y + 48.0, "scale": 10.0}), _track("bell", "audio", 2.0, source.path_join("bell.wav")),
		{"id": "green", "kind": "composition", "start": 0.5, "end": 1.75, "shot_ref": {"event": "clips", "node": "inner"}}]}
	scene.tracks[0]["keys"] = {"x": [[0.0, FOCUS.x], [1.3, FOCUS.x + 60, "inout"]]}
	var opening := {"duration": 3.0, "tracks": [_track("night", "background", 3.0, source.path_join("night.png"))]}
	var many := {"duration": 1.0, "tracks": []}
	for i in 300:
		many.tracks.append(_track("caption_%d" % i, "caption", 1.0, ""))
	fixture.events = [_event("chapter", "水門の章", "opening", opening),
		_event("clips", "使い回す場面", "scene", scene, [_node("inner", inner)]),
		_event("large", "上限を確かめる場面", "wide", many)]
	var editor := Editor.new()
	editor.initial_data = fixture
	root.add_child(editor)
	if not _check(_press(editor, "イベントを作る"), "戦略地図からイベントの画面を開く"):
		editor.queue_free()
		return false
	var events = editor.get_child(editor.get_child_count() - 1)
	var workbench = events._shot
	workbench.seek(0.25)
	var kind := workbench.find_child("StoryTrackKind", true, false) as OptionButton
	var add := workbench.find_child("StoryTrackAdd", true, false) as Button
	if not _check(add != null and _pick(kind, "composition"), "演出の参照をトラックの一覧から選ぶ"):
		editor.queue_free()
		return false
	add.pressed.emit()
	var dialog := _last_window(workbench, "ConfirmationDialog") as ConfirmationDialog
	if dialog == null:
		editor.queue_free()
		return _check(false, "参照元を選ぶ窓を開く")
	var picker := dialog.find_child("StoryCompositionChoice", true, false) as OptionButton
	_check(not _pick(picker, ROOT_SHOT), "自分の場面は参照元に出ない")
	if not _check(_pick(picker, {"event": "clips", "node": "scene"}), "別イベントの演出を題名で選べる"):
		editor.queue_free()
		return false
	dialog.confirmed.emit()
	await process_frame
	var authored: Dictionary = editor.doc.data
	var shot: Dictionary = authored.events[0].nodes[0].shot
	if not _check(shot.tracks.size() == 2 and shot.tracks[1].shot_ref == {"event": "clips", "node": "scene"},
			"選んだ演出が再生位置に1本の帯として入る"):
		editor.queue_free()
		return false
	var wide := {"event": "large", "node": "wide"}
	shot.tracks.append({"id":"limit", "kind":"composition", "start":0.0, "end":1.0, "layer": 99, "shot_ref":wide})
	_check(workbench._check_composition(wide).contains("512"), "帯を足す前に参照を含む全体の上限を知らせる")
	shot.tracks.pop_back()
	var offset := workbench.find_child("StoryCompositionSourceIn", true, false) as SpinBox
	if not _check(offset != null, "元の演出の開始位置を指定する欄がある"):
		editor.queue_free()
		return false
	offset.value = 0.25
	_check(is_equal_approx(float(shot.tracks[1].source_in), 0.25), "元の演出を0.25秒から使う")
	# 元の場面だけを変更し、親の参照が保たれたまま下見が切り替わることを調べる。
	authored.events[1].nodes[0].shot.tracks[0].source = source.path_join("gold.png")
	events.select_event(1)
	events.select_event(0)
	workbench.select_track(1)
	await process_frame
	_scrub(workbench._timeline, 0.10, 0.75)
	if not _check(is_equal_approx(workbench.time, 0.75) and await _picture(workbench._canvas, true),
			"再生線をドラッグした位置に参照元の変更と、その子の演出が反映される"):
		editor.queue_free()
		return false
	var capture := OS.get_environment("VAHREN_COMPOSITION_CAPTURE")
	if not capture.is_empty():
		_check(root.get_texture().get_image().save_png(capture) == OK, "演出の参照の編集画面を保存する")
	var saved := editor.doc.save(source.path_join(SOURCE)) == OK
	var damaged := authored.duplicate(true)
	damaged.events[0].nodes[0].shot.tracks[1].shot_ref.node = "missing"
	var invalid := source.path_join("repair.json")
	var backup := Editor.Document._write_document(invalid, damaged)
	var recover := Editor.Document.new()
	var accepted := backup == OK and recover.open(invalid, true) == OK
	_check(accepted and recover.save(source.path_join("invalid-output.json")) == ERR_INVALID_DATA,
		"作者の画面では参照切れの草稿を開ける。参照を直すまでは保存を止める")
	editor.queue_free()
	await process_frame
	return _check(saved, "参照するIDと元の開始位置を作品へ保存する")


# 実際のタイムラインの押下・移動・解放を通す。
func _scrub(timeline: Control, from: float, to: float) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(timeline.pixel(from), 10)
	timeline._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.position = Vector2(timeline.pixel(to), 10)
	timeline._gui_input(move)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = move.position
	timeline._gui_input(release)


func _track(id: String, kind: String, length: float, source: String, properties := {}) -> Dictionary:
	return {"id": id, "kind": kind, "source": source, "start": 0.0, "end": length, "properties": properties}


func _node(id: String, shot: Dictionary) -> Dictionary:
	return {"id": id, "title": "灯り " + id, "kind": "shot", "shot": shot, "next": "done"}


func _event(id: String, title: String, main: String, shot: Dictionary, extra := []) -> Dictionary:
	return {"id": id, "name": title, "start": main, "nodes": [_node(main, shot)] + extra
		+ [{"id": "done", "kind": "end", "text": "終わり"}]}


func _pick(picker: OptionButton, value: Variant) -> bool:
	if picker == null:
		return false
	for index in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			return true
	return false


func _import_map(folder: String, source: String) -> String:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var ed := current_scene
	ed.new_tab(24, 18)
	ed.set_mode("gimmick")
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_start(0.0)
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	if not _check(_press(tool._props, "演出を読み込む…"), "戦闘のギミックから演出を取り込む"):
		return ""
	var file := _last_window(ed._ui, "FileDialog") as FileDialog
	file.file_selected.emit(source.path_join(SOURCE))
	await process_frame
	await process_frame
	var dialog := _last_window(ed._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(dialog != null, "保存した演出の一覧が開く"):
		return ""
	dialog.confirmed.emit()
	await process_frame
	var shot: Dictionary = tool.tracks()[0].shot
	if not _check(shot.tracks.size() == 2 and shot.tracks[1].has("shot")
			and not shot.tracks[1].has("shot_ref") and shot.tracks[1].shot.tracks[2].has("shot"),
			"戦闘の台本は2階層分の演出をまとめて取り込む"):
		return ""
	ed.split_view.set_enabled(true)
	tool.seek(0.75)
	if _check(_visible(tool._gv), "真上と斜めの2画面を開いて入れ子の演出を下見する"):
		var canvas: Control = tool._gv._cutscene
		_check(canvas.get_global_rect().is_equal_approx(ed.split_view.space.get_global_rect()) and
			await _picture(canvas, true), "2画面でも地図の表示範囲に同じ絵が重なる")
	var path := folder.path_join(MAP)
	return path if _check(ed._export_map(path), "ゲーム用の地図を書き出す") else ""


func _package_composition(folder: String, source: String, path: String) -> String:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "保存した参照を開き直す"):
		return ""
	doc.get_base("workshop_city").maps.default = path
	var outgoing := folder.path_join("outgoing")
	if not _check(doc.export_portable(outgoing) == OK, "下の階層の絵と音も戦略と戦闘の作品に入れる " + doc.problem):
		return ""
	var received := folder.path_join("received")
	if not _check(DirAccess.rename_absolute(outgoing, received) == OK
			and DirAccess.rename_absolute(source, folder.path_join("offline")) == OK
			and DirAccess.rename_absolute(path, folder.path_join("offline-map.json")) == OK,
			"書き出した作品を移して元の絵と地図が読めない状態にする"):
		return ""
	if not _check(doc.open(received.path_join(SCENARIO)) == OK, "移した作品から戦略の参照と埋め込んだ戦闘の演出を読む"):
		return ""
	_received = doc.data
	var map: String = doc.get_base("workshop_city").maps.default
	var resolved := Compositions.resolve(doc.data.events[0].nodes[0].shot, doc.data, ROOT_SHOT)
	_check(resolved.problem.is_empty() and FileAccess.file_exists(resolved.shot.tracks[1].shot.tracks[2].shot.tracks[1].source),
		"移動先に一番深い子の音声ファイルもある")
	return map


func _play_story() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var player := Player.new()
	player.project = _received
	layer.add_child(player)
	if _check(player.begin(_received.events[0], {}), "プレイヤーの戦略イベントを始める"):
		player.set_process(false)
		var canvas: Control = player._canvas
		canvas.seek(0.1)
		_check(await _picture(canvas, false, false), "親の開始前は背景だけ描く")
		canvas.seek(0.75, true)
		_check(await _picture(canvas, true) and canvas._playing.size() == 2, "入れ子2段の画素と同名の音2本を再生する")
		canvas.seek(0.4)
		_check(await _picture(canvas, false, true) and canvas._playing.is_empty(), "巻き戻すと子の段だけ消え、音は停止する")
		canvas.seek(0.75)
		_check(await _picture(canvas, true), "再び同じ位置に戻すと同じ絵に戻る")
		var edge := FOCUS + Vector2(-90, 0)
		canvas.seek(0.55)
		var first := await _pixel(canvas, edge)
		canvas.seek(1.1)
		var second := await _pixel(canvas, edge)
		_check(_near(first, GOLD) and _near(second, BACK), "同じ子を表示し続けても、動いた絵の端が更新される")
		await _measure(canvas)
	layer.queue_free()
	await process_frame


func _play_battle(path: String) -> void:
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
	_tick_to(battle, 0.75)
	battle._process(0.0)
	var view = battle.gimmick_view
	if _check(_visible(view), "通常戦闘で取り込んだ演出が発動する"):
		_check(await _picture(view._cutscene, true) and view._cutscene._playing.size() == 2,
			"移した戦闘でも戦略と同じ入れ子の絵・音を再生する")
	_tick_to(battle, 3.2)
	battle._process(0.0)
	_check(not _visible(view) and view._cutscene._playing.is_empty(), "演出の終了で戦場に戻り、子の音を止める")
	battle.queue_free()
	await process_frame


func _picture(canvas: Control, grandchild: bool, child := true) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return _near(image.get_pixelv(Vector2i(transform * OUTSIDE)), BACK) and \
		_near(image.get_pixelv(Vector2i(transform * FOCUS)), GOLD if child else BACK) and \
		_near(image.get_pixelv(Vector2i(transform * SECOND)), GREEN if grandchild else BACK)


func _pixel(canvas: Control, point: Vector2) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return root.get_texture().get_image().get_pixelv(Vector2i(transform * point))


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.07 and absf(a.g - b.g) < 0.07 and absf(a.b - b.b) < 0.07


# 同じ二階層を表示しながら再生位置を交互に動かして、描画までの時間を測る。
func _measure(canvas: Control) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var samples := PackedFloat64Array()
	for i in 96:
		await process_frame
		var start := Time.get_ticks_usec()
		canvas.seek(0.70 if i % 2 == 0 else 0.76)
		await RenderingServer.frame_post_draw
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	samples.sort()
	print("演出の参照 1920×1080 階層2 96フレーム p50=%.2fms p95=%.2fms 最大=%.2fms" %
		[samples[48], samples[91], samples[95]])
