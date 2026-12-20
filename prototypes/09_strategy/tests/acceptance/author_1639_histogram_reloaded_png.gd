# The stopped author preview and its open histogram must sample the same validated PNG.
extends "res://tests/acceptance/author_reload_visible_portrait_png.gd"

const VIOLET := Color("8645d6")
var checks := 0
var errors := 0


func _assert(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("1639 FAIL: ", label)
	else:
		print("1639 OK: ", label)


func _palette(view: Viewport, target: Color) -> int:
	var picture := view.get_texture().get_image()
	var found := 0
	for y in range(0, picture.get_height(), 2):
		for x in range(0, picture.get_width(), 2):
			if picture.get_pixel(x, y).to_rgba32() == target.to_rgba32():
				found += 1
	return found


func _same_color(graph: Control, rgb: Color, old: Color, tag: String) -> void:
	await create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	var gpu_ok := _palette(root, rgb) > 100 and _palette(root, old) == 0
	_assert(gpu_ok, tag + " / normal preview pixels")
	if not is_instance_valid(graph._surface) or graph.channels.size() != 4:
		_assert(false, tag + " / histogram did not sample")
		return
	var channel_ok: bool = graph.channels[1][rgb.r8] >= 25 and graph.channels[2][rgb.g8] >= 25 \
		and graph.channels[3][rgb.b8] >= 25 and graph.channels[1][old.r8] == 0 \
		and graph.channels[2][old.g8] == 0 and graph.channels[3][old.b8] == 0
	var old_n: int = _palette(graph._surface.get_viewport(), old)
	var new_n: int = _palette(graph._surface.get_viewport(), rgb)
	print("1639 ", tag, " surface new/old=", new_n, "/", old_n,
		" new bins=", [graph.channels[1][rgb.r8], graph.channels[2][rgb.g8], graph.channels[3][rgb.b8]])
	_assert(channel_ok and new_n > 100 and old_n == 0, tag + " / actual monitor image and distribution agree")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("1639: run on an isolated graphical desktop for the pixel comparison")
		quit(0)
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var fixture := OS.get_temp_dir().path_join("dot-1639-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(fixture) != OK:
		quit(1)
		return
	var main := _portrait(fixture, FRONT, RED_1212, Vector2(805.0, 720.0))
	var neighbor := _portrait(fixture, REAR, OTHER_1212, Vector2(1115.0, 750.0))
	var path: String = main.source
	var other: String = neighbor.source
	var sound_path := fixture.path_join("control.wav")
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 8000
	var bytes := PackedByteArray()
	bytes.resize(64000)
	bytes.encode_s16(8000, 8192)
	wave.data = bytes
	if wave.save_to_wav(sound_path) != OK:
		quit(1)
		return
	_shot = {"duration": 4.0, "layer_order": "free", "tracks": [neighbor, main,
		{"id": "sound-control", "kind": "audio", "source": sound_path, "start": 0.0, "end": 4.0, "properties": {}}]}
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work.add_short_text()
	_work._settings_open = false
	_work.select_track(_index(FRONT))
	_work.seek(PLAYHEAD)
	await _wait1212()
	var controls := await _open_author_materials1212()
	if controls.has("hold"):
		printerr(controls)
		quit(1)
		return
	_work._panel_layout._set_open("histogram", true)
	await _wait1212()
	var graph: Control = _work._panel_layout._panels.histogram
	var canvas: Control = _work._canvas
	var reload := _work.find_child("StoryReloadPortraitPng", true, false) as Button
	var status := _work.find_child("StoryReloadPortraitPngStatus", true, false) as Label
	var inspector: ScrollContainer = _work._inspector.contents
	var original_shot := _work.shot.duplicate(true)
	var neighbor_tex := _texture1212(canvas, other)
	var sound: AudioStream = canvas._audio_source_stream(sound_path)
	var original := _state1212(canvas)
	_assert(sound != null and not neighbor_tex.is_empty(), "independent audio and neighboring portrait ready")
	await _same_color(graph, RED_1212, BLUE_1212, "initial")
	if not is_instance_valid(graph._surface) or reload == null or status == null:
		quit(1)
		return
	var surface_id: int = graph._surface.get_instance_id()
	var neighbor_id: int = graph._surface._textures[other].get_instance_id()
	var dims: Vector2i = _texture1212(canvas,path).size
	_assert(_rewrite1212(path, BLUE_1212, dims), "overwrite same-size source")
	_assert((await _left1212(reload, inspector)).get("pressed") == [1], "real input uses existing reload")
	await _same_color(graph, BLUE_1212, RED_1212, "same-size open reload")
	_assert(surface_id == graph._surface.get_instance_id() and neighbor_id == graph._surface._textures[other].get_instance_id()
		and is_same(graph._surface._textures[path],canvas._textures[path]), "open monitor retains its painter and neighbor and shares only the accepted texture")
	var blue: Texture2D = canvas._textures[path]
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("Not a PNG")
	broken.close()
	_assert((await _left1212(reload, inspector)).get("pressed") == [1], "broken PNG is handled by same control")
	await _same_color(graph, BLUE_1212, RED_1212, "rejected image")
	_assert(status.text.contains("開けません") and is_same(blue,graph._surface._textures[path]), "reject does not replace monitor texture")
	_assert(_rewrite1212(path, GREEN_1212, Vector2i(61,79)), "overwrite different-size source")
	_assert((await _left1212(reload, inspector)).get("pressed") == [1], "valid different size uses same entry")
	await _same_color(graph, GREEN_1212, BLUE_1212, "different-size open reload")
	_assert(_state1212(canvas)==original and _texture1212(canvas,other)==neighbor_tex \
		and is_same(canvas._audio_source_stream(sound_path), sound) \
		and canvas._textures[path].get_size() == Vector2(61,79), "state, other picture/audio, and updated size are correct")
	_work._panel_layout._set_open("histogram", false)
	await _wait1212()
	_assert(not graph.is_visible_in_tree() and graph._surface == null, "closed monitor releases its image")
	_assert(_rewrite1212(path, VIOLET, Vector2i(77,70)), "overwrite while monitor closed")
	_assert((await _left1212(reload, inspector)).get("pressed") == [1] and graph._surface == null, "reload while closed does not allocate a monitor")
	_work._panel_layout._set_open("histogram", true)
	await _same_color(graph, VIOLET, GREEN_1212, "normal reopen")
	var undo_ok := _work.undo_edit()
	var redo_ok := _work.redo_edit()
	_assert(undo_ok and redo_ok and _work.shot == original_shot
		and _work.get_edit_history().position == original.history.position, "normal Undo/Redo entries retained")
	_work.seek(PLAYHEAD)
	_work._play.pressed.emit()
	var play_deadline := Time.get_ticks_msec() + 4000
	while not _work._playing and Time.get_ticks_msec() < play_deadline:
		await process_frame
	_work.set_process(false)
	_work._process(0.2)
	print("1639 playback state ", _work._playing, " at ", _work.time, " / ", _work._canvas._playing.keys())
	_assert(_work._playing and _work.time > PLAYHEAD and _work._canvas._pose.audio.any(func(sample:Dictionary) -> bool: return sample.id == "sound-control"), "normal playback advances with the existing audio track")
	_work.pause()
	_work.free()
	for temporary: String in [path, other, sound_path]:
		DirAccess.remove_absolute(temporary)
	DirAccess.remove_absolute(fixture)
	print("HIST1639 total=", checks, " failures=", errors)
	quit(int(errors != 0))
