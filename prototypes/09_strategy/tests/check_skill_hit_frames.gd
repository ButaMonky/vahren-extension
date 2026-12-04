# 静止した標的への命中を、技の制作画面と実際の戦闘でコマごとに照合する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0
var edits := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var spear := Skill.spear("一瞬の槍突き")
	spear.merge({"hit_start": 0.21, "hit_end": 0.22, "duration": 0.22}, true)
	var shot := Skill.homing_shot("二連の追尾弾")
	shot.merge({"reach": 3.0, "speed": 12.0, "distance": 5.0,
		"projectile_volley": {"windup": 0.0, "shot_count": 2, "shot_interval": 0.1, "recovery": 0.0},
		"impact_splash": {"radius": 1.0, "power": 50.0}}, true)
	var edge := Skill.homing_shot("円の縁に触れる追尾弾")
	edge.merge({"reach": 2.35, "speed": 6.0, "distance": 4.0}, true)
	var short_shot := Skill.homing_shot("途中で消える弾")
	short_shot.merge({"reach": 3.0, "speed": 12.0, "distance": 2.0}, true)
	var area := Skill.area_burst("二重の波紋")
	area.merge({"windup": 0.21, "pulse_count": 2, "pulse_interval": 0.2}, true)
	var ground := Skill.ground_field("足元の火柱")
	ground.merge({"duration": 0.51, "interval": 0.21}, true)
	var skills := {"spear": spear, "shot": shot, "edge": edge, "area": area, "ground": ground,
		"short_shot": short_shot, "wide": Skill.spear("判定が続く槍")}
	var expected := {"spear": [7], "shot": [7, 10], "edge": [11], "area": [7, 13], "ground": [0, 7, 13],
		"short_shot": [], "wide": [8]}
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.battle_skills = skills
	root.add_child(editor)
	preload("res://tests/strategy_menu_test_input.gd").press_item(editor, "技を作る…")
	var dialog = editor.get_child(editor.get_child_count() - 1)
	_check(dialog is AcceptDialog, "戦略シナリオの制作画面から技を開く")
	if not dialog is AcceptDialog:
		quit(1)
		return
	var original := editor.doc.data.duplicate(true)
	dialog.edited.connect(func(): edits += 1)
	var list := dialog.find_child("SkillList", true, false) as ItemList
	await process_frame
	for id: String in skills:
		var native_positions := {}
		var native := _damage_frames(skills[id], native_positions)
		_check(native == expected[id], "%s 実戦で体力が減るコマ %s" % [id, native])
		var index := skills.keys().find(id)
		list.select(index)
		list.item_selected.emit(index)
		var guide := dialog.find_child("SkillHitGuide", true, false) as CheckButton
		var back := dialog.find_child("SkillFrameBack", true, false) as Button
		var next := dialog.find_child("SkillFrameNext", true, false) as Button
		var preview = dialog.find_child("SkillPreview", true, false)
		var seek := dialog.find_child("SkillPreviewTime", true, false) as Slider
		if id == "spear":
			seek.value = 0.21
			_check(not preview.active, "0.21秒の属する6コマ目はまだ溜め")
			seek.value = 0.24
			_check(preview.active and floori(preview.time * 30.0) == 7, "0.22秒で動作が終わる槍でも7コマ目には判定がある")
			seek.value = 0.0
		_check(guide != null and back != null and next != null, "%s 制作画面の判定表示とコマ送り" % id)
		if guide == null or back == null or next == null:
			continue
		guide.button_pressed = true
		_check(preview.show_hit_guide and back.disabled, "%s 初回のコマで重ね表示" % id)
		var hits := []
		var steps_ok := true
		var expected_active: Array = range(8, 13) if id == "wide" else expected[id]
		var last: int = int(expected_active.back()) + 1 if not expected_active.is_empty() else 7
		var same_positions := true
		for frame in range(last + 1):
			if preview.active:
				hits.append(frame)
			steps_ok = steps_ok and floori(preview.time * 30.0 + 0.0001) == frame
			if native_positions.has(frame):
				var distances: PackedFloat32Array = preview._current_homing_flight().positions
				var age := floori(float(preview._projectile_age()) * 30.0 + 0.0001)
				same_positions = same_positions and is_equal_approx(distances[age], float(native_positions[frame]))
			if frame < last:
				next.pressed.emit()
		if skills[id].kind == "homing_shot":
			_check(same_positions and native_positions.has(0), "%s 発射点と飛行中のコマごとの座標が戦闘と一致" % id)
		_check(steps_ok and hits == expected_active, "%s ひとコマずつ進めた下見 %s" % [id, hits])
		back.pressed.emit()
		var on_hit := expected_active.has(last - 1)
		_check(preview.active == on_hit and floori(preview.time * 30.0 + 0.0001) == last - 1, "%s 一つ前のコマへ戻る" % id)
		if id == "shot" and not OS.get_environment("VAHREN_SKILL_HIT_FRAMES_CAPTURE").is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(
				OS.get_environment("VAHREN_SKILL_HIT_FRAMES_CAPTURE")) == OK, "1920×1080の着弾下見を保存")
		guide.button_pressed = false
		_check(not preview.show_hit_guide and preview.active == on_hit, "%s 重ね表示を消しても時刻は同じ" % id)
	_check(edits == 0 and editor.doc.data == original, "下見を往復しても作品データと変更通知はそのまま")
	editor.queue_free()
	await process_frame
	print("判定コマの下見　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _damage_frames(skill: Dictionary, positions: Dictionary) -> Array:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var flat := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	flat.resize(256)
	walk.resize(256)
	cost.resize(256)
	walk.fill(1)
	cost.fill(10)
	battle.set_map(16, 16, flat, walk, cost, flat)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	battle.add_unit_type(Skill.apply({"hp": 1000, "atk": 20, "radius": 0.35,
		"speed": 0.0, "cooldown": 2.0}, skill))
	battle.add_unit_type({"hp": 1000, "atk": 0, "range": 0.0, "radius": 0.35,
		"speed": 0.0, "ranged": true})
	if skill.kind == "area_burst":
		battle.set_area_burst_repeat(0, int(skill.pulse_count), float(skill.pulse_interval))
	battle.begin(649)
	var origin := Vector2(4.5, 5.5)
	battle.add_squad(0, 0, origin, Vector2.RIGHT)
	battle.add_squad(1, 1, origin + Vector2(float(skill.reach), 0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	var hits := []
	var previous := 1000.0
	var first := -1
	var state: StringName = {"fixed_strike": &"get_fixed_strikes", "homing_shot": &"get_projectile_volleys",
		"area_burst": &"get_area_bursts", "ground_field": &"get_ground_fields"}[skill.kind]
	if skill.kind == "homing_shot" and not skill.has("projectile_volley"):
		state = &"get_homing_shots"
	for step in 100:
		battle.step()
		if first < 0:
			if battle.call(state).is_empty():
				continue
			first = step
		var frame := step - first
		if frame >= 18:
			break
		if skill.kind == "homing_shot":
			var shots: PackedVector2Array = battle.get_homing_shots()
			if not shots.is_empty():
				positions[frame] = shots[-1].x - origin.x
		var health := float(battle.get_hp()[1])
		if health < previous:
			hits.append(frame)
		previous = health
	return hits


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
