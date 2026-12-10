# GPUの帯の保存形式、時間、描画順を確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Portable := preload("res://scripts/strategy/scenario_authoring.gd")
const Battle := preload("res://scripts/battle_cutscene.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var band := {"kind": "gpu_particle", "id": "sparks", "start": 1.0, "end": 3.0,
		"gpu": {"behavior": "explode", "count": 12}}
	var scene := {"duration": 4.0, "layer_order": "free", "tracks": [band,
		{"kind": "caption", "id": "words", "start": 0.0, "end": 4.0}]}
	var problem := Cuts.validate(scene)
	_check(problem.is_empty(), "GPUの帯を保存できる: " + problem)
	if problem.is_empty():
		var saved: Dictionary = JSON.parse_string(JSON.stringify(scene))
		_check(Cuts.validate(saved).is_empty(), "JSONで開き直せる")
		var at := Cuts.sample(saved, 2.0)
		_check(at.gpu_particles.size() == 1 and at.gpu_particles[0].offset == 1.0, "帯からの経過時刻")
		_check(at.order[0].id == "sparks" and at.order[1].id == "words", "帯の描画順")
		_check(Cuts.sample(saved, 3.0).gpu_particles.is_empty(), "帯の終了で消える")
		_check(Cuts.sample(saved, 2.0) == at, "巻き戻してから同時刻で一致")
		var paths: Array[String] = []
		var malformed := {"tracks": [{"kind": Cuts.GPU_PARTICLE, "source": "sample.png",
			"gpu": {"emitter": {"maps": []}, "children": []}}]}
		Battle.change_sources(malformed, func(path: String, _kind: String) -> String:
			paths.append(path)
			return path)
		_check(paths == ["sample.png"], "壊れた素材欄で地図の素材の確認が中断しない")
		band.gpu.count = -1
		_check(not Cuts.validate(scene).is_empty(), "発生数の誤りを拒否")
	if DisplayServer.get_name() != "headless":
		await _author_and_draw()
	print("GPU粒子の帯　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 編集画面の追加・反映を使い、保存と持ち運びを経た見た目を比較する。
func _author_and_draw() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.edit_shot({"duration": 4.0, "tracks": []})
	editor.add_track(Cuts.GPU_PARTICLE)
	await process_frame
	var apply := editor.find_child("GpuApply", true, false) as Button
	_check(apply != null, "エディターで GPU 粒子の帯と反映を出せる")
	if apply == null:
		editor.free()
		return
	var picker := editor.find_child("GpuChildEmission", true, false) as OptionButton
	picker.select(1)
	picker.item_selected.emit(1)
	apply.pressed.emit()
	var warning := editor.find_child("GpuProblem", true, false) as Label
	_check(warning.text.is_empty() and editor.shot.tracks[0].gpu.get("children", {}).get("mode") == "trail",
		"入力欄の変更が反映される： " + warning.text)
	var advanced := editor.find_child("GpuAdvancedSettings", true, false) as TextEdit
	advanced.text = JSON.stringify({"gravity": 321.0, "children": {"mode": "trail"}})
	editor.find_child("GpuAdvancedApply", true, false).pressed.emit()
	await process_frame
	apply = editor.find_child("GpuApply", true, false) as Button
	apply.pressed.emit()
	_check(editor.shot.tracks[0].gpu.get("gravity") == 321.0, "詳細の反映後に基本欄を反映しても設定を保つ")
	var shot: Dictionary = editor.shot.duplicate(true)
	_check(Cuts.validate(shot).is_empty() and editor._canvas._gpu_bands.size() == 1, "反映から共通プレビューに出る")
	var timeline := editor._timeline
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(timeline.pixel(1.0), 10.0)
	timeline._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(timeline.pixel(2.0), 10.0)
	timeline._gui_input(motion)
	_check(is_equal_approx(editor.time, 2.0) and is_equal_approx(editor._canvas.seconds, 2.0),
		"目盛りをドラッグすると同じ操作中に下見の時刻が動く")
	var screenshot := OS.get_environment("VAHREN_GPU_AUTHOR_SCREENSHOT")
	if not screenshot.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(screenshot)
	editor.free()

	var folder := "user://gpu-authoring-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("source.png")
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(path)
	var band: Dictionary = shot.tracks[0]
	band.source = path
	band.properties = {"x": 900.0, "y": 500.0, "scale": 4.0}
	band.gpu = {"behavior": "explode", "count": 60, "life": 2.0, "velocity": 100.0,
		"emitter": {"kind": "image", "step": 3, "maps": {"image": path}, "wipe": {"duration": 1.0}},
		"shape": "sprite", "sprite": path, "children": {"mode": "trail", "rate": 1.0, "shape": "sprite", "sprite": path}}
	var author := Portable.new()
	author.data = Loader.load_json("res://data/strategy/city_workshop.json")
	author.data.events[0].nodes[0].shot = shot
	var save_path := folder.path_join("work.json")
	var packaged := folder.path_join("exported")
	var moved := folder.path_join("moved")
	if _check(author.save(save_path) == OK and author.open(save_path) == OK, "GPUの帯を作品に保存して開ける"):
		var exported: Error = author.export_portable(packaged)
		_check(exported == OK, "発生源・地図・親子の粒のPNGを同梱できる")
		if exported == OK:
			var moved_ok := DirAccess.rename_absolute(packaged, moved) == OK
			DirAccess.remove_absolute(path)
			var relocated := Portable.new()
			var result: Error = relocated.open(moved.path_join(Portable.Assets.FILE_NAME))
			if _check(moved_ok and result == OK, "移動後の作品が元絵を削除しても開く：%s / %s" % [result, relocated.problem]):
				var reopened: Dictionary = relocated.data.events[0].nodes[0].shot
				await _view_and_benchmark(reopened)
				await _play_in_game(reopened)
	_clear_fixture(folder)


# 戦闘地図の書き出しと共通表示の両方で、同じ素材と時間を使う。
func _view_and_benchmark(shot: Dictionary) -> void:
	var paths: Array[String] = []
	Battle.change_sources(shot, func(path: String, kind: String) -> String:
		paths.append(kind + " " + path)
		return path)
	_check(Battle.playable(shot) and paths.size() == 4, "戦闘の台本も4か所の画像を持ち運べる")
	var surface := SubViewport.new()
	surface.size = Vector2i(960, 540)
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var canvas := Canvas.new()
	surface.add_child(canvas)
	canvas.size = Vector2(surface.size)
	canvas.present(shot)
	var id: String = shot.tracks[0].id
	if _check(canvas.gpu_band_problem(id).is_empty(), "移動後のPNGを共通キャンバスで読める"):
		await _draw_at(canvas, 0.75)
		var before := surface.get_texture().get_image()
		var node: Node = canvas._gpu_bands[id].node
		var mesh: MultiMesh = node._instance.multimesh
		_check(node.count > 0 and node._children != null, "画面の帯から親子の粒を作る")
		await _draw_at(canvas, 0.15)
		var rewound := surface.get_texture().get_image()
		await _draw_at(canvas, 0.75)
		var again := surface.get_texture().get_image()
		_check(before.get_data() != rewound.get_data() and before.get_data() == again.get_data(),
			"巻き戻しで絵が変わり、同じ時刻の実描画が一致する")
		_check(canvas._gpu_bands[id].node == node and node._instance.multimesh == mesh,
			"ドラッグ中に粒ごとの描画データを作り直さない")
	await _check_layer_pixels(canvas, surface)
	await _check_band_cache(canvas)
	var previous_vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for amount in [10000, 100000]:
		var demo := {"duration": 4.0, "tracks": [{"kind": Cuts.GPU_PARTICLE, "id": "bench",
			"start": 0.0, "end": 4.0, "gpu": {"behavior": "explode", "count": amount, "life": 4.0, "size": 4.0}}]}
		var start := Time.get_ticks_usec()
		canvas.present(demo)
		var setup_ms := (Time.get_ticks_usec() - start) / 1000.0
		await RenderingServer.frame_post_draw
		var first_ms := (Time.get_ticks_usec() - start) / 1000.0
		for warmup in 4:
			await _draw_at(canvas, 0.1 * warmup)
		var playback := await _measure(canvas, false)
		var scrub := await _measure(canvas, true)
		print("%d粒　準備 %.2f ms、初回描画まで %.2f ms、再生 平均 %.2f / 最大 %.2f ms、つまみ移動 平均 %.2f / 最大 %.2f ms" %
			[amount, setup_ms, first_ms, playback.x, playback.y, scrub.x, scrub.y])
	DisplayServer.window_set_vsync_mode(previous_vsync)
	surface.free()


# 色で隠す帯を前後に動かし、合成順を表示の画素で確かめる。
func _check_layer_pixels(canvas: Control, surface: SubViewport) -> void:
	var particles := {"id": "red", "kind": Cuts.GPU_PARTICLE, "start": 0.0, "end": 2.0,
		"gpu": {"behavior": "explode", "count": 1, "velocity": 0, "size": 128,
			"color_mode": "over_life", "gradient": [[0.0, "#ff0000"], [1.0, "#ff0000"]]}}
	var cover := {"id": "blue", "kind": "effect", "start": 0.0, "end": 2.0, "properties": {"color": "#0000ffff"}}
	var scene := {"duration": 2.0, "layer_order": "free", "tracks": [particles, cover]}
	canvas.present(scene)
	await _draw_at(canvas, 0.5)
	var center := surface.size / 2
	var covered := surface.get_texture().get_image().get_pixelv(center)
	scene.tracks = [cover, particles]
	canvas.shot = scene
	await _draw_at(canvas, 0.5)
	var front := surface.get_texture().get_image().get_pixelv(center)
	_check(covered.b > 0.9 and front.r > 0.9, "帯の前後で実際に粒が隠れる")
	particles.properties = {"opacity": 0.0}
	await _draw_at(canvas, 0.5)
	var hidden := surface.get_texture().get_image().get_pixelv(center)
	_check(hidden.b > 0.9 and hidden.r < 0.1, "色の曲線を使う粒にも帯の不透明度が効く")


# 三つの帯すべてを外れ、戻ったときにも描画データが同じかを確かめる。
func _check_band_cache(canvas: Control) -> void:
	var scene := {"duration": 4.0, "tracks": []}
	for index in 3:
		scene.tracks.append({"kind": Cuts.GPU_PARTICLE, "id": "cache%d" % index,
			"start": 0.0, "end": 2.0, "gpu": {"behavior": "explode", "count": 1000}})
	canvas.present(scene)
	await _draw_at(canvas, 1.0)
	var original: Array[MultiMesh] = []
	for track: Dictionary in scene.tracks:
		original.append(canvas._gpu_bands[track.id].node._instance.multimesh)
	await _draw_at(canvas, 3.0)
	var all_hidden: bool = canvas._gpu_bands.values().all(func(item: Dictionary) -> bool: return not item.clip.visible)
	await _draw_at(canvas, 1.0)
	var restored := true
	for index in 3:
		var id: String = scene.tracks[index].id
		restored = restored and canvas._gpu_bands[id].node._instance.multimesh == original[index]
	_check(all_hidden and restored, "三つの帯の外から戻っても粒を作り直さない")


# 同じ帯を戦略イベントと通常戦闘の再生入口へ渡す。
func _play_in_game(shot: Dictionary) -> void:
	var id: String = shot.tracks[0].id
	var player := Player.new()
	root.add_child(player)
	var document := {"id": "gpu_show", "name": "粒子の試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}
	var accepted := player.begin(document, {})
	player.set_process(false)
	player._process(0.75)
	await RenderingServer.frame_post_draw
	_check(accepted and player._shot_active and player._canvas._gpu_bands.has(id)
		and is_equal_approx(player._canvas._gpu_bands[id].time, 0.75),
		"戦略イベントの進行に合わせて GPU の帯を再生する")
	player.free()

	var stage: Dictionary = Loader.load_json("res://data/stage_temae_yarare.json")
	stage._seed = 12345
	stage.extra_gimmicks = []
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	bridge.battle_request.clear()
	var battle := current_scene
	battle.set_process(false)
	var sim: RefCounted = battle.sim
	var start_tick: int = sim.tick
	sim.gimmicks.gimmicks.append({"start": start_tick, "data": {"tracks": [
		{"type": "cutscene", "start": 0.0, "end": shot.duration, "shot": shot, "cutscene_order": 0}]}})
	for i in 30:
		battle._process(sim.dt)
	await RenderingServer.frame_post_draw
	var overlays: Array = battle.gimmick_view._cutscene_overlays.values()
	_check(not overlays.is_empty() and overlays[0]._gpu_bands.has(id)
		and overlays[0]._gpu_bands[id].time > 0.0 and sim.tick > start_tick,
		"戦闘の時間を止めずに GPU の帯を再生する")
	battle.queue_free()
	await process_frame
	await create_timer(0.25).timeout


func _draw_at(canvas: Control, at: float) -> void:
	canvas.seek(at)
	await RenderingServer.frame_post_draw


# 描画終了の通知までを測り、画像の読み戻し時間は含めない。
func _measure(canvas: Control, scrub: bool) -> Vector2:
	var total := 0.0
	var peak := 0.0
	for i in 24:
		var at := float((i * 17) % 24) / 12.0 if scrub else float(i) / 24.0
		var start := Time.get_ticks_usec()
		canvas.seek(at, not scrub)
		await RenderingServer.frame_post_draw
		var elapsed := (Time.get_ticks_usec() - start) / 1000.0
		total += elapsed
		peak = maxf(peak, elapsed)
	return Vector2(total / 24.0, peak)


# 試験専用のフォルダーだけを片づける。
func _clear_fixture(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder):
		_clear_fixture(folder.path_join(name))
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
