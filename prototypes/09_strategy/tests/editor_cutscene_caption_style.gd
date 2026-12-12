# 作者が字幕を作り、逆シークと通常の戦略・戦闘で同じ時刻の表示を確かめる。
extends "res://tests/editor_cutscene_camera_shake.gd"

const EventView := preload("res://scripts/strategy/scenario_event_view.gd")
const FIRST := "みはり"
const SECOND := "わたり"
const LONG := "日が暮れる前に石橋を渡ります。灯を落とさず、川沿いの小道を進んでください。"
const REPLY := "わかりました。先に門を開けます。"
const FILL := Color("#ffdb81")
const EDGE := Color("#6840b8")
# #1545：二人目の帯には一人目と別の縁色を付け、戦場で切り替わった後の帯の縁色を確かめる。
const REPLY_EDGE := Color("#e0287c")
const SAMPLE_TIME := 1.42
const OLD_STAGE := Rect2(690, 888, 540, 56)


func _run() -> void:
	_check_caption_samples()
	var folder := OS.get_temp_dir().path_join("vahren-caption-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var shot := await _make_captions()
	if not shot.is_empty():
		if DisplayServer.get_name() != "headless":
			await _check_render_sizes(shot)
		shot.tracks.append({"id": "old_bottom", "kind": "text", "start": 0.0, "end": 4.0,
			"properties": {"text": "旧字幕はこの位置です"}})
		if DisplayServer.get_name() != "headless":
			await _check_story_footer(shot)
		var path := _save(folder, shot)
		if not path.is_empty():
			await _play_captions(path)
	_print_result()


func _print_result() -> void:
	print("字幕編集：成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))


func _check_caption_samples() -> void:
	var plain := {"duration": 2.0, "tracks": [
		{"id": "old", "kind": "text", "start": 0.0, "end": 2.0,
			"properties": {"text": "旧字幕\n手動改行", "x": 930, "y": 910}}]}
	var old: Dictionary = Cuts.sample(plain, 0.7).texts[0]
	_check(Cuts.validate(plain).is_empty() and old.pose.text == "旧字幕\n手動改行" and old.pose.x == 930
		and old.pose.y == 910, "text 形式の帯のIDと本文・位置を開ける")
	_check(old.get("visible_characters", -2) == -1 and old.pose.get("line_width", -1) == 0
		and old.pose.get("outline_size", -1) == 7, "text は全文で行幅省略・縁取り7")
	var keyed := plain.duplicate(true)
	keyed.tracks[0].keys = {"text": [[0.5, "既存のキー", "step"]]}
	_check(not Cuts.validate(keyed).is_empty(), "本文にはキーを打てない")
	keyed.tracks[0].keys = {"reveal_speed": [[0.5, 16.0, "step"]]}
	_check(not Cuts.validate(keyed).is_empty(), "文字送り速度にはキーを打てない")
	var quick := {"duration": 3.0, "tracks": [
		{"id": "story", "kind": "text", "start": 0.25, "end": 1.5, "speaker": FIRST,
			"properties": {"text": LONG, "reveal_speed": 30.0, "outline_color": "#e13cfe"}},
		{"id": "reply", "kind": "text", "start": 1.5, "end": 3.0, "speaker": SECOND,
			"properties": {"text": REPLY, "reveal_speed": 20.0}}]}
	if not _check(Cuts.validate(quick).is_empty(), "話者・色・速度を保存できる text 形式"):
		return
	_check(_caption(quick, 0.25).visible_characters == 0 and _caption(quick, 0.50).visible_characters == 7,
		"帯の開始時刻から文字が増える")
	_check(_caption(quick, 1.0).visible_characters == 22, "文字の速さで積算する")
	_check(_caption(quick, 1.5).visible_characters == 0 and _caption(quick, 2.0).visible_characters == 10,
		"次の帯で文字送りを始め直す")
	var split := Cuts.split_track(quick, 0, 0.8, "right")
	_check(split.problem.is_empty() and _caption(split.shot, 1.0).visible_characters == 22,
		"帯分割後も文字送りの元の時刻を保つ")
	var frame: Dictionary = quick.tracks[0]
	frame.keys = {}
	frame.keys.x = [[0.0, 600.0], [1.0, 800.0]]
	frame.keys.line_width = [[0.0, 400.0], [1.0, 600.0]]
	frame.keys.color = [[0.0, "#000000ff"], [1.0, "#ffffffff"]]
	frame.keys.outline_color = [[0.0, "#ff0000ff"], [1.0, "#0000ffff"]]
	var style: Dictionary = _caption(quick, 0.75).pose
	_check(style.x == 700.0 and style.line_width == 500.0
		and style.color.is_equal_approx(Color(0.5, 0.5, 0.5)) and style.outline_color.is_equal_approx(Color(0.5, 0.0, 0.5)),
		"字幕の位置・行幅・文字色・縁色をキー間で補間する")
	var invalid := quick.duplicate(true)
	invalid.tracks[0].properties.line_width = -1
	_check(not Cuts.validate(invalid).is_empty(), "負の行幅を拒む")
	invalid = quick.duplicate(true)
	invalid.tracks[0].properties.outline_color = "色の指定ではない"
	_check(not Cuts.validate(invalid).is_empty(), "不正な縁色を拒む")


func _make_captions() -> Dictionary:
	var panel := Workbench.new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration": 4.0, "tracks": []}
	panel.edit_shot(shot)
	var kind := panel._kinds
	for i in kind.item_count:
		if kind.get_item_metadata(i) == "text":
			kind.select(i)
			break
	_press_named(panel, "StoryTrackAdd")
	await process_frame
	if not _check(panel.find_child("TextBody", true, false) != null, "編集画面の項目から字幕を設定できる"):
		panel.queue_free()
		return {}
	_set_body(panel, LONG, FIRST)
	_set_caption(panel, "x", 930.0)
	_set_caption(panel, "y", 525.0)
	_set_caption(panel, "line_width", 460.0)
	_set_caption(panel, "color", FILL)
	_set_caption(panel, "outline_color", EDGE)
	_set_caption(panel, "outline_size", 8.0)
	panel._edit_property_row(22.0, String(panel._current().id), "reveal_speed")
	shot.tracks[0].end = 2.0
	_seek(panel, 2.0)
	panel.add_short_text()
	await process_frame
	_set_body(panel, REPLY, SECOND)
	# 二人目も一人目と同じ会話の位置に置く。既定の下端のままだと戦場の確認範囲から外れる。
	_set_caption(panel, "x", 930.0)
	_set_caption(panel, "y", 525.0)
	_set_caption(panel, "outline_color", REPLY_EDGE)
	panel._edit_property_row(32.0, String(panel._current().id), "reveal_speed")
	_check(Cuts.validate(shot).is_empty() and shot.tracks.size() == 2 and _caption(shot, SAMPLE_TIME).speaker == FIRST
		and _caption(shot, 2.35).speaker == SECOND and _caption(shot, 2.35).pose.text == REPLY,
		"二人の会話と切替時刻を画面から設定")
	var reply_pose: Dictionary = _caption(shot, 2.35).pose
	_check(Color(_caption(shot, SAMPLE_TIME).pose.outline_color).is_equal_approx(EDGE)
		and Color(reply_pose.outline_color).is_equal_approx(REPLY_EDGE)
		and reply_pose.x == 930.0 and reply_pose.y == 525.0,
		"二人目の帯に一人目と同じ位置と別の縁色を画面から設定")
	_seek(panel, 0.4)
	var early: Dictionary = panel._canvas._pose.texts[0]
	_seek(panel, SAMPLE_TIME)
	var later: Dictionary = panel._canvas._pose.texts[0]
	_check(later.visible_characters > early.visible_characters and int(later.pose.line_width) == 460,
		"定規から時刻を進めると文字送りを下見できる")
	_seek(panel, 3.4)
	_seek(panel, SAMPLE_TIME)
	var back: Dictionary = panel._canvas._pose.texts[0]
	_check(later == back, "逆シークの同じ時刻に同じ字幕が戻る")
	var canvas: Canvas = panel._canvas
	if DisplayServer.get_name() != "headless":
		var author := await _screen()
		_check(_color_pixels(author, canvas, FILL) > 25 and _color_pixels(author, canvas, EDGE) > 25,
			"作者の下見に文字色と縁色の画素がある")
		var fixture := OS.get_environment("VAHREN_CAPTION_EDITOR_CAPTURE")
		if not fixture.is_empty():
			_check(author.save_png(fixture) == OK, "作者の画面を記録")
	panel.queue_free()
	await process_frame
	return shot


func _check_render_sizes(shot: Dictionary) -> void:
	for dimensions in [Vector2i(1920, 1080), Vector2i(800, 450)]:
		var target := SubViewport.new()
		target.size = dimensions
		target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(target)
		var canvas := Canvas.new()
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		target.add_child(canvas)
		canvas.present(shot)
		canvas.seek(0.4, true)
		await RenderingServer.frame_post_draw
		var early := target.get_texture().get_image()
		canvas.seek(SAMPLE_TIME, true)
		await RenderingServer.frame_post_draw
		var later := target.get_texture().get_image()
		var stage := Rect2(680, 566, 500, 100)
		var later_lines := _color_pixels(later, canvas, FILL, stage)
		_check(later_lines > 15 and _color_pixels(early, canvas, FILL, stage) == 0
			and later.get_size() == dimensions, "%s で日本語が複数行に折り返し、再生中に文字が増える" % dimensions)
		canvas.seek(3.0, true)
		canvas.seek(SAMPLE_TIME)
		await RenderingServer.frame_post_draw
		var rewind := target.get_texture().get_image()
		_check(later.get_data() == rewind.get_data(), "%s で早送り後に逆シークした画素が一致する" % dimensions)
		target.queue_free()
		await process_frame


func _check_story_footer(shot: Dictionary) -> void:
	var target := SubViewport.new()
	target.size = Vector2i(800, 450)
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	var viewer := EventView.new()
	target.add_child(viewer)
	var event := {"id": "short_view", "name": "狭い画面の字幕", "start": "show", "nodes": [
		{"id": "show", "kind": "shot", "shot": shot, "next": "reply"},
		{"id": "reply", "kind": "dialogue", "speaker": "案内役", "text": "次の場面です。", "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]}
	if _check(viewer.begin(event, {}), "狭い戦略画面でも字幕の演出を開く"):
		viewer.set_process(false)
		viewer._canvas.seek(SAMPLE_TIME)
		await RenderingServer.frame_post_draw
		var frame := target.get_texture().get_image()
		var area: Rect2 = viewer._footer_margin.get_global_rect()
		_check(_color_pixels(frame, viewer._canvas, Color.WHITE, OLD_STAGE) > 15
			and area.position.x > 600 and area.end.x <= 800,
			"800×450でも既定位置の旧字幕と右下の次へが両方見える")
		_press_text(viewer._footer, "次へ")
		await process_frame
		_check(viewer.flow.current_id == "reply" and viewer._footer_margin.size.x == 800.0,
			"次へで従来の全幅の会話欄に移る")
	target.queue_free()
	await process_frame


func _channel(panel: Workbench, prop: String) -> bool:
	var picker := panel.find_child("StoryTextChannel", true, false) as OptionButton
	if picker == null:
		return false
	var channels := Cuts.channels_for(panel._current()).keys()
	var i := channels.find(prop)
	if i < 0:
		return false
	if panel.channel == prop:
		return true
	picker.select(i)
	picker.item_selected.emit(i)
	return panel.channel == prop


func _set_caption(panel: Workbench, prop: String, value: Variant, key := false) -> void:
	if not _channel(panel, prop):
		return
	var field := panel.find_child(("StoryTextKey_" if key else "StoryTextBase_") + prop, true, false)
	if field is TextEdit:
		field.text = value
		field.text_changed.emit()
	elif field is LineEdit:
		field.text = value
		field.text_changed.emit(value)
	elif field is SpinBox:
		field.value = value
	elif field is ColorPickerButton:
		field.color = value
		field.color_changed.emit(value)
	else:
		_check(false, "字幕の入力欄：" + prop)


func _set_body(panel: Workbench, text: String, speaker: String) -> void:
	var body := panel.find_child("TextBody", true, false) as TextEdit
	var who := panel.find_child("TextSpeaker", true, false) as LineEdit
	if body == null or who == null:
		_check(false, "本文と話し手の入力欄")
		return
	body.text = text
	body.text_changed.emit()
	who.text = speaker
	who.text_changed.emit(speaker)


func _set_caption_key(panel: Workbench, prop: String, value: Variant) -> void:
	if _channel(panel, prop) and _press_named(panel, "StoryAddChannelKey"):
		_set_caption(panel, prop, value, true)


func _caption(shot: Dictionary, at: float) -> Dictionary:
	return Cuts.sample(shot, at).texts[0]


func _color_pixels(image: Image, canvas: Canvas, color: Color, stage := Rect2(680, 440, 500, 260)) -> int:
	var transform := canvas.get_viewport_transform() * canvas.get_global_transform() * canvas._stage_view()
	var rect := Rect2i(Rect2(transform * stage.position, transform.basis_xform(stage.size)))
	rect = rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var count := 0
	for y in range(rect.position.y, rect.end.y, 2):
		for x in range(rect.position.x, rect.end.x, 2):
			var pixel := image.get_pixel(x, y)
			if absf(pixel.r - color.r) + absf(pixel.g - color.g) + absf(pixel.b - color.b) < 0.12:
				count += 1
	return count


func _play_captions(path: String) -> void:
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "持ち運んだ作品を開く"):
		return
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	if not _check(_press_text(game.dialog, "戦略地図を作る"), "通常タイトルの制作画面を開く"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	_press_text(editor, "開く…")
	var picker: FileDialog
	for child: Node in editor.find_children("*", "FileDialog", true, false):
		if child.visible:
			picker = child
	if not _check(picker != null, "持ち運んだ作品のファイルを選ぶ"):
		return
	picker.hide()
	picker.file_selected.emit(path)
	await process_frame
	if not _check(_press_text(editor, "試遊"), "保存作品を試遊する"):
		return
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		if button.text.begins_with("渡し場の評議会　（"):
			button.pressed.emit()
			break
	var story = game._story_view
	if _check(story != null and story._shot_active, "勢力選択で通常の戦略演出が始まる"):
		var deadline := Time.get_ticks_msec() + 6000
		while story._clock < SAMPLE_TIME and story._shot_active and Time.get_ticks_msec() < deadline:
			await process_frame
		story.set_process(false)
		_check(story._canvas._pose.texts[0].speaker == FIRST, "通常戦略の再生経過で話者と字幕が出る")
		var legacy: Array = story._canvas._pose.texts.filter(func(row: Dictionary) -> bool: return row.id == "old_bottom")
		_check(legacy.size() == 1 and float(legacy[0].pose.y) == 930.0,
			"保存・移設した旧字幕は元の既定位置とIDを保つ")
		if DisplayServer.get_name() != "headless":
			var frame := await _screen()
			_check(_color_pixels(frame, story._canvas, FILL) > 50, "通常戦略に指定色の字幕を描く")
			var legacy_pixels := _color_pixels(frame, story._canvas, Color.WHITE, OLD_STAGE)
			_check(legacy_pixels > 80, "通常戦略で既定位置の旧字幕を表示する（白い画素=%d）" % legacy_pixels)
			var runtime_capture := OS.get_environment("VAHREN_CAPTION_STRATEGY_CAPTURE")
			if not runtime_capture.is_empty():
				frame.save_png(runtime_capture)
	var map_path: String = doc.data.bases[1].maps.default
	await _play_battle_caption(map_path)


func _play_battle_caption(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 721,
		"weather": "clear", "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 4, "y": 5, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 18, "y": 11, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	bridge.battle_request.clear()
	battle.set_process(false)
	battle.paused = true
	var sim = battle.sim
	if not _check(sim != null, "通常戦闘で持ち運んだ地図を開く"):
		return
	for i in roundi((1.0 + 2.45) / sim.dt):
		sim.step()
		battle.view.on_step()
	battle._process(0.0)
	var display := battle.gimmick_view.get("_cutscene_layer") as CanvasLayer
	var painter: Canvas
	if display != null:
		for child: Node in display.get_children():
			if child is Canvas and child.visible:
				painter = child
				break
	if _check(painter != null, "通常戦闘から地図の字幕の演出を起動"):
		_check(painter._pose.texts[0].speaker == SECOND
			and painter._pose.texts[0].pose.text == REPLY, "戦闘の再生経過で二人目の話者に切り替わる")
		if DisplayServer.get_name() != "headless":
			# 戦場で確かめる時刻は二人目の帯なので、二人目に指定した縁色を探す。一人目の縁色は残らない。
			var frame := await _screen()
			var current_edge := _color_pixels(frame, painter, REPLY_EDGE)
			var ended_edge := _color_pixels(frame, painter, EDGE)
			_check(current_edge > 50 and ended_edge == 0,
				"通常戦闘で表示中の帯に指定した縁色を描く（二人目=%d、一人目=%d）" % [current_edge, ended_edge])
