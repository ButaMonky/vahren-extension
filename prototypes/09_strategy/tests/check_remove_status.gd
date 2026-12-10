# 命中条件の解除要求と、対象・数値補正・継続時間の境界を検証する。
extends SceneTree

const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Editor := preload("res://scripts/strategy/combat_skill_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Stage := preload("res://scripts/strategy/strategy_battle.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"
const RELEASE := 'remove_status("b04_guard")'
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
	var lua := HitLua.new()
	for text: String in [RELEASE, 'remove_status("missing")', 'remove_status(1)', 'remove_status("")',
			RELEASE + '\napply_status("b04_guard")', 'apply_status("b04_guard")\n' + RELEASE,
			RELEASE + "\n" + RELEASE, RELEASE + "\nunknown()"]:
		_check(lua.compile("試し", text) == "", "命中時の本文を登録")
		var result := lua.evaluate("試し", 1.0, 1, ["b04_guard"])
		if text == RELEASE:
			_check(result.get("remove") == "b04_guard" and result.effect == "" and result.problem == "", "指定した解除を一件要求")
		else:
			_check(result.get("remove", "") == "" and result.effect == "" and not result.problem.is_empty(), "誤った要求は副作用を残さない")
	var native: Object = ClassDB.instantiate("BattleNative")
	if _check(native.has_method("remove_effect"), "指定した状態だけを解除する戦闘機能"):
		_native(native)
		_same_tick()
	await _author()
	print("命中時の指定解除　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _native(battle: Object) -> void:
	var flat := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	flat.resize(144)
	walk.resize(144)
	costs.resize(144)
	walk.fill(1)
	costs.fill(10)
	battle.set_map(12, 12, flat, walk, costs, flat)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	battle.add_unit_type({"hp": 500, "atk": 0, "range": 0, "speed": 0.0, "radius": 0.25, "ranged": true})
	battle.add_effect_def({"duration_sec": 3.0, "period_sec": 0.1, "hp_per_period": -2.0, "speed_mul": 0.75, "stack": "add", "max_stacks": 3})
	battle.add_effect_def({"duration_sec": 2.0, "stack": "add", "max_stacks": 3, "def_add": 4, "speed_mul": 0.0})
	battle.add_effect_def({"duration_sec": 4.0, "atk_mul": 1.25})
	battle.add_effect_def({"duration_sec": 5.0, "atk_mul": 2.0})
	battle.begin(723)
	battle.add_squad(0, 0, Vector2(2.5, 4.5), Vector2.RIGHT)
	battle.add_squad(1, 0, Vector2(8.5, 4.5), Vector2.LEFT)
	battle.add_squad(1, 0, Vector2(8.5, 8.5), Vector2.LEFT)
	var structure: int = battle.add_fixed_structure(1, 0, Vector2(3.5, 9.5), false)
	battle.finish_setup()
	battle.apply_effect(2, 1, 1)
	battle.apply_effect(structure, 1, 1)
	battle.add_hazard({"shape": "circle", "center": Vector2(8.5, 8.5), "radius": 0.2,
		"t0": 1, "t1": 2, "dps": 60000.0})
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	for unit in 2:
		for id in [2, 1, 0]:
			battle.apply_effect(unit, id, 3 if id == 1 else 1)
	for step in 3:
		battle.step()
	var left: PackedInt32Array = battle.get_unit_effects(0)
	var mods: PackedFloat32Array = battle.get_unit_mods(0)
	_check(left == PackedInt32Array([0, 1, 87, 1, 3, 57, 2, 1, 117]) and mods[0] == 0.0 and mods[3] == 4.0,
		"解除前に順序、守り三重、別の二効果と数値補正がそろう")
	var before: PackedByteArray = battle.capture_checkpoint()
	# 同じ命中処理で先に追加された別の状態は、次の通常計算で初めて数値へ反映される。
	battle.apply_effect(0, 0, 1)
	battle.apply_effect(0, 3, 1)
	var hp: PackedFloat32Array = battle.get_hp()
	var events: PackedFloat32Array = battle.get_events()
	_check(battle.remove_effect(0, 1) and battle.get_unit_effects(0) == PackedInt32Array([0, 2, 90, 2, 1, 117, 3, 1, 150])
		and battle.get_unit_effects(1) == left, "対象にある指定の全段だけ即時に消え、ほかの対象・順序・残り時間を保持")
	_check(battle.get_unit_mods(0) == PackedFloat32Array([0.75, 1.25, 1.0, 0.0, 0.0])
		and battle.get_unit_mods(1) == mods and battle.get_hp() == hp and battle.get_events() == events,
		"補正を即時に戻し、同じ刻みの継続ダメージや通知を二重に発生させない")
	var after: PackedByteArray = battle.capture_checkpoint()
	_check(not battle.remove_effect(0, 1) and not battle.remove_effect(-1, 0) and not battle.remove_effect(5, 1)
		and not battle.remove_effect(1, -1) and not battle.remove_effect(1, 99) and battle.get_hp()[2] <= 0.0
		and not battle.remove_effect(2, 1) and not battle.remove_effect(structure, 1) and after == battle.capture_checkpoint(),
		"未付与・範囲外・無効なID、戦死した相手と固定物は保存状態を変えない")
	var restored: Object = ClassDB.instantiate("BattleNative")
	var continued: Object = ClassDB.instantiate("BattleNative")
	var same: bool = restored.restore_checkpoint(before) and continued.restore_checkpoint(after)
	restored.apply_effect(0, 0, 1)
	restored.apply_effect(0, 3, 1)
	same = same and restored.remove_effect(0, 1)
	for frame in 120:
		battle.step()
		restored.step()
		continued.step()
		if frame == 2:
			_check(battle.get_hp()[0] == hp[0] - 4.0 and battle.get_unit_mods(0)[0] == 0.75,
				"かけ直した二重の状態は次の周期で二重のダメージ、速度補正は一度だけ")
		if frame == 0:
			_check(battle.get_unit_mods(0)[1] == 2.5, "同じ刻みに付いた別効果は次の通常計算で初めて数値に反映")
		same = same and battle.checksum() == restored.checksum() and battle.checksum() == continued.checksum() \
			and battle.get_unit_effects(0) == continued.get_unit_effects(0) and battle.get_events() == continued.get_events()
	_check(same, "解除直前と直後から再開し、各刻みの効果、継続ダメージ、照合値が一致")


# 二人の槍が同じコマに当たる実戦で、先に付けた鈍足を別の解除が早めない。
func _same_tick() -> void:
	var doc := Document.new()
	if not _check(doc.open(SAMPLE) == OK, "同時命中の稽古場と効果を読む"):
		return
	var add := Skill.spear("鈍足を付ける槍")
	add.merge({"reach": 6.0, "hit_start": 0.10, "hit_end": 0.15,
		"on_hit_lua": 'apply_status("b04_damp")'}, true)
	var remove := add.merged({"name": "守りをほどく槍", "on_hit_lua": RELEASE}, true)
	var template: Dictionary = doc.data.unit_defs.b04_marking
	var units := {"trainee": template.merged({"hp": 500, "atk": 10, "range": 0.0, "ranged": false,
		"radius": 0.25, "speed": 0.0, "cooldown": 0.0}, true)}
	var stage := {"id": "同時命中", "map": doc.data.bases[0].maps.default,
		"_seed": 723, "effect_defs": doc.data.effect_defs, "unit_defs": units, "squads": [
			{"team": 0, "leader": "trainee", "leader_skill": add, "x": 4.5, "y": 5.0, "facing": [1, 0], "troops": []},
			{"team": 0, "leader": "trainee", "leader_skill": remove, "x": 4.5, "y": 6.0, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "trainee", "x": 7.5, "y": 5.5, "facing": [-1, 0], "troops": []}]}
	var data := Loader.load_all(stage)
	var sim := Active.make_sim(data, 723, stage)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.prepare_checkpoint()
	sim.native.apply_effect(2, sim.effect_ids.find("b04_guard"), 1)
	sim.step()
	var saved := sim.capture_checkpoint()
	var hit: int = -1
	var ordered := []
	for frame in 12:
		sim.step()
		var events: PackedFloat32Array = sim.native.get_events()
		for k in range(0, events.size(), 5):
			if int(events[k]) == 0 and int(events[k + 2]) == 2:
				ordered.append(int(events[k + 1]))
		if not ordered.is_empty():
			hit = sim.tick
			break
	var current: PackedInt32Array = sim.native.get_unit_effects(2)
	var mods: PackedFloat32Array = sim.native.get_unit_mods(2)
	_check(ordered == [0, 1] and current.size() == 3 and current[0] == sim.effect_ids.find("b04_damp")
		and mods[3] == 0.0 and mods[0] == 1.0, "同じ刻みの命中順に鈍足を付けて守りを消し、鈍足の能力補正はまだ反映しない")
	var after := sim.capture_checkpoint()
	sim.step()
	var next := sim.checksum()
	var ready: bool = sim.native.get_unit_mods(2)[0] == 0.5
	var same := sim.restore_checkpoint(saved)
	if same:
		for frame in range(sim.tick, hit + 1):
			sim.step()
		same = sim.checksum() == next
	if same and sim.restore_checkpoint(after):
		sim.step()
		same = sim.checksum() == next
	else:
		same = false
	_check(hit > 1 and ready and same, "同時命中の直前・直後から再開しても、次の通常計算で鈍足が有効になる")


func _author() -> void:
	var doc := Document.new()
	if not _check(doc.open(SAMPLE) == OK and doc.data.battle_skills.has("b04_dispel"), "稽古作品から解除の見本を読む"):
		return
	var window := Editor.new()
	window.scenario = doc.data
	root.add_child(window)
	window.popup_centered()
	await process_frame
	var skills := window.find_child("SkillList", true, false) as ItemList
	var index: int = doc.data.battle_skills.keys().find("b04_dispel")
	skills.select(index)
	skills.item_selected.emit(index)
	(window.find_child("SkillHitLuaOpen", true, false) as Button).pressed.emit()
	var dialog := window.find_child("SkillHitLuaDialog", true, false) as ConfirmationDialog
	var damage := dialog.find_child("SkillHitLuaDamage", true, false) as SpinBox
	damage.value = 10.0
	(dialog.find_child("SkillHitLuaTry", true, false) as Button).pressed.emit()
	var notice := dialog.find_child("SkillHitLuaProblem", true, false) as Label
	var functions := dialog.find_child("SkillHitLuaFunctions", true, false) as Label
	_check(notice.text.contains("解除") and notice.text.contains("b04_guard") and functions.text.contains("remove_status(effect_id)"),
		"作者画面で解除として下見し、関数案内から書式を読める")
	(dialog.find_child("SkillHitLuaHelpToggle", true, false) as CheckButton).button_pressed = true
	var capture := OS.get_environment("VAHREN_REMOVE_STATUS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(capture) == OK, "作者の解除コードと下見の要求を1920×1080で記録")
	dialog.get_ok_button().pressed.emit()
	for i in window._people.item_count:
		if window._people.get_item_metadata(i) == "suzu":
			window._people.select(i)
	for button: Button in window.find_children("*", "Button", true, false):
		if button.text == "選んだ人材に割り当てる":
			button.pressed.emit()
			break
	var assigned: bool = doc.data.persons.any(func(p: Dictionary): return p.id == "suzu" and p.battle_skill == "b04_dispel")
	window.queue_free()
	await process_frame
	if _check(assigned, "制作画面で解除の見本をスズに割り当て"):
		await _scene_trial(doc.data)


# 同梱の稽古場へ出撃し、解除する直前から同じ実命中を再現する。
func _scene_trial(scenario: Dictionary) -> void:
	var core = Strategy.make_core(scenario)
	core.new_game(650)
	var attack: Dictionary = core.make_attack(["suzu"], "yard")
	var stage := Stage.build_stage(core, attack, "attack")
	stage._seed = 650
	var bridge := root.get_node("Bridge")
	bridge.core = core
	bridge.battle_request = {"stage": stage, "attack": attack}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	var sim = battle.sim
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var guard: int = sim.effect_ids.find("b04_guard")
	sim.native.apply_effect(caster, guard, 1)
	sim.native.apply_effect(enemy, guard, 1)
	var before := PackedByteArray()
	var before_tick := -1
	var hit := -1
	for step in 90:
		battle._process(sim.dt)
		if before.is_empty() and not sim.native.get_homing_shots().is_empty():
			before = sim.capture_checkpoint()
			before_tick = sim.tick
		if not before.is_empty() and sim.native.get_unit_effects(enemy).is_empty():
			hit = sim.tick
			break
	var post: PackedByteArray = sim.capture_checkpoint()
	var expected: String = sim.checksum()
	_check(sim.map.name == "鈴の渡し場の稽古場" and hit > before_tick and hit < 90 and sim.native.get_unit_effects(caster).size() == 3,
		"通常戦闘の途中で敵の守りだけが自然終了より早く消える")
	var same: bool = not before.is_empty() and hit > before_tick and sim.restore_checkpoint(before)
	if same:
		for frame in range(before_tick, hit):
			sim.step()
		same = sim.checksum() == expected and sim.native.get_unit_effects(enemy).is_empty()
	_check(same and not post.is_empty() and sim.restore_checkpoint(post) and sim.checksum() == expected,
		"飛行中の途中保存からLuaの解除が再び成立し、命中直後の途中保存とも一致")
	bridge.battle_request.clear()
	bridge.core = null
	battle.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
