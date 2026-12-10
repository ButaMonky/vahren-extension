# 技の下見と通常戦闘のF8表を、保存した同じ技の発動コマで照合する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const MapData := preload("res://scripts/battle_map.gd")
const StartState := {"spear": &"get_fixed_strikes", "shot": &"get_projectile_volleys",
	"area": &"get_area_bursts", "ground": &"get_ground_fields"}
const Expected := {"spear": [7], "shot": [7, 10], "area": [7, 13], "ground": [0, 7, 13]}
const Origin := Vector2(4.5, 5.5)
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
	var spear := Skill.spear("一瞬の槍")
	spear.merge({"hit_start": 0.21, "hit_end": 0.22, "duration": 0.22}, true)
	var shot := Skill.homing_shot("二連の追尾弾")
	shot.merge({"reach": 3.0, "speed": 12.0, "distance": 5.0,
		"projectile_volley": {"windup": 0.0, "shot_count": 2, "shot_interval": 0.1, "recovery": 0.0}}, true)
	var area := Skill.area_burst("二重の波紋")
	area.merge({"windup": 0.21, "pulse_count": 2, "pulse_interval": 0.2}, true)
	var ground := Skill.ground_field("足元の火柱")
	ground.merge({"duration": 0.51, "interval": 0.21}, true)
	var skills := {"spear": spear, "shot": shot, "area": area, "ground": ground}
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.battle_skills = skills
	root.add_child(editor)
	var project := "user://skill-f8-%d.json" % OS.get_process_id()
	var map_path := "user://skill-f8-map-%d.json" % OS.get_process_id()
	var saved := Editor.Document.new()
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	file.store_string(MapData.dict_to_text(MapData.blank_dict(16, 16)))
	file.close()
	if _check(editor.doc.save(project) == OK and saved.open(project) == OK, "作品の技4つを保存して開き直す"):
		editor.doc.data = saved.data
		preload("res://tests/strategy_menu_test_input.gd").press_item(editor, "技を作る…")
		var dialog := editor.get_child(-1) as AcceptDialog
		if _check(dialog != null, "作品のメニューから技の編集画面を開く"):
			await _compare_all(dialog, saved.data.battle_skills, map_path)
	DirAccess.remove_absolute(project)
	DirAccess.remove_absolute(map_path)
	editor.queue_free()
	for player: AudioStreamPlayer in root.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.25).timeout
	print("技の下見と戦闘のF8表：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _compare_all(dialog: AcceptDialog, skills: Dictionary, map_path: String) -> void:
	var list := dialog.find_child("SkillList", true, false) as ItemList
	await process_frame
	for id: String in skills:
		var index := skills.keys().find(id)
		list.select(index)
		list.item_selected.emit(index)
		var preview = dialog.find_child("SkillPreview", true, false)
		var guide := dialog.find_child("SkillHitGuide", true, false) as CheckButton
		var next := dialog.find_child("SkillFrameNext", true, false) as Button
		guide.button_pressed = true
		var frames: Array[int] = []
		for tick in 17:
			if preview.active:
				frames.append(floori(preview.time * 30.0 + 0.0001))
			next.pressed.emit()
		_check(preview.show_hit_guide and frames == Expected[id], "%s の編集画面の判定コマ %s" % [id, frames])
		dialog.hide()
		await process_frame
		await _observe_battle(id, skills[id], map_path, frames)
		if id != skills.keys().back():
			dialog.show()
			await process_frame


# 同じ射程の位置に固定した標的を置く。戦闘は通常の画面と入力から動かす。
func _observe_battle(id: String, skill: Dictionary, map_path: String, frames: Array[int]) -> void:
	var base: Dictionary = Loader.load_json("res://data/units.json").soldier
	var caster := base.duplicate(true)
	caster.merge({"name": "検証役", "hp": 1000, "atk": 20, "speed": 0.0, "radius": 0.35, "cooldown": 2.0}, true)
	var dummy := base.duplicate(true)
	dummy.merge({"name": "標的", "hp": 1000, "atk": 0, "range": 0.0, "ranged": true, "speed": 0.0, "radius": 0.35}, true)
	var target_x := Origin.x + float(skill.reach)
	var stage := {"name": "判定コマの照合", "id": "check_skill_f8", "map": map_path, "_seed": 649, "_attack_team": 0,
		"unit_defs": {"check_caster": caster, "check_dummy": dummy}, "squads": [
			{"team": 0, "leader": "check_caster", "leader_name": "検証役", "leader_skill": skill,
				"x": Origin.x, "y": Origin.y, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "check_dummy", "leader_name": "標的",
				"x": target_x, "y": Origin.y, "facing": [-1, 0], "troops": []}]}
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	if not _check(game.get("sim") != null, "%s の試戦を開く" % id):
		bridge.battle_request.clear()
		game.queue_free()
		await process_frame
		return
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var event := InputEventKey.new()
	event.keycode = KEY_F8
	event.pressed = true
	root.push_input(event, true)
	var panel := game.find_child("BattleHitLog", true, false) as Control
	if _check(panel != null and panel.is_visible_in_tree(), "%s でF8表を開く" % id):
		var begin := -1
		var target_ok := true
		var changes := {}
		for step in 60:
			var previous: float = sim.hp[1]
			game._process(sim.dt)
			var damage: float = sim.hp[1] - previous
			if damage < 0.0:
				changes[sim.tick] = "%+.2f" % damage
			if begin < 0 and not sim.native.call(StartState[id]).is_empty():
				begin = sim.tick
			target_ok = target_ok and sim.pos[1].is_equal_approx(Vector2(target_x, Origin.y))
			if begin >= 0 and sim.tick - begin >= 16:
				break
		var filter := panel.find_child("HitLogFilter", true, false) as LineEdit
		filter.text = skill.name
		filter.text_changed.emit(filter.text)
		var rows := panel.find_child("HitLogRows", true, false) as Tree
		var seen: Array[int] = []
		var consistent := true
		for row: TreeItem in rows.get_root().get_children():
			var hit_tick := int(row.get_text(0))
			seen.append(hit_tick - begin)
			consistent = consistent and row.get_text(1) == skill.name and row.get_text(2) == "検証役 #0" \
				and row.get_text(3) == "標的 #1" and row.get_text(4) == changes.get(hit_tick, "")
		seen.sort()
		_check(target_ok and begin >= 0, "%s 標的は射程の基準位置を維持し発動した" % id)
		_check(consistent and seen == frames and seen.size() == changes.size() and not seen.is_empty(), "%s F8表の技・発生元・標的・コマ %s" % [id, seen])
		print("%s: 発動 %d、F8の相対コマ %s" % [id, begin, seen])
	bridge.battle_request.clear()
	game.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
