# 専用作品をタイトルから開き、演出の前後シークを計測し、通常出撃で同じ演出を確かめる。
extends "res://tests/editor_blank_project_campaign.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const STAGE_SIZE := Vector2i(1920, 1080)
const SAMPLES := 120
const PHASES := [
	["少数", 1.5, 2.5, 2.0],
	["密集", 7.5, 9.5, 8.0],
	["カメラ移動", 10.25, 13.75, 12.0],
]
const ART_AREA := Rect2i(300, 280, 1320, 535)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _check(args.size() == 1 and FileAccess.file_exists(args[0])
			and DisplayServer.get_name() != "headless", "画面つきで作品ファイルを指定"):
		_end_trial()
		return
	root.size = STAGE_SIZE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	var game := await _title()
	if not await _open_fixture(game, args[0]):
		_end_trial()
		return
	var story: Control = game._story_view
	story.set_process(false)
	var canvas: Control = story._canvas
	if not _check(Vector2i(root.get_texture().get_size()) == STAGE_SIZE and canvas.size == Vector2(STAGE_SIZE),
			"画像と演出の表示領域が1920×1080"):
		print("実測サイズ ", root.get_texture().get_size(), " / ", canvas.size)
		_end_trial()
		return
	var pixels := await _sample_strategy(canvas)
	if await _depart(game, story):
		await _check_battle_samples(pixels)
	_end_trial()


func _open_fixture(game: Node, path: String) -> bool:
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから作品の制作を開く"):
		return false
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…"), "作品を選ぶ窓を開く"):
		return false
	var dialog := _last_file(editor)
	if not _check(dialog != null, "別フォルダーの作品を選べる"):
		return false
	dialog.file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == "橋番の三つのしるし" and _press(editor, "試遊"),
			"移動した作品を開いて試遊"):
		return false
	return _check(_press(game.dialog, "西の道守隊　（", true) and game._story_view != null
		and game._story_view.flow.current().kind == "shot", "勢力選択から通常の戦略演出を開く")


func _sample_strategy(canvas: Control) -> Dictionary:
	var shot: Dictionary = canvas.shot
	var results := {}
	for phase: Array in PHASES:
		var name: String = phase[0]
		var at: float = phase[3]
		var count := _particle_count(Cuts.sample(shot, at))
		_check(count == (24 if name == "少数" else 2160), name + "・基準時刻の粒数 %d" % count)
		if name == "カメラ移動":
			var left: Dictionary = Cuts.sample(shot, 11.5).camera
			var right: Dictionary = Cuts.sample(shot, 13.5).camera
			_check(left.x != right.x and left.zoom > 1, "密集状態でカメラを移動・拡大")
		await _measure(canvas, phase, false, "戦略")
		var forward := await _snapshot(canvas, at, float(phase[1]))
		await _measure(canvas, phase, true, "戦略")
		var backward := await _snapshot(canvas, at, float(phase[2]))
		_check(forward == backward, name + "・前後のシークで同時刻の画像が一致")
		print("基準画像 ", name, " ", forward)
		results[at] = forward
	var capture := OS.get_environment("VAHREN_VFX_FIXTURE_CAPTURE")
	if not capture.is_empty():
		canvas.seek(8.0)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "密集区間を画像で記録")
	return results


func _measure(canvas: Control, phase: Array, reverse: bool, screen: String) -> void:
	var from := float(phase[2] if reverse else phase[1])
	var to := float(phase[1] if reverse else phase[2])
	canvas.seek(from + (0.01 if reverse else -0.01))
	await process_frame
	await RenderingServer.frame_post_draw
	var elapsed: Array[float] = []
	for i in SAMPLES:
		var at := lerpf(from, to, float(i) / float(SAMPLES - 1))
		var started := Time.get_ticks_usec()
		canvas.seek(at)
		await RenderingServer.frame_post_draw
		elapsed.append((Time.get_ticks_usec() - started) / 1000.0)
	elapsed.sort()
	var median := (elapsed[SAMPLES / 2 - 1] + elapsed[SAMPLES / 2]) * 0.5
	print("計測 %s %s %s %d件 中央値 %.3f ms P95 %.3f ms 最大 %.3f ms" % [
		screen, phase[0], "逆" if reverse else "正", SAMPLES, median, elapsed[113], elapsed.back()])


func _snapshot(canvas: Control, at: float, before: float) -> String:
	canvas.seek(before)
	await process_frame
	await RenderingServer.frame_post_draw
	canvas.seek(at)
	await process_frame
	await RenderingServer.frame_post_draw
	return _pixel_digest()


func _pixel_digest() -> String:
	var image := root.get_texture().get_image().get_region(ART_AREA)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(image.get_data())
	return digest.finish().hex_encode()


func _particle_count(frame: Dictionary) -> int:
	var count := 0
	for entry: Dictionary in frame.particles:
		count += Cuts.particle_points(entry).size()
	return count


func _depart(game: Node, story: Control) -> bool:
	if not _check(_press(story._footer, "次へ") and _press(story._footer, "戦略地図へ"),
			"演出のあと作例の出撃指示へ進む"):
		return false
	var deadline := Time.get_ticks_msec() + 6000
	while not game.core.is_player_turn() and game.dialog == null and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(game.core.is_player_turn() and game.dialog == null, "西の出撃を指示できる"):
		return false
	_click(game.overlay, game.base_pos("base_1"))
	await process_frame
	if not _check(_click_item(game.person_list, "person_1") and _press(game, "出撃"), "隊長を選んで出撃"):
		return false
	_click(game.overlay, game.base_pos("base_2"))
	await process_frame
	return _check(_press(game.dialog, "戦う（戦闘画面へ）"), "指定した地図で通常戦闘を開く")


func _check_battle_samples(expected: Dictionary) -> void:
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	var sim = battle.sim
	var measured_canvas: Control
	_check(_object_count(sim.map.objects, "bridge_wood") == 12, "戦闘開始時は木橋が残る")
	for phase: Array in PHASES:
		var at: float = phase[3]
		var tick := roundi((1.0 + at) / sim.dt)
		while sim.tick < tick and sim.winner == -1:
			sim.step()
		battle.paused = false
		battle._process(0.0)
		var canvas: Control = battle.gimmick_view._cutscene
		if not _check(canvas != null and canvas.visible and is_equal_approx(canvas.seconds, at),
			phase[0] + "・通常戦闘で所定の時刻の演出を表示"):
			continue
		measured_canvas = canvas
		await process_frame
		await RenderingServer.frame_post_draw
		_check(_pixel_digest() == expected[at], phase[0] + "・通常戦闘で戦略演出と同じ画素")
	_check(_object_count(sim.map.objects, "bridge_debris") == 12
		and _object_count(sim.map.objects, "bridge_wood") == 0, "戦闘の台本で12マスの木橋が崩れる")
	if measured_canvas != null:
		for phase: Array in PHASES:
			await _measure(measured_canvas, phase, false, "戦闘")
			await _measure(measured_canvas, phase, true, "戦闘")


func _object_count(objects: Array, id: String) -> int:
	return objects.filter(func(object: Dictionary) -> bool: return object.id == id).size()


func _end_trial() -> void:
	if _bridge != null:
		_bridge.core = null
		_bridge.battle_request.clear()
	print("粒子比較用作品　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
