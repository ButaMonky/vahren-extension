# 追尾弾を戦略エディターで作り、保存後の技が通常戦闘で飛んで命中するまでを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")

const SEED := 41902

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


# 道具の操作と保存、戦略側の割り当てを確認する。
func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	if not _check(_press(editor, "技を作る…"), "戦略エディターから技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(dialog != null and _press(dialog, "追尾弾を追加"), "追尾弾を追加する"):
		_finish()
		return
	var skills: Dictionary = editor.doc.data.battle_skills
	var id: String = skills.keys().back()
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	var speed := dialog.find_child("SkillShotSpeed", true, false) as SpinBox
	var distance := dialog.find_child("SkillShotDistance", true, false) as SpinBox
	var seek := dialog.find_child("SkillPreviewTime", true, false) as Slider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(title != null and reach != null and speed != null and distance != null
			and seek != null and preview != null, "名前・射程・弾の速さ・飛距離と下見の操作欄がある"):
		_finish()
		return
	title.text = "水門の追尾弾"
	title.text_changed.emit(title.text)
	reach.value = 8.0
	speed.value = 6.0
	distance.value = 15.0
	seek.value = 0.5
	var midway := is_equal_approx(float(preview.get("time")), 0.5)
	seek.value = 0.0
	_check(midway and is_zero_approx(float(preview.get("time"))), "下見の再生位置を進めて元に戻せる")
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].get("battle_skill") == id
		and not editor.doc.data.persons[1].has("battle_skill"), "選んだ人材だけに割り当てる")

	var file := "user://homing-skill-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	var roundtrip := editor.doc.save(file) == OK and reopened.open(file) == OK
	DirAccess.remove_absolute(file)
	if not _check(roundtrip, "シナリオを保存して開き直す"):
		_finish()
		return
	var skill: Dictionary = reopened.data.battle_skills.get(id, {})
	_check(skill.get("kind") == "homing_shot" and skill.get("name") == "水門の追尾弾"
		and skill.get("reach") == 8.0 and skill.get("speed") == 6.0 and skill.get("distance") == 15.0,
		"開き直しても技の種類・名前・数値が残る")
	var core = Strategy.make_core(reopened.data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(SEED)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	var assigned: Dictionary = stage.squads[0].get("leader_skill", {})
	if _check(assigned == skill and not stage.squads[1].has("leader_skill"),
			"戦略から出撃する本人に技が渡る"):
		await _check_battle(assigned)
	await _close_trial()
	_finish()


# 通常の戦闘シーンで、飛行・画面表示・命中の順に確かめる。
func _check_battle(assigned: Dictionary) -> void:
	var trial: Dictionary = Loader.load_json("res://data/stage_motion.json")
	trial["_seed"] = SEED
	trial.squads[0]["leader_skill"] = assigned
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": trial}
	var entered := change_scene_to_file("res://scenes/main.tscn") == OK
	if not _check(entered, "出撃先が通常の戦闘シーン"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if not _check(sim.native.has_method("get_homing_shots"), "戦闘の計算が飛行中の弾を返せる"):
		return
	var target: int = sim.squad_leader[1]
	var leader_type: int = sim.utype[sim.squad_leader[0]]
	var leader: Dictionary = sim.types[leader_type]
	_check(leader.get("homing_shot") == {"speed": 6.0, "distance": 15.0}
		and leader.get("range") == 8.0 and not leader.has("fixed_strike"),
		"本人の攻撃が、保存した速度・飛距離・射程の追尾弾になる")
	var health: float = sim.hp[target]
	var positions := PackedVector2Array()
	for i in 240:
		sim.step()
		positions = sim.native.get_homing_shots()
		if not positions.is_empty():
			break
	if not _check(not positions.is_empty() and is_equal_approx(sim.hp[target], health),
			"弾が飛び始めた時点では相手にダメージがない"):
		return
	# 停止中の通常シーンも表示は更新する。
	await process_frame
	await process_frame
	var layer: Node2D = game.view._homing_layer
	_check(layer != null and layer.is_visible_in_tree() and layer.get("positions") == positions,
		"通常戦闘の表示に飛行中の弾が渡る")
	var origin := positions[0]
	sim.step()
	positions = sim.native.get_homing_shots()
	_check(not positions.is_empty() and not positions[0].is_equal_approx(origin)
		and is_equal_approx(sim.hp[target], health), "次の刻みに弾が進み、接触まではダメージがない")
	for i in 240:
		sim.step()
		if sim.hp[target] < health:
			break
	_check(sim.hp[target] < health, "飛んだ弾が相手に届くと体力が減る")


# 戦闘のループ音を止め、音声スレッドが再生を手放してから試験を終了する。
func _close_trial() -> void:
	if current_scene != null:
		current_scene.set_process(false)
		for player: AudioStreamPlayer in current_scene.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
		await create_timer(0.2).timeout
		current_scene.queue_free()
	await process_frame


# 制作画面のボタンを通常の信号で操作する。
func _press(parent: Node, title: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title:
			node.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


# 独立した確認項目を数え、後続の確認ができるかを返す。
func _check(result: bool, label: String) -> bool:
	if result:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return result


# ほかの戦闘試験と同じ形式で結果を出す。
func _finish() -> void:
	print("追尾弾の制作から出撃まで　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
