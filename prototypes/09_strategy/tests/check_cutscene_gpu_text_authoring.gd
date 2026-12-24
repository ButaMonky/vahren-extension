# 画面で選んだ見本と文字を保存し、制作とプレイの両方で再生する。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Battle := preload("res://scripts/battle_cutscene.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("NG: 描画付きで実行してください。")
		quit(1)
		return
	root.size = Vector2i(1920, 1080)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.edit_shot({"duration": 4.0, "tracks": []})
	editor.add_track("gpu_particle")
	await process_frame
	var picker := editor.find_child("GpuPreset", true, false) as OptionButton
	if not _check(picker != null, "GPU粒子の見本を画面で選べる"):
		editor.free()
		_finish()
		return
	# 見本の名前には使い道の頭（「炎：」など）が付いている。
	var names := ["炎：火花", "地面：霧", "文字：文字の崩れ"]
	for label: String in names:
		picker = editor.find_child("GpuPreset", true, false) as OptionButton
		var index := -1
		for item in picker.item_count:
			if picker.get_item_text(item) == label:
				index = item
				break
		if not _check(index >= 0, "見本を選ぶ・" + label):
			continue
		picker.select(index)
		picker.item_selected.emit(index)
		editor.find_child("GpuPresetApply", true, false).pressed.emit()
		await process_frame
		_check(Gpu.validate(editor.shot.tracks[0].gpu).is_empty(), label + "の設定が保存できる")
		editor.seek(0.72)
		await RenderingServer.frame_post_draw
		var preset_band: Dictionary = editor._canvas._gpu_bands.get(editor.shot.tracks[0].id, {})
		_check(not preset_band.is_empty() and preset_band.problem.is_empty() and preset_band.node.count > 0,
			label + "の粒を下見に描く")
	var graph_toggle := editor.find_child("GpuCurveToggle", true, false) as Button
	if _check(graph_toggle != null, "演出画面に曲線を出す"):
		graph_toggle.button_pressed = true
		await process_frame
		var curve_pick := editor.find_child("GpuCurveChannel", true, false) as OptionButton
		for i in curve_pick.item_count:
			if curve_pick.get_item_metadata(i) == "gradient":
				curve_pick.select(i)
				curve_pick.item_selected.emit(i)
				break
		var points := editor.find_child("GpuCurvePoints", true, false) as OptionButton
		var prior_count := points.item_count
		editor.find_child("GpuCurveAdd", true, false).pressed.emit()
		editor.find_child("GpuApply", true, false).pressed.emit()
		_check(editor.shot.tracks[0].gpu.gradient.size() == prior_count + 1, "画面で色の途中点を足して帯に反映する")
		var graph_screenshot := OS.get_environment("VAHREN_GPU_CURVE_SCREENSHOT")
		if not graph_screenshot.is_empty():
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(graph_screenshot)
		graph_toggle.button_pressed = false
	var field := editor.find_child("GpuSourceText", true, false) as TextEdit
	if not _check(field != null, "文字を打てる"):
		editor.free()
		_finish()
		return
	field.text = "星の門"
	field.text_changed.emit()
	var style := editor.find_child("GpuFontChoice", true, false) as OptionButton
	style.select(1)
	style.item_selected.emit(1)
	var began := Time.get_ticks_usec()
	editor.find_child("GpuApply", true, false).pressed.emit()
	var prepared := (Time.get_ticks_usec() - began) / 1000.0
	await RenderingServer.frame_post_draw
	var first_frame := (Time.get_ticks_usec() - began) / 1000.0
	print("日本語3文字・104px　反映 %.2f ms / 初回描画まで %.2f ms" % [prepared, first_frame])
	var shot: Dictionary = editor.shot.duplicate(true)
	var id: String = shot.tracks[0].id
	var text: Dictionary = shot.tracks[0].gpu.emitter.get("text", {})
	_check(text.get("value") == "星の門" and text.get("style") == "bold", "文字と書体を帯に保存する")
	_check(editor._canvas.gpu_band_problem(id).is_empty(), "文字の粒を下見する")
	var timeline := editor._timeline
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(timeline.pixel(0.2), 10)
	timeline._gui_input(down)
	await RenderingServer.frame_post_draw
	var first := root.get_texture().get_image().get_region(Rect2i(240, 250, 900, 390))
	var move := InputEventMouseMotion.new()
	move.position = Vector2(timeline.pixel(1.8), 10)
	timeline._gui_input(move)
	await RenderingServer.frame_post_draw
	var later := root.get_texture().get_image().get_region(Rect2i(240, 250, 900, 390))
	move.position = down.position
	timeline._gui_input(move)
	await RenderingServer.frame_post_draw
	var again := root.get_texture().get_image().get_region(Rect2i(240, 250, 900, 390))
	_check(first.get_data() != later.get_data() and first.get_data() == again.get_data(),
		"目盛りのドラッグで文字が崩れ、同じ位置に戻る")
	var screenshot := OS.get_environment("VAHREN_GPU_TEXT_SCREENSHOT")
	if not screenshot.is_empty():
		move.position = Vector2(timeline.pixel(0.65), 10)
		timeline._gui_input(move)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(screenshot)
	editor.free()
	await _portable(shot, id)
	_finish()


# 書体ファイルを同梱し、移動した作品を再生する。
func _portable(shot: Dictionary, id: String) -> void:
	var folder := "user://gpu-text-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var font := OS.get_environment("VAHREN_GPU_TEXT_TEST_FONT")
	var font_file := folder.path_join("font." + font.get_extension())
	if not font.is_empty():
		_check(DirAccess.copy_absolute(font, font_file) == OK, "試験用に書体を複製する")
		shot.tracks[0].gpu.emitter.text["font"] = font_file
		shot.tracks[0].gpu.emitter.text["value"] = "Star Gate"
	var author := Author.new()
	author.data = Loader.load_json("res://data/strategy/city_workshop.json")
	author.data.events[0].nodes[0].shot = shot
	var save_path := folder.path_join("work.json")
	var pack := folder.path_join("pack")
	var moved := folder.path_join("moved")
	if _check(author.save(save_path) == OK and author.open(save_path) == OK, "作品を保存して開き直す " + author.problem):
		if _check(author.export_portable(pack) == OK, "持ち運び用作品を書き出す " + author.problem):
			var relocated := Author.new()
			var renamed := DirAccess.rename_absolute(pack, moved)
			if not font.is_empty():
				DirAccess.remove_absolute(font_file)
			var opened := relocated.open(moved.path_join(Author.Assets.FILE_NAME))
			if _check(renamed == OK and opened == OK, "別フォルダーの作品を開く " + relocated.problem):
				var loaded: Dictionary = relocated.data.events[0].nodes[0].shot
				if not font.is_empty():
					var battle_refs: Array[String] = []
					Battle.change_sources(loaded, func(path: String, kind: String) -> String:
						battle_refs.append(kind)
						return path)
					_check(battle_refs.has("gpu_font"), "戦闘台本も書体を素材として集める")
					_check(FileAccess.file_exists(loaded.tracks[0].gpu.emitter.text.font), "元のファイルを消しても書体が同梱されている")
				await _play(loaded, id)
	_clear_fixture(folder)


# 同梱し直した帯を戦略イベントと通常戦闘の再生入口で確認する。
func _play(shot: Dictionary, id: String) -> void:
	var player := Player.new()
	root.add_child(player)
	var document := {"id": "text_show", "name": "文字の試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}
	var accepted := player.begin(document, {})
	player.set_process(false)
	player._process(0.7)
	await RenderingServer.frame_post_draw
	_check(accepted and player._canvas.gpu_band_problem(id).is_empty()
		and player._canvas._gpu_bands.get(id, {}).get("node") != null, "戦略イベントで文字の粒を再生する")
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
		and overlays[0].gpu_band_problem(id).is_empty() and sim.tick > start_tick, "通常戦闘で進行を止めず文字の粒を再生する")
	battle.queue_free()
	await process_frame
	await create_timer(0.25).timeout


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


func _finish() -> void:
	print("GPU粒子の見本と文字　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
