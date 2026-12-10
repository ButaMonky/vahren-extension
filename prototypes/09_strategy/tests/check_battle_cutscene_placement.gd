# 通常の戦闘画面で、台本の演出の配置とカメラへの追従を確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const SAMPLE := "res://data/battle/cutscenes/temae_yarare_sample.json"
const STAGE := "res://data/stage_temae_yarare.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 同じ台本を3層に置き、戦闘を進めて比較する。
func _run() -> void:
	var source: Dictionary = Loader.load_json(SAMPLE)
	var shot: Dictionary = source.tracks[0].shot
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	var tracks := await _author(shot)
	var stage: Dictionary = Loader.load_json(STAGE)
	stage._seed = 12345
	stage.extra_gimmicks = []
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	bridge.battle_request.clear()
	var battle: Node = current_scene
	battle.set_process(false)
	var sim: RefCounted = battle.sim
	sim.gimmicks.gimmicks.append({"start": sim.tick, "data": {"tracks": tracks}})
	var dt: float = sim.dt
	for i in 22:
		battle._process(dt)
	var view: Node = battle.gimmick_view
	var canvases: Array = view._cutscene_overlays.values()
	if _check(canvases.size() == 3, "配置を保存・再読込して同じ演出を3層で表示できる"):
		var top: Control = canvases[0]
		var below: Control = canvases[1]
		var world: Control = canvases[2]
		var hud: CanvasLayer = battle.hud.get_parent()
		_check(top.get_canvas_layer_node().layer > hud.layer, "旧来の指定なしはHUDより上")
		_check(below.get_canvas_layer_node() == view._layer and below.z_index > view._flash.z_index
			and below.get_canvas_layer_node().layer < hud.layer and below.size.is_equal_approx(top.size),
			"HUDの下は天気の上で、画面全体に表示する")
		_check(world.get_canvas_layer_node() == null and world.z_index > 4
			and is_equal_approx(world.size.x, 256.0), "戦場内はユニットの上、天気の下")
		var placed: Vector2 = world.get_global_rect().get_center()
		var ground: Vector2 = battle.view.to_global(view._particle_ground(32.5, 20.5))
		_check(placed.is_equal_approx(ground), "戦場内の演出の中心は指定したマスの地面")
		var world_before: Vector2 = world.get_global_transform_with_canvas().origin
		var screen_before: Vector2 = below.get_global_transform_with_canvas().origin
		battle.camera.position += Vector2(71, 43)
		battle.camera.force_update_scroll()
		_check(not world.get_global_transform_with_canvas().origin.is_equal_approx(world_before)
			and below.get_global_transform_with_canvas().origin.is_equal_approx(screen_before), "戦場内だけカメラの移動に追従")
	_check(sim.tick >= 22 and not battle.gimmick_view.dialogue_active(), "表示先にかかわらず戦闘は止まらない")
	battle.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	print("戦闘演出の表示先　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 戦場内とHUDの上下は、作者画面で指定して書き出した台本を使う。
func _author(shot: Dictionary) -> Array:
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(Map.blank_dict(48, 36))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	var menu: PopupMenu = tool._add_track.get_popup()
	var track_id := -1
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("戦略演出"):
			track_id = menu.get_item_id(index)
			break
	for mode in 3:
		menu.id_pressed.emit(track_id)
		var track: Dictionary = tool.tracks()[-1]
		track.shot = shot
		track.shot_name = "手前やられ"
		track.cutscene_order = 0
		tool._build_props()
		var picker := editor.find_child("BattleCutscenePlacement", true, false) as OptionButton
		if not _check(picker != null and picker.selected == 0, "作者画面で従来の表示先を選べる"):
			break
		if mode != 0:
			picker.select(mode)
			picker.item_selected.emit(mode)
		if mode == 2:
			var x := editor.find_child("BattleCutsceneWorldX", true, false) as SpinBox
			var y := editor.find_child("BattleCutsceneWorldY", true, false) as SpinBox
			var width := editor.find_child("BattleCutsceneWorldWidth", true, false) as SpinBox
			if _check(x != null and y != null and width != null, "戦場内のマスと表示幅を指定できる"):
				x.value = 32
				y.value = 20
				width.value = 256
				await _capture_author(width)
	var saved: Variant = JSON.parse_string(Map.dict_to_text(editor.map_for_save()))
	var tracks: Array = saved.gimmick_scripts.values()[0].tracks
	_check(tracks.size() == 3 and tracks[1].get("cutscene_placement") == "under_hud"
		and tracks[2].get("cutscene_world_cell") == [32.0, 20.0], "書き出した台本に表示先とマスが残る")
	editor.queue_free()
	for i in 4:
		await process_frame
	return tracks


# 表示位置を指定する欄が見えるようにスクロールして画面を記録する。
func _capture_author(field: Control) -> void:
	var folder := OS.get_environment("VAHREN_CUTSCENE_PLACEMENT_CAPTURE")
	if DisplayServer.get_name() == "headless" or folder.is_empty():
		return
	await process_frame
	var parent := field.get_parent()
	while parent != null and not parent is ScrollContainer:
		parent = parent.get_parent()
	if parent is ScrollContainer:
		parent.ensure_control_visible(field)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image != null and DirAccess.make_dir_recursive_absolute(folder) == OK
		and image.save_png(folder.path_join("battle-cutscene-placement.png")) == OK, "表示先の画面写真を保存")


# 合計を数えて失敗した項目を表示する。
func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + message)
	return ok
