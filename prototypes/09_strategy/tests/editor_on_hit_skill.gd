# 毒を付ける追尾弾を制作・保存し、普通の戦闘で実際に相手へ付くことを確認する。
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
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "追尾弾を追加"), "追尾弾を作る"):
		_finish()
		return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var picker := dialog.find_child("SkillOnHitEffect", true, false) as OptionButton
	if not _check(picker != null and picker.get_selected_metadata() == "" and not skill.has("on_hit_effect"),
			"従来と同じく初めは状態なし"):
		_finish()
		return
	_check(_select(picker, "chill") and skill.get("on_hit_effect") == "chill", "冷えを選べる")
	_check(_select(picker, "") and not skill.has("on_hit_effect"), "状態なしに戻すと追加の設定を消す")
	_check(_select(picker, "poison") and _press(dialog, "選んだ人材に割り当てる"), "人材の技に毒を付ける")
	var capture := OS.get_environment("VAHREN_STATUS_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		if dialog.get_texture().get_image().save_png(capture) != OK:
			_check(false, "画面写真を書き出す")
	_check(_press(dialog, "回復を追加") and dialog.find_child("SkillOnHitEffect", true, false) == null,
		"味方を回復する技には選択欄がない")
	var invalid := skill.duplicate()
	invalid.on_hit_effect = "unavailable"
	_check(not Skill.valid(invalid), "登録していない状態を選んだ値は受け付けない")
	invalid = Skill.ally_heal("回復")
	invalid.on_hit_effect = "poison"
	_check(not Skill.valid(invalid), "敵に当てない技へ状態を手で付けても受け付けない")
	var path := "user://skill-status-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	if not _check(loaded and saved.data.battle_skills[id].get("on_hit_effect") == "poison"
			and saved.data.persons[0].battle_skill == id, "保存して開き直しても状態と人材の割り当てを保つ"):
		_finish()
		return
	editor.queue_free()
	await process_frame
	await _battle(saved.data.battle_skills[id])
	_finish()


# 保存した技を渡し、命中前と後で実際の戦闘の状態を比べる。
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
	if _check(sim.native.has_method("set_unit_type_on_hit_effect"), "命中の状態を計算する機能を読み込む"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		sim.want_events = true
		var caster: int = sim.squad_leader[0]
		var target: int = sim.squad_leader[1]
		var poison: int = sim.effect_ids.find("poison")
		var applied := PackedInt32Array()
		var early := false
		var caused := false
		for step in 240:
			sim.step()
			game.view.on_step()
			for event: Dictionary in sim.events:
				if event.type == "hit" and event.from == caster and event.to == target:
					caused = true
			applied = sim.native.get_unit_effects(target)
			if not applied.is_empty():
				early = not caused
				break
		_check(caused and not early and applied.size() == 3 and applied[0] == poison
			and applied[1] == 1 and applied[2] > 0, "保存から開いた技が、敵に命中してから毒を1回付ける")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _select(picker: OptionButton, id: String) -> bool:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			picker.item_selected.emit(index)
			return true
	return false


func _press(parent: Node, title: String) -> bool:
	if parent == null:
		return false
	for button in parent.find_children("*", "Button", true, false):
		if button.text == title:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("攻撃に状態を付ける制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
