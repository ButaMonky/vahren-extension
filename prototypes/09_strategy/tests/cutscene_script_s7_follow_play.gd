# 効果「マウスに合わせて動く」（#2673 段階7c）：ゲームの演出画面、下見の「マウスを試す」、書き出し用の描画。
extends SceneTree

# 編集画面を先に読む（逆の順だと、終了時に読み込みの残りが leaked と出る）。
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const FrameRender := preload("res://scripts/strategy/cutscene_frame_render.gd")

const TITLE := "マウスに合わせて動く"
const RED := Color(0.8, 0.2, 0.2)
const MID := Vector2(960, 540)
# 下見の枠の目印が物の中心に重なるので、少しずらした点の色を見る。
const OFF_CENTER := Vector2(12, 12)

var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	folder = ProjectSettings.globalize_path("user://script-follow-play-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	await _game()
	await _preview()
	print("マウスに合わせて動く（画面）　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _frames(count := 6) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _picture(delay: float, scale := 1.0) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.properties["own_follow_02"] = delay
	return {"id": "red", "kind": "portrait", "layer": 1, "start": 0.0, "end": 60.0, "source": folder.path_join("red.png"),
		"properties": {"x": 960.0, "y": 540.0, "scale": scale}, "attached_effects": [item]}


func _doc(delay: float) -> Dictionary:
	var shot := {"duration": 60.0, "layer_order": "free", "tracks": [_picture(delay)],
		"markers": [{"name": "一", "time": 1.0, "kind": "stop"}, {"name": "二", "time": 30.0, "kind": "stop"}]}
	return {"id": "follow_test", "name": "追う", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "一", "next": "after", "shot": shot},
		{"id": "after", "kind": "shot", "title": "二", "next": "end", "shot": shot.duplicate(true)},
		{"id": "end", "kind": "end", "text": "終"}]}


func _open(delay: float) -> Control:
	var player := Player.new()
	root.add_child(player)
	_check(player.begin(_doc(delay), {}), "台本を始める %s" % player.flow.problem)
	await _frames(3)
	player._process(2.0)
	player.set_process(false)
	_check(player._stop_state.waiting, "クリック待ちで止まる")
	return player


func _move_to(player: Control, stage: Vector2) -> void:
	var canvas: Control = player._canvas
	var event := InputEventMouseMotion.new()
	event.position = canvas.get_global_transform_with_canvas() * canvas._stage_view() * stage
	event.global_position = event.position
	root.push_input(event, true)


func _at(canvas: Control) -> Vector2:
	var pose: Dictionary = canvas._pose.portraits[0].pose
	return Vector2(float(pose.x), float(pose.y))


func _game() -> void:
	var player: Control = await _open(0.0)
	var time: float = player._stop_state.t
	_move_to(player, Vector2(400, 300))
	player._process(1.0 / 60.0)
	_check(_at(player._canvas).distance_to(Vector2(400, 300)) < 1.0 and player._stop_state.t == time,
		"クリック待ちのまま次のコマで追う %s" % _at(player._canvas))
	player.free()
	player = await _open(0.5)
	time = player._stop_state.t
	_move_to(player, Vector2(400, 300))
	player._process(0.1)
	var first := _at(player._canvas).distance_to(Vector2(400, 300))
	player._process(0.1)
	var second := _at(player._canvas).distance_to(Vector2(400, 300))
	_check(second < first and second > 1.0, "数コマかけて近づく %s %s" % [first, second])
	for i in 40:
		player._process(0.1)
	_check(_at(player._canvas).distance_to(Vector2(400, 300)) < 1.0 and player._stop_state.t == time,
		"追い付いても時間の帯は進まない %s" % _at(player._canvas))
	player._advance()
	_check(player.flow.current_id == "after" and _at(player._canvas).distance_to(MID) < 1.0,
		"次の場面は元の場所から %s" % _at(player._canvas))
	player._process(0.1)
	_check(_at(player._canvas).distance_to(MID) > 10.0, "次の場面でも追い直す %s" % _at(player._canvas))
	player.free()


func _red_at(canvas: Control, point: Vector2) -> bool:
	var at: Vector2 = canvas.get_global_transform_with_canvas() * canvas._stage_view() * (point + MID + OFF_CENTER)
	var color := root.get_texture().get_image().get_pixelv(Vector2i(at.round()))
	return absf(color.r - RED.r) < 0.04 and absf(color.g - RED.g) < 0.04 and absf(color.b - RED.b) < 0.04


func _preview() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [_picture(0.5, 2.0)]}
	shot.tracks[0].end = 2.0
	var work: Workbench = Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edit_shot(shot)
	work._show_aux_bars(true)
	work.select_track(0)
	work.seek(0.5)
	await _frames()
	var toggle := work.find_child("StoryMouseTry", true, false) as BaseButton
	var canvas: Control = work._canvas
	toggle.button_pressed = true
	await _frames()
	var target := Vector2(150, -90)
	var event := InputEventMouseMotion.new()
	event.position = canvas.get_global_transform_with_canvas() * canvas._stage_view() * (target + MID)
	event.global_position = event.position
	root.push_input(event, true)
	await process_frame
	await process_frame
	_check(not work._playing and canvas.follow_moving(), "一時停止中に追い始める")
	var started := Time.get_ticks_msec()
	while canvas.follow_moving() and Time.get_ticks_msec() - started < 10000:
		await process_frame
	await _frames()
	_check(not canvas.follow_moving() and _at(canvas).distance_to(MID + target) < 1.0 and _red_at(canvas, target),
		"目標まで動く %s" % _at(canvas))
	var entry: Dictionary = canvas.follow_store.values()[0]
	var clock: float = entry.clock
	await _frames(20)
	_check(canvas.follow_store.values()[0].clock == clock, "追い付いたら描き直しが止まる")
	var image: Image = await FrameRender.render(work, 0.5)
	var center := image.get_pixelv(Vector2i(MID + OFF_CENTER))
	var there := image.get_pixelv(Vector2i(MID + target + OFF_CENTER))
	_check(absf(center.r - RED.r) < 0.04 and absf(center.g - RED.g) < 0.04, "書き出し用の描画は中央 %s" % center)
	_check(absf(there.g - RED.g) > 0.04 or absf(there.r - RED.r) > 0.04, "書き出し用は指した点に出ない %s" % there)
	toggle.button_pressed = false
	await _frames()
	_check(canvas.follow_store.is_empty() and _at(canvas) == MID and _red_at(canvas, Vector2.ZERO), "切にすると中央 %s" % _at(canvas))
	work.queue_free()
	await process_frame
