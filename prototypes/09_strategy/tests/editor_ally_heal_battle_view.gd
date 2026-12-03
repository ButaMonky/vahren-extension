# 制作した回復技を通常戦闘に渡し、回復した値と表示を確かめる。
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
	stage.squads[0].leader_skill = Skill.ally_heal("水路の手当て")
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	stage.squads.append({"team": 0, "leader": "soldier", "x": 8.5, "y": 13.5,
		"facing": [1, 0], "troops": [], "hold": true})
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
	var layer := game.view.get("_heal_layer") as Node2D
	if _check(layer != null and game.sim.native.has_method("get_heal_events"), "制作した技の回復と表示を使う"):
		await _play(game, layer)
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
	_finish()


# 1刻みだけ発生する地面の効果で、味方を傷つけてから回復を見る。
func _play(game: Node, layer: Node2D) -> void:
	var sim = game.sim
	var caster: int = sim.squad_leader[0]
	var ally: int = sim.squad_leader[2]
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var hp_before: float = sim.hp[ally]
	sim.want_events = true
	_check(sim.types[sim.utype[caster]].get("ally_heal") == {"amount": 25.0},
		"制作した技の回復量を戦闘へ渡す")
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[ally], "radius": 0.4, "t0": 1, "t1": 2, "dps": 360.0})
	var restored := PackedFloat32Array()
	var lowest := hp_before
	var healer_attacked := false
	for tick in 180:
		sim.step()
		game.view.on_step()
		lowest = minf(lowest, sim.hp[ally])
		for event: Dictionary in sim.events:
			if event.type == "hit" and event.from == caster:
				healer_attacked = true
		restored = sim.native.get_heal_events()
		if not restored.is_empty():
			break
	if not _check(restored.size() == 3, "味方の回復を受け取る"):
		return
	_check(int(restored[0]) == caster and int(restored[1]) == ally and lowest < hp_before
		and is_equal_approx(restored[2], hp_before - lowest) and is_equal_approx(sim.hp[ally], hp_before)
		and not healer_attacked, "足りない分だけ味方を回復し、回復役は敵を攻撃しない")
	var shown: Dictionary = layer.get("flashes")
	_check(shown.has(ally) and is_equal_approx(shown[ally].amount, restored[2]), "実際に回復した値を戦闘画面に表示する")
	await process_frame
	await RenderingServer.frame_post_draw
	var capture := OS.get_environment("VAHREN_HEAL_CAPTURE")
	if not capture.is_empty() and root.get_texture().get_image().save_png(capture) != OK:
		_check(false, "画面写真を保存する")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("回復技の戦闘画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
