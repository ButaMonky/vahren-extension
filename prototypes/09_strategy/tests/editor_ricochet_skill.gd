# 跳ね返る弾を制作・書き出し、通常戦闘で同じ技が動くことを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技の制作画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "跳ね返る弾を追加"), "独立した跳ね返る弾を作る"):
		_finish()
		return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var count := dialog.find_child("SkillRicochetBounces", true, false) as SpinBox
	var length := dialog.find_child("SkillShotDistance", true, false) as SpinBox
	var timeline := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(count != null and length != null and timeline != null and preview != null,
			"回数と総飛距離を編集できる"):
		_finish()
		return
	_check(count.value == 2 and count.min_value == 0 and count.max_value == 8 and count.step == 1,
		"跳ね返りの初期値と設定範囲が正しい")
	count.value = 0
	var no_bounce: PackedVector2Array = preview.call("ricochet_route")
	count.value = 2
	var two_bounces: PackedVector2Array = preview.call("ricochet_route")
	_check(no_bounce.size() == 2 and two_bounces.size() == 4
		and is_equal_approx(no_bounce[1].x, 8.0)
		and is_equal_approx(two_bounces[2].y, 0.0), "設定回数に応じて地図の右端・上端で反射する")
	timeline.value = 1.0
	var ahead: Vector2 = preview.call("ricochet_position")
	timeline.value = 0.2
	var back: Vector2 = preview.call("ricochet_position")
	timeline.value = 1.0
	_check(not ahead.is_equal_approx(back) and ahead.is_equal_approx(preview.call("ricochet_position")),
		"再生位置を戻した後も同じ時点の軌道を示す")
	length.value = 3
	var shorter: PackedVector2Array = preview.call("ricochet_route")
	_check(shorter.size() == 2 and is_equal_approx(shorter[0].distance_to(shorter[1]), 3.0),
		"総飛距離が地図端より短いと手前で止まる")
	length.value = 18.0
	timeline.value = 1.0
	var invalid := skill.duplicate()
	invalid.max_bounces = 1.5
	_check(not Skill.valid(invalid), "端数の跳ね返り回数を受け付けない")
	if not _check(_press(dialog, "選んだ人材に割り当てる"), "人材に技を割り当てる"):
		_finish()
		return
	var capture := OS.get_environment("VAHREN_RICOCHET_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "制作画面を書き出す")
	var path := "user://ricochet-skill-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	if not _check(loaded and int(saved.data.battle_skills[id].max_bounces) == 2
			and saved.data.persons[0].battle_skill == id, "保存・再読込で回数と割り当てが残る"):
		_finish()
		return
	editor.queue_free()
	await process_frame
	await _battle(saved.data.battle_skills[id])
	_finish()


# 保存した技が通常戦闘の兵種・計算・描画に届くところを観察する。
func _battle(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = randi() & 0x7fffffff
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常戦闘を開く"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if _check(sim.native.has_method("get_ricochet_shots") and game.view._ricochet_layer != null,
			"通常戦闘の計算と描画が機能に対応する"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		var bolts := PackedFloat32Array()
		for step in 240:
			sim.step()
			game.view.on_step()
			bolts = sim.native.get_ricochet_shots()
			if not bolts.is_empty():
				break
		game.view._ricochet_layer.refresh()
		_check(bolts.size() >= 4 and game.view._ricochet_layer.bolts == bolts,
			"発射した弾の座標と向きを描画へ渡す")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _press(parent: Node, label: String) -> bool:
	if parent == null:
		return false
	for button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("跳ね返る弾の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
