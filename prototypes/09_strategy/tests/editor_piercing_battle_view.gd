# 戦略で作った貫通弾を通常戦闘の画面に渡し、計算と弾の表示を確かめる。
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
	stage.squads[0].leader_skill = Skill.piercing_shot("水路を渡る光")
	stage.squads[0].leader_skill.merge({"reach": 8.5, "speed": 8.0, "distance": 9.0, "max_hits": 1}, true)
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
	var layer: Node2D = game.view._piercing_layer
	if _check(layer != null and sim.native.has_method("get_piercing_shots"), "貫通弾の計算と表示を通常戦闘で使う"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		sim.want_events = true
		await _play(game, layer)
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
	_finish()


# 弾の位置と向き、命中と後片付けを、戦闘と同じ進め方で確かめる。
func _play(game: Node, layer: Node2D) -> void:
	var sim = game.sim
	var caster: int = sim.squad_leader[0]
	var victim: int = sim.squad_leader[1]
	var def: Dictionary = sim.types[sim.utype[caster]]
	_check(def.get("piercing_shot") == {"speed": 8.0, "distance": 9.0, "max_hits": 1},
		"画面で作った弾の速さ・飛距離・上限が戦闘へ渡る")
	var start := PackedFloat32Array()
	for i in 150:
		_step(game)
		start = sim.native.get_piercing_shots()
		if not start.is_empty():
			break
	if not _check(start.size() == 4, "発射した一本の座標と方向を受け取る"):
		return
	var direction := Vector2(start[2], start[3])
	for i in 6:
		_step(game)
	layer.refresh()
	var advanced: PackedFloat32Array = sim.native.get_piercing_shots()
	var projected: Vector2 = Vector2(start[0], start[1]) + direction * (8.0 * 6.0 / sim.rate())
	_check(advanced.size() == 4 and projected.distance_to(Vector2(advanced[0], advanced[1])) < 0.005
		and layer.get("bolts") == advanced, "弾が直進し戦闘画面の位置にも反映される")
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := OS.get_environment("VAHREN_PIERCING_CAPTURE")
	if not shot.is_empty() and root.get_texture().get_image().save_png(shot) != OK:
		_check(false, "戦闘画面を保存する")
	var hit := false
	for i in 100:
		_step(game)
		for event: Dictionary in sim.events:
			if event.type == "hit" and event.from == caster and event.to == victim:
				hit = true
				break
		if hit:
			break
	layer.refresh()
	_check(hit and sim.native.get_piercing_shots().is_empty() and layer.get("bolts").is_empty(),
		"通常戦闘で当たった後、上限に達した弾の表示も消える")


func _step(game: Node) -> void:
	game.sim.step()
	game.view.on_step()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("貫通弾の戦闘画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
