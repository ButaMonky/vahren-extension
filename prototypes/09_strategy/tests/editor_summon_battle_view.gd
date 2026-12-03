# 通常の戦闘画面で、途中から加わる召喚兵の表示と選択を確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 41902
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = {
		"name": "水路の助っ人", "kind": "summon_wave", "unit": "workshop_spearman",
		"count": 2, "alive_cap": 2, "windup": 0.2, "reach": 8.5
	}
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		bridge.battle_request.clear()
		_check(false, "通常戦闘の画面を開く")
		_finish()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if not sim.native.has_method("get_summon_sources"):
		_check(false, "召喚ができる戦闘ライブラリを読み込む")
		await _close_trial(game)
		_finish()
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	for frame in 5:
		await process_frame
	var before: int = sim.n
	var squad_count: int = sim.squad_n
	var original_dots: int = RenderingServer.multimesh_get_visible_instances(game.minimap._dots_mm.get_rid())
	for tick in 240:
		sim.step()
		if sim.n > before:
			break
	if not _check(sim.n == before + 2 and sim.squad_n == squad_count + 1, "通常戦闘で二人が別の部隊として加わる"):
		await _close_trial(game)
		_finish()
		return
	var sources: PackedInt32Array = sim.native.get_summon_sources()
	_check(sources[before] == sim.squad_leader[0] and sources[before + 1] == sources[before],
		"二人とも同じ術者から加わった")
	for frame in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var dots: MultiMesh = game.minimap._dots_mm
	var visible_dots := RenderingServer.multimesh_get_visible_instances(dots.get_rid())
	_check(dots.instance_count == sim.n and visible_dots == original_dots + 2,
		"ミニマップに二人分の印が出る（%d → %d）" % [original_dots, visible_dots])
	var rig: RefCounted = game.view._rig_view
	_check(rig._units.has(before) and rig._units.has(before + 1) and not rig.atlas_kinds.is_empty(),
		"途中から加わった槍兵にも骨の画像がそろう")
	game._select_all()
	_check(game.view.selected.has(squad_count) and sim.squad_members[squad_count] == PackedInt32Array([before, before + 1]),
		"選択と部隊員一覧で追加した二人を使える")
	var capture := OS.get_environment("VAHREN_SUMMON_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	await _close_trial(game)
	_finish()


func _close_trial(game: Node) -> void:
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await create_timer(0.05).timeout


func _check(result: bool, label: String) -> bool:
	if result:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return result


func _finish() -> void:
	print("召喚の戦闘画面：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
