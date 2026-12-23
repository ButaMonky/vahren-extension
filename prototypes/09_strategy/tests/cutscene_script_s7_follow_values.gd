# 効果「マウスに合わせて動く」（#2673 段階7c）：値と画素、遅れ、付けられる帯、追加の一覧と右の欄・保存を確かめる。
extends "res://tests/editor_issue_1645_band_menu.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptInput := preload("res://scripts/strategy/cutscene_script_input.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

const TITLE := "マウスに合わせて動く"
const RED := Color(0.8, 0.2, 0.2)
const MID := Vector2(960, 540)
const MOUSE := Vector2(200, -100)

var folder := ""
var canvas: Control


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	folder = ProjectSettings.globalize_path("user://script-follow-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	await _basic()
	await _delay()
	_kinds()
	await _bands_and_nesting()
	_excluded()
	canvas.queue_free()
	await _editor()
	print("マウスに合わせて動く（値）　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _effect(properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.properties["own_follow_02"] = 0.0
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _coordinate(x: float) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "座標")
	item.properties["effect_86_01"] = x
	return item


func _picture(effects: Array, at := MID, id := "red") -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": 1, "start": 0.0, "end": 100.0, "source": folder.path_join("red.png"),
		"properties": {"x": at.x, "y": at.y, "scale": 1.0}, "attached_effects": effects}


func _shot(tracks: Array) -> Dictionary:
	return {"duration": 100.0, "layer_order": "free", "tracks": tracks}


func _snapshot(point := MOUSE, clock := 0.0, button := "") -> Dictionary:
	var collector := ScriptInput.Collector.new()
	collector.move(point, true)
	collector.tick(clock)
	if not button.is_empty():
		collector.press(button, point)
	return collector.peek()


func _present(tracks: Array) -> void:
	var shot := _shot(tracks)
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証 " + problem)
	canvas.present(shot)


func _sample(snapshot: Dictionary) -> void:
	canvas.input_snapshot = snapshot
	canvas.seek(0.5)


# 立ち絵の描く位置（最初の物）。
func _at() -> Vector2:
	var pose: Dictionary = canvas._pose.portraits[0].pose
	return Vector2(float(pose.x), float(pose.y))


func _colors(points: Array) -> Array:
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return points.map(func(point: Vector2) -> bool:
		var color := image.get_pixelv(Vector2i((transform * point).round()))
		return absf(color.r - RED.r) < 0.03 and absf(color.g - RED.g) < 0.03)


func _red_only(there: Vector2, not_there: Vector2, label: String) -> void:
	var got: Array = await _colors([there, not_there])
	_check(got[0] and not got[1], "%s：%s が赤・%s は赤でない %s" % [label, there, not_there, got])


func _moves_to(effects: Array, snapshot: Dictionary, expect: Vector2, label: String, at := MID) -> void:
	_present([_picture(effects, at)])
	_sample(snapshot)
	_check(_at().distance_to(expect) < 0.01, "%s %s（期待 %s）" % [label, _at(), expect])


func _basic() -> void:
	_present([_picture([_effect()])])
	_sample(_snapshot())
	await _red_only(Vector2(1160, 440), MID, "寄る 100%")
	_moves_to([_effect({"own_follow_01": 50.0})], _snapshot(), Vector2(1060, 490), "割合 50%")
	_moves_to([_effect({"own_follow_01": -100.0})], _snapshot(), Vector2(760, 640), "割合 -100%")
	_moves_to([_effect()], _snapshot(), Vector2(1160, 440), "置き場所が違っても寄る", Vector2(1260, 540))
	_moves_to([_effect({"own_follow_01": 10.0}, {"動き方": "元の場所からずれる"})], _snapshot(), Vector2(1280, 530),
		"ずれる 10%", Vector2(1260, 540))
	await _red_only(Vector2(1280, 530), Vector2(1160, 440), "ずれるの画素")
	_moves_to([_effect({"own_follow_03": 50.0})], _snapshot(), Vector2(1010, 440), "横の上限")
	_moves_to([_effect({"own_follow_04": 50.0})], _snapshot(), Vector2(1160, 490), "縦の上限")
	_moves_to([_effect({}, {"横に動く": false})], _snapshot(), Vector2(960, 440), "横に動く切")
	_moves_to([_effect({}, {"縦に動く": false})], _snapshot(), Vector2(1160, 540), "縦に動く切")
	for pair: Array in [["左ボタンを押している間", "left"], ["右ボタンを押している間", "right"]]:
		_moves_to([_effect({}, {"追う時": pair[0]})], _snapshot(), MID, pair[0] + "：押していない")
		_moves_to([_effect({}, {"追う時": pair[0]})], _snapshot(MOUSE, 0.0, pair[1]), Vector2(1160, 440), pair[0] + "：押している")
	_moves_to([_effect()], {}, MID, "写しなし")
	_moves_to([_effect()], ScriptInput.Collector.new().peek(), MID, "まだ動いていない")
	_moves_to([_coordinate(100.0), _effect()], _snapshot(), Vector2(1260, 440), "座標が前")
	_moves_to([_effect(), _coordinate(100.0)], _snapshot(), Vector2(1260, 440), "座標が後")
	_moves_to([_effect(), _effect()], _snapshot(), Vector2(1360, 340), "2つ付けると2つ分")
	_check(ScriptInput.current() == ScriptInput.neutral(), "描いた後の写しは決まった値")


func _delay() -> void:
	var effect := _effect({"own_follow_02": 1.0})
	# 直前の写しを残すと present の採時で覚えができるので、空にしてから出す。
	canvas.input_snapshot = {}
	_present([_picture([effect])])
	_sample(_snapshot(MOUSE, 10.0))
	_check(_at() == MID and canvas.follow_moving(), "出始めはずらし 0 %s" % _at())
	_sample(_snapshot(MOUSE, 11.0))
	_check(_at().distance_to(Vector2(1150, 445)) <= 2.0, "1秒後はおおよそ追い付く %s" % _at())
	var once := _at()
	_sample(_snapshot(MOUSE, 11.0))
	_check(_at() == once, "同じ clock で採時しても同じ %s" % _at())
	_sample(_snapshot(MOUSE, 30.0))
	_check(_at().distance_to(Vector2(1160, 440)) < 0.01 and not canvas.follow_moving(), "追い付いて止まる %s" % _at())
	_sample(_snapshot(Vector2(-200, 100), 40.0))
	var step := 1.0 - pow(0.05, 1.0 / 60.0)
	_check(_at().distance_to(Vector2(1160, 440).lerp(Vector2(760, 640), step)) < 0.01, "止まった後の動き始めは1コマ分 %s" % _at())
	_sample(_snapshot(Vector2(-200, 100), 2.0))
	_check(_at().distance_to(Vector2(1160, 440).lerp(Vector2(760, 640), step)) < 0.01, "clock が戻っても進まない %s" % _at())
	canvas.input_snapshot = {}
	canvas.present(_shot([_picture([effect])]))
	_sample(_snapshot(MOUSE, 50.0))
	_check(_at() == MID, "present し直すと元の場所から %s" % _at())
	_sample(_snapshot(MOUSE, 60.0))
	_sample({})
	_check(_at() == MID and canvas.follow_store.is_empty(), "写しを空にするとすぐ戻り、覚えも消える %s" % _at())
	# 使わなかった覚えは捨てる。
	var short := _picture([effect])
	short.end = 1.0
	_present([short])
	_sample(_snapshot(MOUSE, 1.0))
	_check(canvas.follow_store.size() == 1, "覚えが1つ")
	canvas.seek(1.5)
	_check(canvas.follow_store.is_empty(), "使わなかった覚えは消える")
	# 時刻0への巻き戻し。
	_present([_picture([effect])])
	canvas.input_snapshot = _snapshot(MOUSE, 1.0)
	canvas.seek(0.5)
	canvas.input_snapshot = _snapshot(MOUSE, 9.0)
	canvas.seek(0.0)
	_check(_at() == MID, "時刻0へ戻すと元の場所から %s" % _at())


func _kinds() -> void:
	var background := {"id": "bg", "kind": "background", "layer": 1, "start": 0.0, "end": 100.0, "source": folder.path_join("red.png"),
		"properties": {"x": 100.0, "y": 0.0, "scale": 0.5}, "attached_effects": [_effect()]}
	_present([background])
	_sample(_snapshot())
	var pose: Dictionary = canvas._pose.backgrounds[0].pose
	_check(Vector2(pose.x, pose.y).distance_to(Vector2(680, 170)) < 0.01, "背景は絵の真ん中 %s %s" % [pose.x, pose.y])
	var window := {"id": "win", "kind": "message_window", "layer": 1, "start": 0.0, "end": 100.0, "properties": {},
		"attached_effects": [_effect()]}
	_present([window])
	_sample(_snapshot())
	pose = canvas._pose.message_windows[0].pose
	_check(Vector2(pose.x, pose.y).distance_to(Vector2(360, 320)) < 0.01, "会話の窓は絵の真ん中 %s %s" % [pose.x, pose.y])
	var text := {"id": "text", "kind": "text", "layer": 1, "start": 0.0, "end": 100.0, "properties": {"text": "あい"},
		"text_style": {"individual": true}, "attached_effects": [_effect()]}
	_present([text])
	_sample(_snapshot())
	var frame: Dictionary = canvas._pose.texts[0]
	_check(Vector2(frame.pose.x, frame.pose.y).distance_to(Vector2(1160, 440)) < 0.01
		and frame.glyph_moves.size() == 2 and frame.glyph_moves.all(func(move: Dictionary) -> bool:
			return move.x == 0.0 and move.y == 0.0), "文字毎のテキストは文章全体が一度だけ %s %s" % [frame.pose.x, frame.glyph_moves])


func _nested(effects: Array, at: Vector2, extra := {}) -> Dictionary:
	var child := {"id": "child", "kind": Cuts.COMPOSITION, "layer": 2, "start": 0.0, "end": 100.0,
		"shot": _shot([_picture(effects, at)]), "properties": {}}
	child.merge(extra)
	return child


func _bands_and_nesting() -> void:
	var item := _effect()
	var band := {"id": "band", "kind": "effect_band", "layer": 2, "start": 0.0, "end": 100.0, "filter_name": TITLE,
		"filter_options": item.filter_options, "properties": item.properties}
	_present([_picture([]), band])
	_sample(_snapshot())
	_check(_at().distance_to(Vector2(1160, 440)) < 0.01, "効果帯は直前の物に掛かる %s" % _at())
	var composite := {"id": "composite", "kind": "image_composite", "layer": 1, "start": 0.0, "end": 100.0,
		"properties": {"x": 0.0, "y": 0.0, "layers": 0.0}, "attached_effects": [_effect()]}
	var below := _picture([])
	below.layer = 2
	_present([composite, below])
	_sample(_snapshot())
	await _red_only(Vector2(1160, 440), MID, "画像合成(オブジェクト)")
	_present([_nested([_effect()], MID)])
	_sample(_snapshot())
	await _red_only(Vector2(1160, 440), MID, "入れ子の中")
	# 入れ子の中と外で同じ id でも、遅れの覚えは混ざらない。
	var tracks := [_picture([_effect({"own_follow_02": 1.0})]),
		_nested([_effect({"own_follow_01": 50.0, "own_follow_02": 1.0})], Vector2(660, 540))]
	canvas.input_snapshot = {}
	_present(tracks)
	_sample(_snapshot(MOUSE, 10.0))
	_sample(_snapshot(MOUSE, 11.0))
	_check(canvas.follow_store.size() == 2, "覚えは2つ %s" % [canvas.follow_store.keys()])
	_sample(_snapshot(MOUSE, 30.0))
	await _red_only(Vector2(1160, 440), MID, "外の物")
	await _red_only(Vector2(910, 490), Vector2(660, 540), "入れ子の物")
	# 残像の子の採時は、本体の覚えを進めない・引きずらない。
	var trail := _nested([_effect({"own_follow_02": 1.0})], MID, {"trail": {"count": 2, "interval": 0.5, "opacity": 0.5}})
	canvas.input_snapshot = {}
	_present([trail])
	_sample(_snapshot(MOUSE, 10.0))
	_sample(_snapshot(MOUSE, 11.0))
	var offsets: Array = canvas.follow_store.values().map(func(entry: Dictionary) -> Vector2: return entry.offset)
	_check(offsets.size() == 1 and offsets[0].distance_to(MOUSE * 0.95) < 0.01, "残像があっても覚えは1つで同じ値 %s" % [offsets])
	# 動く物にモーションブラー・残像を重ねても、過去の時刻の呼び出しで覚えを書き換えず、追い付けば止まる。
	for afterimage: bool in [false, true]:
		var blur := {"kind": Filters.EFFECT, "enabled": true}
		Filters.initialize(blur, "モーションブラー")
		blur.properties["filter_15_01"] = 4.0
		blur.properties["filter_15_02"] = 4.0
		blur.filter_options["残像"] = afterimage
		var moving := _picture([_effect({"own_follow_02": 0.2}), blur])
		moving["keys"] = {"x": [[0.0, 660.0], [1.0, 1260.0]]}
		var label := "残像" if afterimage else "モーションブラー"
		canvas.input_snapshot = {}
		_present([moving])
		_sample(_snapshot(MOUSE, 10.0))
		_sample(_snapshot(MOUSE, 30.0))
		var kept: Array = canvas.follow_store.values()
		# 0.5秒の位置は x=960 なので、追い付いたずらしは (1160,440)-(960,540)。
		_check(kept.size() == 1 and kept[0].offset.distance_to(Vector2(200, -100)) < 0.01 and not canvas.follow_moving(),
			"%sと重ねても追い付いて止まる %s" % [label, kept])


func _excluded() -> void:
	_check(Filters.kind_for(TITLE, false).is_empty() and not Filters.kind_for(TITLE, true).is_empty(),
		"空きのフィルタオブジェクトには出ない")
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = "obj.effect('%s')" % TITLE
	_present([_picture([script])])
	_sample(_snapshot())
	var result := ScriptControl.run(script.filter_options["スクリプト"], ScriptControl.values_of({}, 0.0, 1.0, 0))
	_check(_at() == MID and str(result.get("problem", "")).is_empty(), "obj.effect は何もしない %s" % result.get("problem", ""))
	var blank: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/strategy/cutscene_blank_menu.json"))
	var listed := []
	for entry: Variant in blank:
		if entry is Array:
			for branch: Variant in entry[1]:
				if branch is Array and TITLE in branch[1]:
					listed.append([entry[0], branch[0], branch[1].back() == TITLE])
	_check(listed == [["フィルタ効果を追加", "アニメーション効果", true]], "空きの一覧はフィルタ効果の一番下だけ %s" % [listed])
	var menu := FileAccess.get_file_as_string("res://scripts/strategy/cutscene_band_menu.json")
	_check(menu.count(TITLE) == 1 and menu.find(TITLE) > menu.find("粒子化"), "帯の一覧は粒子化の次")
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/strategy/cutscene_object_catalog.json"))
	_check(catalog.back() == TITLE, "表示設定の一覧の末尾")


# 追加の一覧から付けて、右の欄の8項目を変えて取り消し、保存して読み直す。
func _editor() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(_shot([_picture([])]))
	board.select_track(0)
	board.seek(1.0)
	await _settle()
	var popup := await _open(board, 0)
	var branch := _sub(_sub(popup, "オブジェクトにフィルタ効果を追加"), "アニメーション効果")
	_check(branch.get_item_text(branch.item_count - 1) == TITLE, "帯の右クリックの一番下")
	_choose(branch, TITLE)
	popup.hide()
	await _settle()
	var effects: Array = board._current().get("attached_effects", [])
	_check(effects.size() == 1 and effects[0].filter_name == TITLE, "追加できる")
	if effects.size() != 1:
		return
	for key: String in ["動き方", "横に動く", "縦に動く", "追う時"]:
		_check(board._fields.find_child("StoryFilter_attached_0_" + key, true, false) != null, "欄 " + key)
	for i in 4:
		var key := "own_follow_%02d" % (i + 1)
		var row := board._fields.find_child("StoryPropertyValue_attached_0_" + key, true, false)
		_check(row is SpinBox, "欄 " + key)
	var added := board.shot.duplicate(true)
	var number := board._fields.find_child("StoryPropertyValue_attached_0_own_follow_01", true, false) as SpinBox
	if number != null:
		number.value = -50.0
		await _settle()
		_check(board._current().attached_effects[0].properties.own_follow_01 == -50.0, "値を変える")
		_check(board.undo_edit() and board.shot == added, "取り消し")
		_check(board.redo_edit(), "やり直し")
	var picker := board._fields.find_child("StoryFilter_attached_0_動き方", true, false) as OptionButton
	if picker != null:
		_check(picker.item_count == 2, "動き方は2つ")
		picker.select(1)
		picker.item_selected.emit(1)
		await _settle()
		_check(board._current().attached_effects[0].filter_options["動き方"] == "元の場所からずれる", "動き方を変える")
	var saved := board.shot.duplicate(true)
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(saved))
	_check(Cuts.validate(loaded).is_empty() and loaded.tracks[0].attached_effects[0].filter_options
		== saved.tracks[0].attached_effects[0].filter_options
		and loaded.tracks[0].attached_effects[0].properties.own_follow_01 == -50.0, "保存して読み直すと同じ " + Cuts.validate(loaded))
	for pair: Array in [["own_follow_01", 201.0], ["own_follow_02", -1.0], ["own_follow_03", 4001.0]]:
		var broken: Dictionary = loaded.duplicate(true)
		broken.tracks[0].attached_effects[0].properties[pair[0]] = pair[1]
		_check(not Cuts.validate(broken).is_empty(), "値域の外は断る " + pair[0])
	board.free()
