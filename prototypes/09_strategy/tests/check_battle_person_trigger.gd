extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const CAPTAIN := "original_captain"
const TRIGGER := "return battle_person_state('original_captain') == 'defeated' and battle_person_state('missing_captain') == 'absent'"
var passed := 0
var failed := 0
var data := {}
var authored_map := {}


func _initialize() -> void:
	if check(Sim.new().has_method("battle_person_state"), "人材IDを使う戦闘条件がある"):
		data = Loader.load_all()
		await _author_gimmick()
		if not authored_map.is_empty():
			_verify()
	print("battle person trigger: %d passed, %d failed" % [passed, failed])
	quit(int(failed > 0))


func _author_gimmick() -> void:
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(Map.blank_dict(36, 24))
	editor.set_mode("gimmick")
	_press(editor, "GimmickEventNew")
	var title := editor.find_child("GimmickEventName", true, false) as LineEdit
	title.text = "隊長が倒れた"
	title.text_submitted.emit(title.text)
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.tracks().append({"type": "rain", "keys": [[0, 0.6]]})
	_press(editor, "LuaSourceReference")
	await process_frame
	var source := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
	var reference := source.get_node("LuaAuthorReference") as AcceptDialog
	var rows := reference.find_child("LuaReferenceEntries", true, false) as ItemList
	var choice := -1
	for index in rows.item_count:
		if rows.get_item_text(index).begins_with("battle_person_state("):
			choice = index
			break
	if check(choice >= 0, "ギミックの作者画面から人材の条件を選ぶ"):
		rows.select(choice)
		rows.item_selected.emit(choice)
		var capture := OS.get_environment("VAHREN_BATTLE_PERSON_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			root.mode = Window.MODE_WINDOWED
			root.size = Vector2i(1920, 1080)
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == Vector2i(1920, 1080) and image.save_png(capture) == OK, "1920×1080の用例を記録")
		_press(reference, "LuaReferenceInsert")
		await process_frame
		check(source.text == "return battle_person_state('captain') == 'defeated'", "発生条件に実行例を挿入する")
		source.text = TRIGGER
		_press(editor, "GimmickTriggerApply")
		var path := "user://battle_person_event_test.json"
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(Map.dict_to_text(editor.map_for_save()))
		file.close()
		var decoded: Variant = Loader.load_json(path)
		DirAccess.remove_absolute(path)
		if check(decoded is Dictionary and decoded.gimmick_scripts.values()[0].trigger.lua == TRIGGER,
			"地図ファイルを保存し直してもLua条件を維持"):
			authored_map = decoded
	editor.queue_free()
	for i in 4:
		await process_frame


func _press(host: Node, node_name: String) -> void:
	(host.find_child(node_name, true, false) as Button).pressed.emit()


func _fixture() -> Sim:
	var map := Map.new()
	map.setup(authored_map, data.terrains, data.rules, data.objects)
	var stage := {"_owners": [CAPTAIN, "enemy_captain", ""], "squads": [
		{"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true,
			"troops": [{"type": "soldier", "count": 2}]},
		{"team": 1, "leader": "soldier", "x": 30.5, "y": 20.5, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "soldier", "leader_person": "trial_captain",
			"x": 6.5, "y": 15.5, "facing": [1, 0], "hold": true, "troops": []}]}
	var tracks := Loader.load_gimmicks(authored_map.gimmicks, authored_map.gimmick_scripts)
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 43, tracks, data.effects, data.move_types)
	return sim


func _verify() -> void:
	var sim := _fixture()
	var restored := _fixture()
	if not check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "同じ編成で再開を準備"):
		return
	var squad: int = sim.stage_squad_ids[0]
	var captain: int = sim.squad_leader[squad]
	check(sim.call("battle_person_state", CAPTAIN) == "alive"
		and sim.call("battle_person_state", "trial_captain") == "alive"
		and sim.call("battle_person_state", "missing_captain") == "absent", "通常出撃、試験戦闘、未出撃を区別")
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.step()
	check(sim.gimmicks.gimmicks.is_empty() and sim.gimmicks._pending.size() == 1, "生存中は台本が待機する")
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[captain], "radius": 0.1,
		"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 30000.0})
	sim.step()
	check(sim.call("battle_person_state", CAPTAIN) == "defeated", "実際にダメージで倒れた人材だけを戦闘不能とする")
	var checkpoint := sim.capture_checkpoint()
	if not check(not checkpoint.is_empty() and restored.restore_checkpoint(checkpoint), "戦闘不能直後に保存し別の計算で読み込む"):
		return
	sim.step()
	restored.step()
	check(sim.squad_leader[squad] != captain and sim.call("battle_person_state", CAPTAIN) == "defeated",
		"配下が隊長に昇格しても元の人材の戦闘不能を保持する")
	check(sim.gimmicks.gimmicks.size() == 1 and restored.gimmicks.gimmicks == sim.gimmicks.gimmicks
		and sim.gimmicks.gimmicks[0].start == sim.tick, "次の刻みに、再開しても同じ台本が始まる")
	for i in 3:
		sim.step()
		restored.step()
	check(sim.gimmicks.gimmicks.size() == 1 and restored.gimmicks.gimmicks.size() == 1, "戦闘不能のままでも二重発火しない")


func check(condition: bool, title: String) -> bool:
	print(("PASS " if condition else "NG ") + title)
	if condition:
		passed += 1
	else:
		failed += 1
	return condition
