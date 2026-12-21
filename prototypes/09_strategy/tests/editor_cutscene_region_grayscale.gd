# 指定範囲だけを白黒にする演出を、実際の描画・時間移動・ゲーム画面で確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const KIND := "region_grayscale"
const STAGE := Vector2(1920, 1080)
const BOX := {"x": 400.0, "y": 240.0, "width": 600.0, "height": 420.0}
const POINTS := [Vector2(550, 350), Vector2(850, 350), Vector2(1030, 350),
	Vector2(835, 700), Vector2(1040, 700), Vector2(995, 350)]

var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(STAGE)
	folder = "user://grayscale-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var initial := Editor.new()
	initial.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	initial.initial_data.events[0].nodes[0].shot = _original_shot()
	if not _check(not initial.initial_data.events[0].nodes[0].shot.is_empty(), "色の違う背景と立ち絵を作る"):
		initial.free()
		_finish()
		return
	root.add_child(initial)
	await process_frame
	initial._open_events()
	var panel = initial.get_child(initial.get_child_count() - 1)
	var workbench = panel._shot
	var canvas: Control = workbench._canvas
	await process_frame
	var before_frame := await _frame()
	var before := _pixels(before_frame, canvas)
	_check(_colored(before[0]) and _colored(before[1]) and before[0] != before[1]
		and before[1] == before[2] and _copy_disabled(canvas),
		"既存の演出は色と重ね順を保ち、画面をコピーしない")

	var listed := false
	for i in workbench._kinds.item_count:
		if workbench._kinds.get_item_metadata(i) == KIND:
			workbench._kinds.select(i)
			listed = true
			break
	if not _check(listed and _press(workbench, "トラックを足す"), "演出画面で白黒にするトラックを追加"):
		initial.free()
		_finish()
		return
	var enabled := workbench.find_child("GrayscaleEnabled", true, false) as CheckButton
	var fields_ok := true
	for label: String in ["X", "Y", "Width", "Height"]:
		var numeric := workbench.find_child("Grayscale" + label, true, false) as SpinBox
		if numeric == null:
			fields_ok = false
		else:
			numeric.value = BOX[label.to_lower()]
	if not _check(enabled != null and enabled.button_pressed and fields_ok,
			"有効・横位置・縦位置・幅・高さを画面で指定できる"):
		initial.free()
		_finish()
		return
	var grade: Dictionary = workbench.shot.tracks.back()
	_check(grade.kind == KIND and grade.region == BOX and workbench.channel == "strength",
		"入力した範囲と強さの欄を持つ")
	workbench.add_track(KIND)
	_check(workbench.shot.tracks.size() == 4, "一つの場面に同じ処理は一つだけ追加できる")

	var added := true
	for pair: Array in [[0.2, 0.0], [1.0, 100.0], [1.8, 0.0]]:
		workbench.seek(pair[0])
		added = _press(workbench, "再生位置にキーを足す") and added
		var field := workbench.find_child("GrayscaleKeyValue", true, false) as SpinBox
		if field == null:
			added = false
		else:
			field.value = pair[1]
	if not _check(added and grade.keys.strength.size() == 3, "画面で強さのキーを3つ作る"):
		initial.free()
		_finish()
		return
	_seek_mouse(workbench, 1.0)
	var peak: float = workbench.time
	var full := await _frame()
	var full_colors := _pixels(full, canvas)
	var buffer := canvas.get_node_or_null("GrayscaleBuffer") as BackBufferCopy
	_check(buffer != null and buffer.copy_mode == BackBufferCopy.COPY_MODE_RECT
		and buffer.rect.size.x < canvas.size.x, "効果が必要な矩形だけをコピーする")
	_check(_gray(full_colors[0]) and _gray(full_colors[1]) and full_colors[0] != full_colors[1]
		and _gray(full_colors[5]), "範囲内の背景と手前の立ち絵の実画素を白黒にする")
	_check(full_colors[2] == before[2] and full_colors[3] == before[3] and full_colors[4] == before[4],
		"範囲の左右・下の外にある素材の色を保つ")
	_check(_visible_caption(full, canvas) and _visible_caption(before_frame, canvas),
		"範囲の上に字幕を描き、表示が消えない")
	var capture := OS.get_environment("VAHREN_REGION_GRAYSCALE_CAPTURE")
	if not capture.is_empty():
		full.save_png(capture)

	_seek_mouse(workbench, 0.6)
	var middle := _pixels(await _frame(), canvas)
	_check(_close(middle[0], before[0].lerp(full_colors[0], 0.5))
		and _close(middle[1], before[1].lerp(full_colors[1], 0.5))
		and middle[2] == before[2], "中間では指定した強さに応じて色が戻る")
	_seek_mouse(workbench, 0.0)
	var at_zero := _pixels(await _frame(), canvas)
	_check(at_zero == before and _copy_disabled(canvas), "0%に戻れば同じ画素に戻り、画面のコピーも止まる")
	_seek_mouse(workbench, 1.0)
	_check(_pixels(await _frame(), canvas) == full_colors, "再度同じ時刻へ動かしても画素は同じ")
	enabled = workbench.find_child("GrayscaleEnabled", true, false) as CheckButton
	enabled.button_pressed = false
	_check(_pixels(await _frame(), canvas) == before and _copy_disabled(canvas), "無効にすると範囲もキーも残して描画だけ止める")
	enabled.button_pressed = true

	var path := folder.path_join("scenario.json")
	initial._save(path)
	var restored := Author.new()
	var saved := restored.open(path) == OK
	_check(saved and restored.data.events[0].nodes[0].shot.tracks.back().region == BOX,
		"通常のシナリオ保存・再読込で範囲を保つ")
	initial.free()
	if saved:
		var player := Player.new()
		root.add_child(player)
		_check(player.begin(restored.data.events[0], {}), "ゲーム内の演出を開く")
		player.set_process(false)
		player._canvas.seek(peak)
		_check(_pixels(await _frame(), player._canvas) == full_colors,
			"ゲームでも同じ時刻に同じ画素を描く")
		player.free()
		var invalid: Dictionary = restored.data.events[0].nodes[0].shot.duplicate(true)
		var invalid_region: Dictionary = invalid.tracks.back()
		invalid_region.region.width = 0
		_check(not Cuts.validate(invalid).is_empty(), "幅が0の範囲は保存できない")
		invalid_region.region.width = BOX.width
		invalid_region.keys.strength[0][1] = 101
		_check(not Cuts.validate(invalid).is_empty(), "100%を超える強さのキーは保存できない")
		invalid_region.keys.strength[0][1] = 0
		var repeated: Dictionary = invalid_region.duplicate(true)
		repeated.id = "duplicate"
		invalid.tracks.append(repeated)
		_check(not Cuts.validate(invalid).is_empty(), "二つの範囲効果がある台本は検査で止まる")
		if OS.get_environment("VAHREN_REGION_BENCHMARK") == "1":
			await _measure(restored.data.events[0].nodes[0].shot)
	await process_frame
	_finish()


# 正方形の色分けした背景と、半透明の立ち絵を用意する。
func _original_shot() -> Dictionary:
	var backdrop := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	backdrop.fill(Color("#e03834"))
	backdrop.fill_rect(Rect2i(36, 0, 28, 32), Color("#35a479"))
	var portrait := Image.create_empty(160, 160, false, Image.FORMAT_RGBA8)
	portrait.fill(Color("#3847f4"))
	var scene_path := folder.path_join("scene.png")
	var portrait_path := folder.path_join("portrait.png")
	if backdrop.save_png(scene_path) != OK or portrait.save_png(portrait_path) != OK:
		return {}
	return {"duration": 2.0, "tracks": [
		{"id": "背景", "kind": "background", "source": scene_path, "start": 0, "end": 2,
			"properties": {}, "keys": {}},
		{"id": "立ち絵", "kind": "portrait", "source": portrait_path, "start": 0, "end": 2,
			# 160×160 の2倍を絵の中央 (910, 460) に置くので、x 750〜1070、y 300〜620 に出る。
			"properties": {"x": 910, "y": 460, "scale": 2, "opacity": 0.8}, "keys": {}},
		{"id": "字幕", "kind": "text", "start": 0, "end": 2,
			"properties": {"x": 700, "y": 535, "text": "範囲の上の字幕"}, "keys": {}},
	]}


# 実際のタイムラインが処理するドラッグで時刻を変える。
func _seek_mouse(workbench, at: float) -> void:
	var timeline = workbench._timeline
	var origin: Transform2D = timeline.get_global_transform_with_canvas()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = origin * Vector2(timeline.pixel(workbench.time + 0.001), 10)
	down.global_position = down.position
	root.push_input(down, true)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = origin * Vector2(timeline.pixel(at + 0.001), 10)
	move.global_position = move.position
	move.relative = move.position - down.position
	root.push_input(move, true)
	var release := down.duplicate() as InputEventMouseButton
	release.pressed = false
	release.position = move.position
	release.global_position = move.position
	root.push_input(release, true)


# 同じ演出座標を比べられるように表示領域に当てはめて読む。
func _sample(frame: Image, canvas: Control, point: Vector2) -> Color:
	var fit := minf(canvas.size.x / STAGE.x, canvas.size.y / STAGE.y)
	var where := (canvas.size - STAGE * fit) * 0.5 + point * fit
	return frame.get_pixelv(Vector2i(canvas.get_global_transform_with_canvas() * where))


func _pixels(frame: Image, canvas: Control) -> PackedColorArray:
	var values := PackedColorArray()
	for point: Vector2 in POINTS:
		values.append(_sample(frame, canvas, point))
	return values


func _visible_caption(frame: Image, canvas: Control) -> bool:
	for x in range(560, 820, 2):
		for y in range(502, 538, 2):
			var ink := _sample(frame, canvas, Vector2(x, y))
			if ink.r > 0.93 and ink.g > 0.93 and ink.b > 0.93:
				return true
	return false


func _close(actual: Color, expected: Color) -> bool:
	return absf(actual.r - expected.r) < 0.025 and absf(actual.g - expected.g) < 0.025 		and absf(actual.b - expected.b) < 0.025


func _gray(value: Color) -> bool:
	return absf(value.r - value.g) < 0.02 and absf(value.r - value.b) < 0.02


func _colored(value: Color) -> bool:
	return not _gray(value)


func _copy_disabled(canvas: Control) -> bool:
	var buffer := canvas.get_node_or_null("GrayscaleBuffer") as BackBufferCopy
	return buffer == null or buffer.copy_mode == BackBufferCopy.COPY_MODE_DISABLED


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# 同じ素材構成を描き直し、画素をCPUへ読み戻さずに1フレームの時間を測る。
func _measure(shot: Dictionary) -> void:
	var scene := shot.duplicate(true)
	for i in 16:
		var extra: Dictionary = scene.tracks[1].duplicate(true)
		extra.id = "extra_%d" % i
		extra.properties.x = 120 + i * 105
		extra.properties.y = 420 + i % 3 * 100
		scene.tracks.insert(2, extra)
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(scene)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var filter: Dictionary = scene.tracks.back()
	for _round in 2:
		for on: bool in [false, true]:
			filter.enabled = on
			await _warmup(canvas)
			var trials := PackedFloat64Array()
			for i in 45:
				var began := Time.get_ticks_usec()
				canvas.seek(1.0)
				await RenderingServer.frame_post_draw
				trials.append((Time.get_ticks_usec() - began) / 1000.0)
			trials.sort()
			print("範囲の白黒 %s、20トラック、%dフレーム、中央値 %.3f ms" % [
				"あり" if on else "なし", trials.size(), trials[trials.size() >> 1]])
	canvas.free()


func _warmup(canvas: Control) -> void:
	for i in 14:
		canvas.seek(1.0)
		await RenderingServer.frame_post_draw


func _press(parent: Node, title: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == title:
			button.pressed.emit()
			return true
	return false


func _check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + title)
	return ok


func _finish() -> void:
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("範囲の白黒：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
