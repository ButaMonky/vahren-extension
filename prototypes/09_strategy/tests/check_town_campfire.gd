extends "res://tests/check_motion_battle.gd"

const Clips := preload("res://scripts/map_anim_clip.gd")


func _run() -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": Data.load_json("res://data/stage_motion.json")}
	bridge.battle_request.stage.map = "maps/town_workshop_bridge.json"
	bridge.battle_request.stage._seed = 41902
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var objects: Array = battle.sim.map.objects
	var fire := _find(objects, "campfire")
	var flag := _find(objects, "flag_blue")
	_check(not fire.is_empty() and not flag.is_empty(), "同じ街に旗とたき火がある")
	var flame := Clips.get_clip("campfire_loop")
	_check(flame.get("frames", []).size() == 6 and flame.foot == Vector2(18, 26),
		"横一列のシートを6コマとして読み、元の足元を保つ")
	_check(flame.images[0].get_data() != flame.images[1].get_data()
		and flame.images[0].get_pixel(0, 0).a == 0.0, "炎の絵はコマごとに変わり、周りは透明")
	var view: Node = battle.view
	_check(view.batch_has_all_objects(), "旗とたき火を通常戦闘の描画に登録する")
	if not fire.is_empty() and not flag.is_empty():
		var at0: String = view.ob_key(fire)
		var flag0: String = view.ob_key(flag)
		view.anim_time += 0.22
		var at1: String = view.ob_key(fire)
		var flag1: String = view.ob_key(flag)
		view.anim_time += 0.38
		_check(at0.begins_with("@anim/campfire_loop/") and at0 != at1 and at0 == view.ob_key(fire),
			"炎は0.6秒で繰り返す")
		_check(flag0.begins_with("@anim/flag_blue_wave/") and flag0 != flag1, "旗の動きも進む")
	bridge.battle_request.clear()
	battle.queue_free()
	await process_frame
	print("見本の街の旗とたき火　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _find(objects: Array, id: String) -> Dictionary:
	for obj: Dictionary in objects:
		if obj.id == id:
			return obj
	return {}
