# 立ち絵の枠が素材だけに効き、下見とゲームで同じ絵になることを実際の描画で確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const STAGE := Vector2(1920, 1080)
const BACK := Color("#10171f")
const HEAD := Color("#ef5167")
const BODY := Color("#5bdb99")
const FEET := Color("#618df4")
const POINTS := [Vector2(875, 100), Vector2(940, 240), Vector2(940, 410),
	Vector2(810, 240), Vector2(1250, 410), Vector2(1220, 100), Vector2(980, 100), Vector2(1045, 240)]
const BOX := {"mode": "open_top", "x": 850.0, "y": 150.0, "width": 180.0, "height": 230.0}

var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	folder = "user://portrait-frame-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var portrait := folder.path_join("portrait.png")
	var rig := folder.path_join("portrait.json")
	_check(_write_material(portrait, rig), "色分けした立ち絵と四隅の動きを保存")
	var editor := MapEditor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = _shot(portrait)
	root.add_child(editor)
	await process_frame
	editor._open_events()
	var panel = editor.get_child(editor.get_child_count() - 1)
	var workbench = panel._shot
	var canvas: Control = workbench._canvas
	var track: Dictionary = workbench.shot.tracks[0]
	await process_frame

	var unclipped := _pixels(await _frame(), canvas)
	_check(_colors(unclipped, [HEAD, BODY, FEET, BODY, FEET, HEAD, HEAD, BODY]), "従来どおり枠なしならすべて表示")
	for child in workbench._fields.get_children():
		if child is Button and child.text.contains("素材と時間"):
			child.pressed.emit()
			break
	var mode := workbench.find_child("PortraitFrameMode", true, false) as OptionButton
	_check(mode != null, "選択中の立ち絵の素材と時間に枠の設定がある")
	var settings_ok := false
	if mode != null:
		_select(mode, 2)
		settings_ok = _set_rectangle(workbench)
	_check(settings_ok and track.get("frame", {}) == BOX, "作者の設定で枠の種類と数値を変更")
	if not settings_ok:
		track["frame"] = BOX.duplicate()
		workbench.seek(0)
	var opened := _pixels(await _frame(), canvas)
	_check(_colors(opened, [HEAD, BODY, BACK, BACK, FEET, HEAD, HEAD, BACK]), "上だけはみ出し、左右と足を切り、隣の立ち絵は残す")
	if mode != null:
		_select(workbench.find_child("PortraitFrameMode", true, false), 1)
	else:
		track.frame.mode = "inside"
		workbench.seek(0)
	var closed := _pixels(await _frame(), canvas)
	_check(_colors(closed, [BACK, BODY, BACK, BACK, FEET, HEAD, BACK, BACK]), "枠内では立ち絵の上側も切る")
	if mode != null:
		_select(mode, 0)
		_check(_pixels(await _frame(), canvas) == unclipped, "枠をなしに戻すと絵が元の見え方に戻る")
		_select(mode, 2)
	else:
		track.frame.mode = "open_top"
		workbench.seek(0)
	var still := str(track.source)
	for child in workbench._fields.get_children():
		if child is LineEdit and child.text == still:
			child.text = rig
			child.text_changed.emit(rig)
			break
	track.properties.clip = "sway"
	_seek_mouse(workbench, 0)
	var pin_start := _pixels(await _frame(), canvas)
	_check(_colors(pin_start, [HEAD, BODY, BACK, BACK, FEET, HEAD, HEAD, BACK]), "四隅のある絵も色を保ったまま切り抜く")
	_seek_mouse(workbench, 1.0)
	var capture_frame := await _frame()
	var pin_end := _pixels(capture_frame, canvas)
	_check(_colors(pin_end, [HEAD, BODY, BACK, BACK, FEET, HEAD, BODY, BACK]), "カメラと四隅が動いても枠の右辺は固定され、切った絵の色が動く")
	var capture := OS.get_environment("VAHREN_PORTRAIT_FRAME_CAPTURE")
	if not capture.is_empty():
		capture_frame.save_png(capture)
	_seek_mouse(workbench, 0)
	_check(workbench.time < 0.01 and _pixels(await _frame(), canvas) == pin_start, "再生位置を戻すと切り抜きと絵が同じ状態に戻る")

	var path := folder.path_join("scenario.json")
	editor._save(path)
	var reopened := Author.new()
	var saved := reopened.open(path) == OK
	_check(saved and reopened.data.events[0].nodes[0].shot.tracks[0].get("frame", {}) == BOX,
		"シナリオの通常の保存と再読込で枠が戻る")
	if saved:
		var event: Dictionary = reopened.data.events[0]
		editor.free()
		var player := Player.new()
		root.add_child(player)
		_check(player.begin(event, {}), "保存したイベントをゲーム内の画面で開く")
		player.set_process(false)
		player._canvas.seek(1.0)
		_check(_pixels(await _frame(), player._canvas) == pin_end, "ゲーム内でも同じ時刻に同じ立ち絵と枠を描く")
		player.free()
	else:
		editor.free()
	var invalid := _shot(portrait)
	invalid.tracks[0].frame = BOX.duplicate()
	invalid.tracks[0].frame.width = 0
	_check(not Cuts.validate(invalid).is_empty(), "幅が0の枠は演出に保存できない")
	await process_frame
	_finish()


# 実際の入力欄から枠の四つの数値を変える。
func _set_rectangle(workbench: Control) -> bool:
	var fields := {"X": "x", "Y": "y", "Width": "width", "Height": "height"}
	for suffix: String in fields:
		var field := workbench.find_child("PortraitFrame" + suffix, true, false) as SpinBox
		if field == null:
			return false
		field.value = BOX[fields[suffix]]
	return true


# ドロップダウンで選んだときと同じ通知で設定を変える。
func _select(field: OptionButton, choice: int) -> void:
	field.select(choice)
	field.item_selected.emit(choice)


# 色の境目とはみ出す形を実際に描いて確認できる素材を用意する。
func _write_material(path: String, rig: String) -> bool:
	var image := Image.create_empty(160, 180, false, Image.FORMAT_RGBA8)
	image.fill(HEAD)
	image.fill_rect(Rect2i(0, 50, 160, 100), BODY)
	image.fill_rect(Rect2i(0, 150, 160, 30), FEET)
	return image.save_png(path) == OK and Rig.save_file(rig, {
		"format": Rig.FORMAT, "version": Rig.VERSION, "name": "枠を確かめる立ち絵",
		"bones": [{"id": "root"}, {"id": "corner", "parent": "root"}],
		"parts": [{"id": "body", "bone": "root", "image": "portrait.png",
			"pivot": [80, 180], "corner_bones": ["", "corner", "corner", ""]}],
		"clips": {"sway": {"duration": 1.5, "tracks": {"corner": {"y": [[0, 0], [1, -105], [1.5, -105]]}}}}
	}) == OK


# もう一枚の立ち絵は枠を設定していない。
func _shot(path: String) -> Dictionary:
	return {"duration": 1.5, "tracks": [
		{"id": "立ち絵", "kind": "portrait", "source": path, "start": 0, "end": 1.5,
			"properties": {"x": 940, "y": 430, "scale": 2}, "keys": {}},
		{"id": "隣の立ち絵", "kind": "portrait", "source": path, "start": 0, "end": 1.5,
			"properties": {"x": 1250, "y": 430, "scale": 2}, "keys": {}},
		{"id": "カメラ", "kind": "camera", "start": 0, "end": 1.5,
			"properties": {"y": 540}, "keys": {"x": [[0, 960], [1.0, 930]]}},
	]}


# エディターが処理するマウス入力でタイムラインの再生位置を動かす。
func _seek_mouse(workbench, at: float) -> void:
	var timeline = workbench._timeline
	var origin: Transform2D = timeline.get_global_transform_with_canvas()
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = origin * Vector2(timeline.pixel(workbench.time + 0.001), 10)
	event.global_position = event.position
	root.push_input(event, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = origin * Vector2(timeline.pixel(at + 0.001), 10)
	motion.global_position = motion.position
	motion.relative = motion.position - event.position
	root.push_input(motion, true)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	release.position = motion.position
	release.global_position = release.position
	root.push_input(release, true)


# 下見とゲームで大きさが違っても、同じ演出の座標を読む。
func _pixels(frame: Image, canvas: Control) -> PackedColorArray:
	var fitted := minf(canvas.size.x / STAGE.x, canvas.size.y / STAGE.y)
	var offset := (canvas.size - STAGE * fitted) * 0.5
	var transform := canvas.get_global_transform_with_canvas()
	var result := PackedColorArray()
	for point: Vector2 in POINTS:
		result.append(frame.get_pixelv(Vector2i(transform * (offset + point * fitted))))
	return result


# PNGの色の丸めを許し、表示の有無と色の違いを確認する。
func _colors(actual: PackedColorArray, expected: Array) -> bool:
	for i in expected.size():
		var a := actual[i]
		var e: Color = expected[i]
		if absf(a.r - e.r) > 0.07 or absf(a.g - e.g) > 0.07 or absf(a.b - e.b) > 0.07:
			return false
	return true


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _check(ok: bool, title: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + title)


func _finish() -> void:
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("立ち絵の枠：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
