# 連鎖弾を作り、下見・保存と、通常の戦闘で弾が別の敵へ飛ぶところを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "連鎖弾を追加"), "連鎖弾を独立した技として追加する"):
		_finish()
		return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	var speed := dialog.find_child("SkillShotSpeed", true, false) as SpinBox
	var distance := dialog.find_child("SkillShotDistance", true, false) as SpinBox
	var radius := dialog.find_child("SkillChainHopRange", true, false) as SpinBox
	var hops := dialog.find_child("SkillChainMaxHops", true, false) as SpinBox
	var on_hit := dialog.find_child("SkillOnHitEffect", true, false) as OptionButton
	var timeline := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(reach != null and speed != null and distance != null and radius != null and hops != null
			and on_hit != null and timeline != null and preview != null, "連鎖の設定・命中時の状態・再生位置がある"):
		_finish()
		return
	_check(skill.kind == "chain_shot" and reach.value == 7 and speed.value == 8 and distance.value == 13
		and radius.value == 4 and hops.value == 2 and hops.step == 1 and hops.min_value == 0 and hops.max_value == 8,
		"既定値は7・8・13・4・2で、追加の連鎖回数は0～8の整数")
	var usual: PackedVector2Array = preview.call("chain_route")
	hops.value = 0
	var first_only: PackedVector2Array = preview.call("chain_route")
	hops.value = 8
	var all: PackedVector2Array = preview.call("chain_route")
	_check(usual.size() == 4 and first_only.size() == 2 and all.size() == 10, "最初の命中の後の連鎖だけを回数に数える")
	hops.value = 2
	radius.value = 3.0
	_check(preview.call("chain_route").size() == 2, "次の標的が連鎖範囲の外なら飛ばない")
	radius.value = 4.0
	distance.value = 4.25
	var per_leg: PackedVector2Array = preview.call("chain_route")
	_check(per_leg == usual and is_equal_approx(per_leg[0].distance_to(per_leg[1]), 4.0),
		"飛距離を一つの区間ごとに使い、短くしても合計だけで打ち切らない")
	timeline.value = 0.2
	var early: Dictionary = preview.call("chain_sample")
	timeline.value = 1.0
	var late: Dictionary = preview.call("chain_sample")
	timeline.value = 0.2
	_check(early.hits == 0 and late.hits == 2 and early.point != late.point
		and preview.call("chain_sample") == early, "時間を戻せば命中の印と弾の位置も同じ時点へ戻る")
	distance.value = 2.0
	_check(radius.max_value == 2 and radius.value == 2 and skill.hop_range == 2
		and preview.call("chain_route").size() == 1, "飛距離より大きな連鎖範囲を残さず、最初の標的にも届かない")
	distance.value = 6.5
	radius.value = 3.85
	speed.value = 8.4
	var field := dialog.find_child("SkillName", true, false) as LineEdit
	field.text = "星の連鎖"
	field.text_changed.emit(field.text)
	_check(_pick(on_hit, "poison"), "命中する相手への毒を選べる")
	_check(_press(dialog, "選んだ人材に割り当てる"), "人材に連鎖弾を割り当てる")
	var invalid := skill.duplicate()
	invalid.max_hops = 2.5
	_check(not Skill.valid(invalid), "整数以外の連鎖回数は保存できない")
	invalid.max_hops = 2
	invalid.hop_range = 7.0
	_check(not Skill.valid(invalid), "区間の飛距離より大きい連鎖範囲は保存できない")
	timeline.value = 0.72
	var capture := OS.get_environment("VAHREN_CHAIN_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "連鎖弾を制作する画面を写す")
	var path := "user://chain-skill-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	if not _check(loaded and saved.data.persons[0].battle_skill == id, "シナリオの保存と再読込で技の割り当てが戻る"):
		_finish()
		return
	var reopened: Dictionary = saved.data.battle_skills[id]
	_check(reopened.name == "星の連鎖" and reopened.distance == 6.5 and reopened.hop_range == 3.85
		and reopened.speed == 8.4 and reopened.max_hops == 2 and reopened.on_hit_effect == "poison",
		"再読込後も連鎖の条件と命中時の状態を保つ")
	editor.queue_free()
	await process_frame
	if "--author-only" not in OS.get_cmdline_user_args():
		await _battle(reopened)
	_finish()


# 保存と再読込を通った技を、通常の戦闘で発射させて下見とは別に確かめる。
func _battle(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = randi() & 0x7fffffff
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var next: Dictionary = stage.squads[1].duplicate(true)
	next.x = 15.5
	stage.squads.append(next)
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘画面を開く"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if _check(sim.native.has_method("get_chain_shots") and game.view._chain_layer != null,
			"連鎖弾の計算機能と通常戦闘の描画を読み込む"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		var first := PackedFloat32Array()
		var chained := PackedFloat32Array()
		for step in 320:
			sim.step()
			game.view.on_step()
			var shots: PackedFloat32Array = sim.native.get_chain_shots()
			for i in range(0, shots.size(), 6):
				if int(shots[i]) != 0:
					continue
				if int(shots[i + 4]) == 0 and first.is_empty():
					first = shots.slice(i, i + 6)
				elif int(shots[i + 4]) == 1:
					chained = shots
					break
			if not chained.is_empty():
				break
		game.view._chain_layer.refresh()
		_check(not first.is_empty() and int(first[1]) == 1 and chained.size() >= 6,
			"通常の戦闘で最初の敵に当たってから別の敵へ連鎖する")
		_check(chained.size() >= 6 and int(chained[1]) == 2 and chained[5] > 0.0
			and game.view._chain_layer.shots == chained, "別の敵と飛行中の座標・残りの飛距離を描画にも渡す")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _pick(menu: OptionButton, value: String) -> bool:
	for i in menu.item_count:
		if menu.get_item_metadata(i) == value:
			menu.select(i)
			menu.item_selected.emit(i)
			return true
	return false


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
	print("連鎖弾の制作，成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
