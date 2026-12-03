# 通常戦闘で連続範囲技を使い、発動の間も円が固定されることを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 41902
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = Skill.area_burst("水路の連続波")
	stage.squads[0].leader_skill.merge(
		{"reach": 8.5, "windup": 0.2, "pulse_count": 3, "pulse_interval": 0.4}, true)
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常戦闘を開く"):
		bridge.battle_request.clear()
		_finish()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	var field = game.view._area_burst_layer
	if _check(sim.area_pulses_enabled and field != null, "作者の技で連続範囲技の表示を用意する"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		await _play(game, field)
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
	_finish()


# 戦闘の各刻みを同じ描画経路に通し、初回から三回目の間と終了後を比べる。
func _play(game: Node, field) -> void:
	var sim = game.sim
	var cast_started := -1
	var field_fixed := true
	var center_radius := PackedFloat32Array()
	var hits := PackedInt32Array()
	var hit_displayed := true
	for step_index in 150:
		sim.step()
		game.view.on_step()
		field.refresh()
		var tick: int = sim.tick
		if not field.marks.is_empty():
			var current: PackedFloat32Array = field.marks.slice(1, 4)
			if cast_started < 0:
				cast_started = tick
				center_radius = current
			field_fixed = field_fixed and current == center_radius
		var impacts: PackedFloat32Array = sim.native.get_area_impacts()
		if not impacts.is_empty():
			hits.append(tick - cast_started)
			hit_displayed = hit_displayed and not field._flashes.is_empty()
		if hits.size() == 3:
			break
	_check(hits == PackedInt32Array([6, 18, 30]), "通常戦闘で初回と残り二回が指定した刻みに発動する")
	_check(field_fixed and not center_radius.is_empty(), "待っている間も地面に表示する円の位置と半径が同じ")
	_check(hit_displayed and not field._flashes.is_empty(), "各発動で円が光り、最後の発動も見える")
	await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("VAHREN_PULSE_CAPTURE")
	if not path.is_empty():
		if root.get_texture().get_image().save_png(path) != OK:
			print("NG: 戦闘の画面写真を保存する")
			failed += 1
	_check(field.marks.is_empty(), "最終発動で待機中の円が消える")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		print("NG: " + label)
		failed += 1
	return ok


func _finish() -> void:
	print("連続範囲技の戦闘画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
