extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const OUTLINE := "#55ddffff"
const POINTS := [Vector2(895, 600), Vector2(980, 600), Vector2(1050, 600),
	Vector2(1096, 600), Vector2(700, 610), Vector2(1006, 600)]

var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://composite-outline-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var rig := _rig()
	if not _check(not rig.is_empty(), "重なりのある2部品の骨付き素材を作る"):
		_finish()
		return
	var shot := _portrait(rig)
	var valid := Cuts.validate(shot)
	if not _check(valid.is_empty(), "輪郭の色・太さのキーを検証: " + valid):
		_finish()
		return
	var invalid := shot.duplicate(true)
	invalid.tracks[0].keys.figure_outline_size[0][1] = 25.0
	_check(not Cuts.validate(invalid).is_empty(), "太さの上限より大きい値を拒否")
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(shot)
	canvas.seek(0.0)
	var start := await _pixels(canvas)
	_check(_blue(start[0]) and _green(start[1]) and _green(start[2]) and not _blue(start[4]),
		"重なった部品の外だけを縁取り、継ぎ目と背景は変えない")
	canvas.seek(1.0)
	var moved := await _pixels(canvas)
	_check(not _blue(moved[0]) and _blue(moved[3]), "移動に追従し、前の位置に輪郭を残さない")
	canvas.seek(0.0)
	_check(await _pixels(canvas) == start, "逆シークで元の輪郭に戻る")
	var masked := shot.duplicate(true)
	masked.tracks[0].mask = {"kind": "rectangle", "x": 890.0, "y": 535.0, "width": 110.0, "height": 135.0, "feather": 0.0}
	canvas.present(masked)
	canvas.seek(0.0)
	var clipped := await _pixels(canvas)
	_check(_blue(clipped[0]) and clipped[5] == clipped[4], "設定したマスクから輪郭がはみ出さない")
	var composition := _composition()
	canvas.present(composition)
	canvas.seek(0.0)
	var group := await _pixels(canvas)
	_check(_blue(group[0]) and _green(group[1]), "演出の参照で別々の帯を一枚として縁取る")
	canvas.seek(1.5)
	await _pixels(canvas)
	_check(canvas._composition_outputs["group"].get_node_or_null("OutlineHorizontal") == null,
		"太さ0では追加の描画面を外す")
	canvas.queue_free()
	await process_frame
	await _author(shot, start)
	await _battle(shot, start)
	var capture := OS.get_environment("VAHREN_COMPOSITE_OUTLINE_CAPTURE")
	if not capture.is_empty():
		await _capture(capture)
	_finish()


func _rig() -> String:
	_texture("left.png", Color("#e95d44"))
	_texture("right.png", Color("#3dbb69"))
	var path := folder.path_join("layers.json")
	var saved := Rig.save_file(path, {"format": Rig.FORMAT, "version": Rig.VERSION, "name": "重なった2部品",
		"bones": [{"id": "root"}, {"id": "right", "parent": "root", "x": 80.0}],
		"parts": [{"id": "left", "bone": "root", "image": "left.png", "pivot": [0, 100]},
			{"id": "right", "bone": "right", "image": "right.png", "pivot": [0, 100]}],
		"clips": {"idle": {"duration": 2.0, "tracks": {}}}})
	return path if saved == OK else ""


func _texture(name: String, color: Color) -> void:
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.save_png(folder.path_join(name))


func _portrait(rig: String) -> Dictionary:
	return {"duration": 2.0, "tracks": [{"id": "figure", "kind": "portrait", "start": 0.0, "end": 2.0,
		"source": rig, "properties": {"x": 900.0, "y": 650.0, "scale": 1.0, "figure_outline_color": OUTLINE},
		"keys": {"x": [[0.0, 900.0], [1.0, 1100.0]], "figure_outline_size": [[0.0, 12.0], [1.0, 12.0]]}}]}


func _composition() -> Dictionary:
	var child := {"duration": 2.0, "tracks": [
		{"id": "back", "kind": "portrait", "start": 0.0, "end": 2.0, "source": folder.path_join("left.png"),
			"properties": {"x": 950.0, "y": 650.0, "scale": 1.0}},
		{"id": "front", "kind": "portrait", "start": 0.0, "end": 2.0, "source": folder.path_join("right.png"),
			"properties": {"x": 1030.0, "y": 650.0, "scale": 1.0}}]}
	return {"duration": 2.0, "tracks": [{"id": "group", "kind": "composition", "start": 0.0, "end": 2.0,
		"shot": child, "blend": "screen", "properties": {"figure_outline_color": OUTLINE},
		"keys": {"figure_outline_size": [[0.0, 12.0], [1.5, 0.0]]}}]}


func _author(shot: Dictionary, start: PackedColorArray) -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = shot
	root.add_child(editor)
	editor._open_events()
	var workbench: Control = editor.get_child(editor.get_child_count() - 1)._shot
	workbench.select_track(0)
	var picked := false
	for menu: OptionButton in workbench.find_children("*", "OptionButton", true, false):
		for i in menu.item_count:
			if menu.get_item_text(i) == "輪郭の太さ（px）":
				menu.select(i)
				menu.item_selected.emit(i)
				picked = true
				break
		if picked:
			break
	var field := workbench.find_child("FigureOutlineSizeBaseValue", true, false) as SpinBox
	if _check(picked and field != null, "作者画面に輪郭の太さの入力が出る"):
		field.value = 7.0
	var saved := Author.new()
	var path := folder.path_join("scenario.json")
	var saved_ok: bool = editor.doc.save(path) == OK and saved.open(path) == OK
	editor.queue_free()
	await process_frame
	if not _check(saved_ok and saved.data.events[0].nodes[0].shot.tracks[0].properties.figure_outline_size == 7.0,
		"画面で入力した太さを作品に保存して読み直す"):
		return
	var player := Player.new()
	root.add_child(player)
	player.begin(saved.data.events[0], {})
	player.set_process(false)
	player._canvas.seek(0.0)
	_check(await _pixels(player._canvas) == start, "ゲーム内でも作者が設定した輪郭の画素が一致する")
	player.queue_free()
	await process_frame


func _battle(shot: Dictionary, start: PackedColorArray) -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	game.sim.gimmicks.setup(game.sim, [{"name": "立ち絵の輪郭", "tracks": [
		{"type": "cutscene", "at": 0.0, "shot": shot}]}])
	game.gimmick_view.setup(game.view, game.camera)
	game.gimmick_view.update(0.0, 0.0)
	if _check(game.gimmick_view._cutscene != null, "戦闘ギミックから縁取り付き演出を再生"):
		_check(await _pixels(game.gimmick_view._cutscene) == start, "戦略演出と戦闘演出の画素が一致する")
	game.queue_free()
	await process_frame


func _capture(path: String) -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await process_frame
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	const ACTOR := "res://library/共通/motions/workshop_spearman/motion.json"
	canvas.present({"duration": 2.0, "tracks": [
		{"id": "left", "kind": "portrait", "start": 0.0, "end": 2.0, "source": ACTOR,
			"properties": {"x": 570.0, "y": 810.0, "scale": 9.0}},
		{"id": "right", "kind": "portrait", "start": 0.0, "end": 2.0, "source": ACTOR,
			"properties": {"x": 1350.0, "y": 810.0, "scale": 9.0, "figure_outline_size": 12.0, "figure_outline_color": OUTLINE}},
		{"id": "plain_label", "kind": "caption", "start": 0.0, "end": 2.0,
			"properties": {"text": "縁取りなし", "x": 570.0, "y": 945.0}},
		{"id": "outline_label", "kind": "caption", "start": 0.0, "end": 2.0,
			"properties": {"text": "縁取り 12 px", "x": 1350.0, "y": 945.0}}
	]})
	canvas.seek(0.0)
	await _pixels(canvas)
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(path) == OK, "1920×1080で骨付き立ち絵の比較を記録")
	canvas.queue_free()
	await process_frame

func _pixels(canvas: Control) -> PackedColorArray:
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := PackedColorArray()
	for point: Vector2 in POINTS:
		result.append(image.get_pixelv(Vector2i(transform * point)))
	return result


func _blue(color: Color) -> bool:
	return color.b > 0.85 and color.g > 0.7 and color.r < 0.50


func _green(color: Color) -> bool:
	return color.g > 0.65 and color.b < 0.55


func _check(ok: bool, title: String) -> bool:
	print(("PASS " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


func _finish() -> void:
	for name: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("character composite outline: %d passed, %d failed" % [passed, failed])
	quit(int(failed != 0))
