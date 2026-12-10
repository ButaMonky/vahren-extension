# 通常戦闘の表示位置にマウスを置き、地面の逆算・命令・実際の通行を別々に確かめる。
extends SceneTree

const MapData := preload("res://scripts/battle_map.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const DEST := Vector2(20.5, 23.5)
const EPSILON := 0.002
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for shape: String in ["cliff", "slope", "front"]:
		var small := shape == "front"
		var dims := Vector2i(12, 10) if small else Vector2i(48, 48)
		var map_name := "user://terrain-pick-%s-%d.json" % [shape, Time.get_ticks_usec()]
		var field := MapData.blank_dict(dims.x, dims.y)
		for y in dims.y:
			if small:
				field.height[y] = "1c".repeat(6) + "04".repeat(6)
			else:
				field.height[y] = "04".repeat(19) + ("1c" if shape == "cliff" else "06").repeat(29)
		if shape == "slope":
			var raised: Array = []
			for y in range(28, 31):
				for x in range(25, 28):
					raised.append([x, y, 48, ""])
			field.gimmicks = ["rise"]
			field.gimmick_scripts = {"rise": {"name": "尾根がせり上がる", "start": {"type": "time", "t": 7.0},
				"tracks": [{"type": "terrain", "t0": 0.0, "duration": 0.1, "cells": raised}]}}
		if not _check(Document._write_document(ProjectSettings.globalize_path(map_name), field) == OK, "投影用地形を作る " + shape):
			continue
		var game := await _battle(map_name, small)
		if _check(game.sim.map.width == dims.x and game.sim.map.height == dims.y, "通常戦闘で地図を開く " + shape):
			if shape == "cliff": _cliff(game)
			elif shape == "slope": await _slope(game)
			else: _front(game)
		for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
		game.queue_free()
		await process_frame
		root.get_node("Bridge").battle_request.clear()
		DirAccess.remove_absolute(map_name)
	print("戦場の地表面と移動命令　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _battle(path: String, small: bool) -> Node:
	var stage := {"name": "段丘での指揮", "id": "terrain_pick", "map": path, "_seed": 9017, "_attack_team": 0, "squads": []}
	var cells := [Vector2(2.5, 2.5), Vector2(9.5, 8.5), Vector2(3.5, 8.5)] if small else [
			Vector2(15.5, 23.5), Vector2(10.5, 25.5), Vector2(30.5, 32.5)]
	for index in cells.size():
		stage.squads.append({"team": int(index == 2), "leader": "soldier", "x": cells[index].x, "y": cells[index].y,
			"troops": [], "facing": [1, 0], "hold": true})
	root.get_node("Bridge").battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.paused = true
	await process_frame
	game.sim.set_auto(0, false)
	game.sim.set_auto(1, false)
	return game


# 実際のカメラとCanvasItemを通し、画面のクリックを戦場の座標へ戻す。
func _point_at(game: Node, world: Vector2) -> Vector2:
	game.camera.position = world + Vector2(12, -8)
	game.camera.force_update_scroll()
	var pixel: Vector2 = game.view.get_canvas_transform() * world
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = true
	mouse.position = pixel
	mouse.global_position = pixel
	var local := game.make_input_local(mouse) as InputEventMouseButton
	return game.to_global(local.position)


func _select(game: Node, index: int, add := false) -> void:
	var leader: int = game.sim.squad_leader[index]
	var click: Vector2 = game.view.foot_of(leader) - Vector2(0, 4)
	game._click_select(_point_at(game, click), add)


func _zoom(game: Node, index: int) -> void:
	game.zoom_i = index
	game._apply_zoom()
	game.camera.force_update_scroll()


func _surface(game: Node, at: Vector2, h: float, label: String) -> void:
	var world: Vector2 = game.view.world(at.x, at.y, h)
	var mouse := _point_at(game, world)
	var picked: Vector2 = game.view.command_ground_at(mouse)
	_check(mouse.distance_to(world) < EPSILON and picked.distance_to(at) < EPSILON,
			"%s 地表の表示位置から %s を得る（実測 %s）" % [label, at, picked])
	var before: int = game.sim.order_log.size()
	game._command(mouse)
	var issued: bool = game.sim.order_log.size() == before + 1
	if issued:
		var record: Array = game.sim.order_log.back()
		issued = record[1] == 0 and record[2] == "move" and Vector2(record[3]).distance_to(at) < EPSILON
	_check(issued, label + " 右クリック命令は表示したマスの小数位置を記録する")


func _cliff(game: Node) -> void:
	_select(game, 0)
	_check(game.view.selected == {0: true}, "チップをクリックして味方の第一部隊を選ぶ")
	var rear := Vector2(17.5, 20.5)
	_check(game.view.world(rear.x, rear.y, 4).distance_to(game.view.world(DEST.x, DEST.y, 28)) < EPSILON,
			"手前の高い地面と奥の低い地面の投影が重なる")
	for z in [0, 2]:
		_zoom(game, z)
		_surface(game, Vector2(14.25, 19.75), 4.0, "露出した崖下・倍率%d" % (z + 1))
		_surface(game, DEST, 28.0, "重なりの手前に見える崖上・倍率%d" % (z + 1))
	# 命令の座標を受け取れても、実戦の経路は24段の崖を越えない。
	for i in 120: game.sim.step()
	_check(game.sim.pos[game.sim.squad_leader[0]].x < 19.0, "歩兵は実際には崖を越えない")
	_select(game, 0)
	_select(game, 1, true)
	_check(game.view.selected == {0: true, 1: true}, "追加クリックで両部隊を選ぶ")
	var enemy: Vector2 = game.view.foot_of(game.sim.squad_leader[2]) - Vector2(0, 4)
	var count: int = game.sim.order_log.size()
	game._command(_point_at(game, enemy))
	var attacks: Array = game.sim.order_log.slice(count)
	_check(attacks.size() == 2 and attacks[0].slice(1) == [0, "attack", 2] and attacks[1].slice(1) == [1, "attack", 2],
			"敵チップは高さのある地面への移動より優先し、両部隊が攻撃する")
	game._command(_point_at(game, game.view.world(DEST.x, DEST.y, 28)))
	var commands: Array = game.sim.order_log.slice(count + attacks.size())
	var correct := commands.size() == 2
	if correct:
		var center: Vector2 = (game.sim.pos[game.sim.squad_leader[0]] + game.sim.pos[game.sim.squad_leader[1]]) * 0.5
		var toward := center.direction_to(DEST)
		var side := Vector2(-toward.y, toward.x) * 2.5
		correct = commands[0][2] == "move" and commands[1][2] == "move" \
			and Vector2(commands[0][3]).distance_to(DEST - side) < EPSILON and Vector2(commands[1][3]).distance_to(DEST + side) < EPSILON
	_check(correct, "両部隊は正しい崖上の指示点を中心に左右へ並ぶ")


func _slope(game: Node) -> void:
	_select(game, 0)
	for z in [0, 3]:
		_zoom(game, z)
		# x=19の共有角は両マスの平均5。左右のマスで三角形の中の高さを独立に求める。
		_surface(game, Vector2(18.75, 23.25), 4.75, "斜面の低い側・倍率%d" % (z + 1))
		_surface(game, Vector2(19.25, 23.75), 5.25, "斜面の高い側・倍率%d" % (z + 1))
	for i in 180: game.sim.step()
	_check(game.sim.pos[game.sim.squad_leader[0]].x >= 19.0, "歩兵は通行できる斜面の上側へ到達する")
	await _raised_during_play(game)


# 作品の地形変化を通常の戦闘更新で再生し、初期最高点6を越えた尾根の上を指す。
func _raised_during_play(game: Node) -> void:
	var target := Vector2(26.5, 29.5)
	_check(is_equal_approx(game.view.renderer.ground_at(target.x, target.y), 6.0), "地形変化の前、尾根は高さ6")
	game.paused = false
	game.speed_i = 0
	for i in 45: game._process(game.sim.dt)
	game.paused = true
	await process_frame
	await process_frame
	_check(game.sim.map.h_at(Vector2i(target)) == 54 and is_equal_approx(game.view.renderer.ground_at(target.x, target.y), 54.0),
			"戦闘が進むと仕掛けが尾根を54まで持ち上げ、描画地形に反映する")
	_surface(game, target, 54.0, "初期の最高点を越えた地形の更新後")


func _front(game: Node) -> void:
	_select(game, 0)
	_zoom(game, 1)
	_surface(game, Vector2(8.25, 4.75), 4.0, "小さい地図の崖下")
	var upper_edge := Vector2(6, 4.5)
	var face: Vector2 = game.view.world(upper_edge.x, upper_edge.y, 16.0)
	var hit: Vector2 = game.view.command_ground_at(_point_at(game, face))
	_check(Vector2i(hit.floor()) == Vector2i(5, 4) and hit.distance_to(upper_edge) < 0.01,
			"見えている正面の崖側面は所有する上段の辺を選ぶ（実測 %s）" % hit)


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
