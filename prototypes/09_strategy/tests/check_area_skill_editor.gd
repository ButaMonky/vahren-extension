# 範囲技を作って保存し、普段の戦闘画面で溜めと複数の命中を確認する。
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


# 制作画面から技を作り、開き直したシナリオを出撃データにする。
func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	if not _check(_press(editor, "技を作る…"), "戦略エディターから技の制作画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(dialog != null and _press(dialog, "範囲技を追加"), "範囲技を追加する"):
		_finish()
		return
	var id: String = editor.doc.data.battle_skills.keys().back()
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	var radius := dialog.find_child("SkillRadius", true, false) as SpinBox
	var windup := dialog.find_child("SkillWindup", true, false) as SpinBox
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(title != null and reach != null and radius != null and windup != null
			and seek != null and preview != null, "射程・半径・溜め時間と下見のつまみがある"):
		_finish()
		return
	title.text = "水路の光輪"
	title.text_changed.emit(title.text)
	reach.value = 8.5
	radius.value = 2.25
	windup.value = 0.5
	seek.value = 0.25
	var winding: bool = not preview.get("active")
	seek.value = 0.5
	var striking: bool = preview.get("active")
	seek.value = 0.0
	_check(winding and striking and not preview.get("active") and float(preview.get("time")) == 0.0,
		"再生位置を送り、溜めから判定へ進めて巻き戻す")
	for seconds: float in [8.10, 8.30]:
		windup.value = seconds
		seek.value = seconds - 0.01
		var before_impact: bool = not preview.get("active")
		seek.value = seconds
		var on_impact: bool = preview.get("active")
		seek.value = seconds + 0.04
		var control_matches: bool = before_impact and on_impact and not preview.get("active") \
			and is_equal_approx(seek.max_value, seconds + 0.25)
		# 保存から読んだ値に、表示される桁よりずっと小さい丸め誤差がある場合も確かめる。
		var saved: Dictionary = preview.get("skill")
		saved.windup = seconds + 0.000000001
		seek.value = seconds
		_check(control_matches and preview.get("active") and is_equal_approx(
			float(dialog.call("_preview_duration", saved)), seconds + 0.25),
			"%.2f 秒の境目で、判定と下見の終了時刻が同じ刻みになる" % seconds)
	windup.value = 0.5
	seek.value = 0.0
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].get("battle_skill") == id
		and not editor.doc.data.persons[1].has("battle_skill"), "選んだ人材だけに割り当てる")

	var file := "user://area-skill-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	var roundtrip := editor.doc.save(file) == OK and reopened.open(file) == OK
	DirAccess.remove_absolute(file)
	if not _check(roundtrip, "範囲技をシナリオに保存して開き直す"):
		_finish()
		return
	var skill: Dictionary = reopened.data.battle_skills.get(id, {})
	_check(skill == {"name": "水路の光輪", "kind": "area_burst", "reach": 8.5, "radius": 2.25, "windup": 0.5},
		"再読込後も範囲技の数値を保つ")
	var core = Strategy.make_core(reopened.data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(SEED)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	var assigned: Dictionary = stage.squads[0].get("leader_skill", {})
	if _check(assigned == skill and not stage.squads[1].has("leader_skill"),
			"戦略から出撃する本人の戦闘設定へ技を渡す"):
		await _check_battle(assigned)
	await _close_trial()
	_finish()


# 通常の戦闘シーンで、溜め中の円と内外の命中を同じ試戦で確かめる。
func _check_battle(assigned: Dictionary) -> void:
	var trial: Dictionary = Loader.load_json("res://data/stage_motion.json")
	trial._seed = SEED
	trial.squads[0].leader_skill = assigned
	trial.squads[1].leader = "archer"
	trial.squads[1].hold = true
	for point: Vector2 in [Vector2(13.5, 14.5), Vector2(17.5, 16.5)]:
		var defender: Dictionary = trial.squads[1].duplicate()
		defender.x = point.x
		defender.y = point.y
		trial.squads.append(defender)
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": trial}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘シーンに出撃する"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if not _check(sim.native.has_method("get_area_bursts"), "通常戦闘が範囲技の溜めを返す"):
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var caster: int = sim.squad_leader[0]
	var first: int = sim.squad_leader[1]
	var second: int = sim.squad_leader[2]
	var outside: int = sim.squad_leader[3]
	var area: Dictionary = sim.types[sim.utype[caster]]
	_check(area.get("area_burst") == {"radius": 2.25, "windup": 0.5}
		and area.get("range") == 8.5 and not area.has("fixed_strike"), "実戦が保存した半径・溜め・射程を技に使う")
	var before: PackedFloat32Array = sim.hp.duplicate()
	var marks := PackedFloat32Array()
	for i in 240:
		sim.step()
		marks = sim.native.get_area_bursts()
		if not marks.is_empty():
			break
	if not _check(marks.size() == 5 and int(marks[0]) == caster and is_equal_approx(marks[3], 2.25)
			and _unchanged(sim, [first, second, outside], before), "発動位置を決めた時点では敵の体力を減らさない"):
		return
	await process_frame
	await process_frame
	var layer: Node2D = game.view._area_burst_layer
	_check(layer != null and layer.is_visible_in_tree() and layer.get("marks") == marks,
		"通常戦闘で溜め中の円を表示する")
	var center := Vector2(marks[1], marks[2])
	var warm_ticks := ceili(float(assigned.windup) * float(sim.rules.tick_rate))
	var stayed := true
	for i in range(1, warm_ticks):
		sim.step()
		marks = sim.native.get_area_bursts()
		stayed = stayed and marks.size() == 5 and Vector2(marks[1], marks[2]).is_equal_approx(center)
		stayed = stayed and _unchanged(sim, [first, second, outside], before)
	_check(stayed, "同じ円の位置を保ち、指定した溜めの間は無傷")
	sim.step()
	_check(sim.hp[first] < before[first] and sim.hp[second] < before[second]
		and is_equal_approx(sim.hp[outside], before[outside]), "発動時に円内の敵二人へ当たり、外には当たらない")
	_check(sim.native.get_area_bursts().is_empty(), "発動後に溜めの円が消える")


# 指定した対象の体力を比較する。
func _unchanged(sim, units: Array[int], before: PackedFloat32Array) -> bool:
	for id: int in units:
		if not is_equal_approx(sim.hp[id], before[id]):
			return false
	return true


# 戦闘の音を手放してから試験を終了する。
func _close_trial() -> void:
	if current_scene != null:
		current_scene.set_process(false)
		for player: AudioStreamPlayer in current_scene.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
		await create_timer(0.2).timeout
		current_scene.queue_free()
	await process_frame


func _press(parent: Node, title: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title:
			node.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(result: bool, label: String) -> bool:
	if result:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return result


func _finish() -> void:
	print("範囲技の制作から出撃まで　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
