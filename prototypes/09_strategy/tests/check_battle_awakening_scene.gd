extends "res://tests/check_battle_dialogue_pause.gd"

const WORK := "res://data/strategy/b04_skill_sample/scenario.json"
const TRANSFORMED := "b04_marking"
const TECHNIQUE := "b04_mark"
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const FALLEN := "mio"
const AWAKENS := "suzu"


func _initialize() -> void:
	await _author()
	if not map_data.is_empty():
		await _battle()
	print("battle awakening: %d passed, %d failed" % [passed, failed])
	quit(int(failed > 0))


func _author() -> void:
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(Map.blank_dict(36, 24))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_trigger("", "", "return battle_person_state('%s') == 'defeated'" % FALLEN)
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	var pause := editor.find_child("BattleCutscenePause", true, false) as CheckBox
	pause.button_pressed = true
	tool._props.find_child("BattleCutsceneOverlap", true, false).button_pressed = true
	var ids := {"awakening_person": AWAKENS, "awakening_unit": TRANSFORMED, "awakening_skill": TECHNIQUE}
	for id: String in ids:
		var field := tool._props.find_child(id, true, false) as LineEdit
		if not check(field != null, "変身の入力欄: " + id):
			break
		field.text = ids[id]
		field.text_submitted.emit(field.text)
	tool.tracks()[0].shot = SHOT.duplicate(true)
	var loaded: Variant = JSON.parse_string(Map.dict_to_text(editor.map_for_save()))
	if check(loaded is Dictionary and Loader.BattleCutscene.awakening(loaded.gimmick_scripts.values()[0].tracks[0]) ==
		{"person": AWAKENS, "unit": TRANSFORMED, "skill": TECHNIQUE}, "作者が地図で指定した人物・兵種・新しい技を保存"):
		map_data = loaded
	editor.queue_free()
	for i in 4:
		await process_frame


func _battle() -> void:
	var document := Document.new()
	if not check(document.open(WORK) == OK, "持ち運び用の作品を作者の入口で開く"):
		return
	for person: Dictionary in document.data.persons:
		if person.id == AWAKENS:
			person.leader = "soldier"
			person.battle_skill = ""
	var core = Strategy.make_core(document.data)
	core.new_game(42)
	var attack: Dictionary = core.make_attack([FALLEN, AWAKENS], "yard")
	var stage := StrategyBattle.build_stage(core, attack, "attack")
	results = Loader.load_all(stage)
	if not check(not results.is_empty() and results.stage._owners.size() == 3
		and results.stage._battle_transform_skills.has(TECHNIQUE), "作品の人材と変身後の技を通常の出撃経路から取得"):
		return
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	game.sim = _fixture()
	game._setup_battle_view()
	game.camera.position = game.view.map_center()
	game.paused = false
	var sim: Sim = game.sim
	if check(sim.prepare_checkpoint(), "覚醒前の出撃から途中セーブを準備"):
		await _verify_awakening(game, sim)
	game.queue_free()
	for i in 3:
		await process_frame


func _fixture() -> Sim:
	var map := Map.new()
	map.setup(map_data, results.terrains, results.rules, results.objects)
	var stage: Dictionary = results.stage.duplicate(true)
	var positions := [Vector2(7.5, 5.5), Vector2(11.5, 11.5), Vector2(16.5, 11.5)]
	for i in stage.squads.size():
		var squad: Dictionary = stage.squads[i]
		squad.x = positions[i].x
		squad.y = positions[i].y
		squad.facing = [1, 0] if squad.team == 0 else [-1, 0]
		squad.hold = true
		squad.troops = []
	var tracks := Loader.load_gimmicks(map_data.gimmicks, map_data.gimmick_scripts)
	var sim := Sim.new()
	sim.setup(map, stage, results.units, results.rules, 42, tracks, results.effects, results.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _verify_awakening(game: Node, sim: Sim) -> void:
	var captain: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var ally_squad: int = sim.stage_squad_ids[1]
	var ally: int = sim.squad_leader[ally_squad]
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[2]]
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[captain], "radius": 0.1,
		"t0": 1, "t1": 2, "dps": 30000.0})
	game._process(0.30)
	if not check(game.gimmick_view.dialogue_active() and sim.type_ids[sim.utype[ally]] == "soldier"
		and sim.awakening_types.has([TRANSFORMED, TECHNIQUE]),
		"倒れた人材を条件に会話が始まり、会話中は変身前のまま"):
		return
	var at: Vector2 = sim.pos[ally]
	var before_count: int = sim.n
	var before_team: int = sim.team[ally]
	game.gimmick_view._dialogue_continue.pressed.emit()
	game._process(0.8)
	if not check(not game.gimmick_view.dialogue_active() and sim.type_ids[sim.utype[ally]] == TRANSFORMED,
		"演出が終わった際に指定した仲間だけが変身"):
		return
	check(sim.squad_leader[ally_squad] == ally and sim.battle_person_state(AWAKENS) == "alive"
		and sim.pos[ally] == at and sim.n == before_count and sim.team[ally] == before_team,
		"同じ人材・陣営・位置・部隊を維持する")
	var auto := _fixture()
	auto.native.add_hazard({"shape": "circle", "center": auto.pos[captain], "radius": 0.1,
		"t0": 1, "t1": 2, "dps": 30000.0})
	for i in sim.tick:
		auto.step()
		auto.process_automatic_awakenings()
	check(auto.type_ids[auto.utype[ally]] == TRANSFORMED and auto.checksum() == sim.checksum(),
		"おまかせ戦闘でも描画なしで同じ刻みに同じ姿に変わる")
	var capture := OS.get_environment("VAHREN_BATTLE_AWAKENING_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		check(image.get_size() == Vector2i(1920, 1080) and image.save_png(capture) == OK, "変身後の戦場を1920×1080で記録")
	var save := sim.capture_checkpoint()
	var next := _fixture()
	if not check(not save.is_empty() and next.prepare_checkpoint() and next.restore_checkpoint(save)
		and next.type_ids[next.utype[ally]] == TRANSFORMED, "変身後に保存した戦闘を復元する"):
		return
	var status: int = next.effect_ids.find("b04_damp")
	next.order_attack(ally_squad, next.stage_squad_ids[2])
	var slowed := false
	for i in 55:
		next.step()
		var effects: PackedInt32Array = next.native.get_unit_effects(enemy)
		for j in range(0, effects.size(), 3):
			slowed = slowed or (effects[j] == status and effects[j + 2] > 0)
		if slowed:
			break
	check(status >= 0 and slowed, "変身先に指定した作品の技が敵に命中し、鈍足が付く")
	next.native.add_hazard({"shape": "circle", "center": next.pos[enemy], "radius": 0.1,
		"t0": next.tick + 1, "t1": next.tick + 2, "dps": 30000.0})
	for i in 3:
		if next.winner == -1:
			next.step()
	var returned := StrategyBattle.collect(next, results.stage)
	check(returned.winner == "attack" and bool(returned.survivors[AWAKENS].leader), "戦闘結果で変身した本人を元の人材IDに集計する")
