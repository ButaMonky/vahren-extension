# #1201：下見に重ねる「配置の目安」。既定は非表示で、切り替えても作品データと編集履歴は変わらない。
# 線は演出が実際に映る矩形（舞台を下見に当てはめた枠）に合わせ、狭い下見・カメラの拡大・表示の余白でも追従する。
# 線を通して下見の物を選んで動かせ、再生中も崩れない。カメラ経路の編集中は隠し、ゲームの画面（演出の描画部品）には入らない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Guide := preload("res://scripts/strategy/cutscene_safe_area_guide.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0
var board: Board
var guide: Guide


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://issue-1201-safe-area-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var picture := folder.path_join("人物.png")
	var image := Image.create_empty(64, 72, false, Image.FORMAT_RGBA8)
	image.fill(Color.CORAL)
	image.save_png(picture)
	var shot := {"duration": 4.0, "tracks": [
		{"id": "camera", "kind": "camera", "start": 0.0, "end": 4.0, "properties": {"x": 960.0, "y": 540.0, "zoom": 1.4}},
		{"id": "edge", "kind": "portrait", "start": 0.0, "end": 4.0, "source": picture,
			"properties": {"x": 1500.0, "y": 850.0, "scale": 3.0}},
		{"id": "line", "kind": "text", "start": 0.0, "end": 1.5, "properties": {"text": "短い字幕"}},
	]}
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(shot)
	board.select_track(2)
	board.seek(1.0)
	await settle()
	guide = board.find_child("StorySafeAreaGuide", true, false) as Guide
	var mode := board.find_child("StorySafeAreaMode", true, false) as CheckButton
	if not check(guide != null and mode != null, "「配置の目安」の切替と線がある"):
		await finish()
		return
	check(not mode.button_pressed and not guide.visible, "既定は非表示")
	check(guide.mouse_filter == Control.MOUSE_FILTER_IGNORE, "線はマウスを受け取らない")
	# 1) 表示しても作品データと履歴は変わらず、線は演出が映る矩形に合う（字幕を選んでいても使える）
	var data: Dictionary = board.shot.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	await settle()
	var off_image := root.get_texture().get_image()
	mode.button_pressed = true
	await settle()
	var on_image := root.get_texture().get_image()
	check(guide.visible and board.selected == 2, "字幕を選んだまま表示できる")
	var capture := OS.get_environment("VAHREN_SAFE_AREA_CAPTURE")
	if not capture.is_empty():
		on_image.save_png(capture)
	check_frame("1920×1080の下見")
	check(differs(off_image, on_image, Guide.safe_rect(guide.stage)) and differs(off_image, on_image, guide.stage),
		"外枠と内側の目安の線が実際に描かれる")
	mode.button_pressed = false
	await settle()
	check(not guide.visible, "切り替えで隠れる")
	mode.button_pressed = true
	await settle()
	check(board.shot == data and board.get_edit_history().labels.size() == history, "切り替えても作品データと履歴は変わらない")
	check(not JSON.stringify(board.shot).contains("safe_area") and not JSON.stringify(board.shot).contains("配置の目安"), "保存する演出に目安の設定は入らない")
	# 2) 下見を狭くしても、16:9の映る矩形に追従する
	root.size = Vector2i(1200, 1080)
	await settle()
	check_frame("狭い下見")
	root.size = Vector2i(1920, 1080)
	await settle()
	check_frame("元の広さに戻した下見")
	# 3) 線を通して、端に置いた立ち絵を選んで動かせる
	var objects := board.find_child("StoryObjectGuide", true, false) as Control
	var item := {}
	for row: Dictionary in objects.get("items"):
		if row.id == "edge":
			item = row
	if check(not item.is_empty(), "端の立ち絵が下見にある"):
		var at: Vector2 = (item.quad[0] + item.quad[2]) * 0.5
		click(objects.get_global_transform_with_canvas() * at)
		await settle()
		check(board.selected == 1, "目安を表示したまま、端の立ち絵をクリックで選べる")
		var before := float(board.shot.tracks[1].properties.x)
		var start := objects.get_global_transform_with_canvas() * at
		drag(start, start + Vector2(-60, 0))
		await settle()
		check(absf(float(board.shot.tracks[1].properties.x) - before) > 5.0, "目安を表示したまま、立ち絵をドラッグで動かせる")
		board.undo_edit()
		await settle()
	# 4) 再生中も矩形に合ったまま
	board.seek(0.0)
	board._toggle()
	for i in 10:
		await process_frame
	check(board._playing and guide.visible, "再生中も表示したまま")
	check_frame("再生中")
	board.pause()
	await settle()
	# 5) カメラ経路の編集中は、下見の縮尺が変わるので隠す。閉じると戻る
	board.select_track(0)
	await settle()
	var path_mode := board.find_child("StoryCameraPathMode", true, false) as BaseButton
	if check(path_mode != null, "カメラ経路の編集の切替がある"):
		path_mode.pressed.emit()
		await settle()
		var camera_guide := board.find_child("StoryCameraPathGuide", true, false) as Control
		check(camera_guide.visible and not guide.visible, "カメラ経路の編集中は目安を隠す")
		path_mode = board.find_child("StoryCameraPathMode", true, false) as BaseButton
		path_mode.pressed.emit()
		await settle()
		check(not camera_guide.visible and guide.visible, "経路の編集を閉じると目安が戻る")
		check_frame("経路の編集を閉じた後")
	# 6) ゲームで使う演出の描画部品には入らない
	check(board._canvas.find_child("StorySafeAreaGuide", true, false) == null and guide.get_parent() != board._canvas,
		"目安は演出の描画部品の外にある")
	await finish()


# 線の外枠が、下見の描画部品が舞台を当てはめた矩形と一致し、内側の目安は各辺5%か。
func check_frame(title: String) -> void:
	var view: Transform2D = board._canvas._stage_view()
	var expected := view * Rect2(Vector2.ZERO, Cuts.STAGE_SIZE)
	var origin := guide.get_global_transform().origin - (board._canvas as Control).get_global_transform().origin
	var stage := Rect2(guide.stage.position + origin, guide.stage.size)
	var canvas_size: Vector2 = (board._canvas as Control).size
	var inner := Guide.safe_rect(guide.stage)
	check(stage.position.distance_to(expected.position) < 0.5 and stage.size.distance_to(expected.size) < 0.5
			and absf(stage.size.x / stage.size.y - 16.0 / 9.0) < 0.01
			and stage.size.x <= canvas_size.x + 0.5 and stage.size.y <= canvas_size.y + 0.5,
		"%s：外枠が演出の映る矩形に合う（%s／下見 %s）" % [title, str(stage), str(canvas_size)])
	check(absf(inner.position.x - guide.stage.position.x - guide.stage.size.x * 0.05) < 0.01
			and absf(inner.end.y - (guide.stage.end.y - guide.stage.size.y * 0.05)) < 0.01,
		"%s：内側の目安は各辺5%%" % title)


# 線の上の帯（上辺の中央付近）で、表示の前後に色が変わった画素があるか。
func differs(before: Image, after: Image, box: Rect2) -> bool:
	var offset := guide.get_global_transform_with_canvas().origin
	var top := (box.position + offset).round()
	for x in range(int(top.x + box.size.x * 0.4), int(top.x + box.size.x * 0.6)):
		for y in range(int(top.y) - 2, int(top.y) + 3):
			if x < 0 or y < 0 or x >= before.get_width() or y >= before.get_height():
				continue
			if not before.get_pixel(x, y).is_equal_approx(after.get_pixel(x, y)):
				return true
	return false


func settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func click(point: Vector2) -> void:
	mouse(point, true)
	mouse(point, false)


func drag(first: Vector2, last: Vector2) -> void:
	mouse(first, true)
	var previous := first
	for fraction: float in [0.35, 0.65, 1.0]:
		var motion := InputEventMouseMotion.new()
		motion.position = first.lerp(last, fraction)
		motion.global_position = motion.position
		motion.relative = motion.position - previous
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.alt_pressed = true
		root.push_input(motion, true)
		previous = motion.position
	mouse(last, false)


func mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func finish() -> void:
	board.queue_free()
	await process_frame
	print("下見の配置の目安　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
	return ok
