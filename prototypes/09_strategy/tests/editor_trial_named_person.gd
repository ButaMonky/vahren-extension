extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const WORK := "res://data/strategy/b04_skill_sample/scenario.json"
const OTHER_WORK := "res://data/strategy/returning_tide_campaign.json"
const REMEMBER := "user://test_battle_setup.cfg"
const EXTRA_ATTACK := Rect2i(4, 2, 10, 8)
const EXTRA_DEFEND := Rect2i(22, 20, 10, 8)
const MAP_PATH := "user://named_person_test_battle_map.json"

var passed := 0
var failed := 0


class TrialEditor extends "res://scripts/editor/editor_main.gd":
	var battle_args := PackedStringArray()

	func _launch_test_battle(args: PackedStringArray) -> int:
		battle_args = args
		return 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("editor_preview="):
			await _verify_battle()
			return
	var existed := FileAccess.file_exists(REMEMBER)
	var previous := FileAccess.get_file_as_bytes(REMEMBER)
	if existed:
		DirAccess.remove_absolute(REMEMBER)
	root.size = Vector2i(1920, 1080)
	var editor := TrialEditor.new()
	root.add_child(editor)
	await process_frame
	var file := FileAccess.open(MAP_PATH, FileAccess.WRITE)
	var map_data := Map.blank_dict(40, 30)
	map_data.deploy = [
		{"team": 0, "role": "attack", "dir": "west", "hold": true, "rect": [[10, 15], [10, 15]]},
		{"team": 1, "role": "defend", "dir": "any", "hold": true, "rect": [[15, 15], [15, 15]]},
		{"team": 0, "role": "attack", "dir": "west", "hold": true, "rect": [[4, 2], [13, 9]]},
		{"team": 1, "role": "defend", "dir": "any", "hold": true, "rect": [[22, 20], [31, 27]]}]
	file.store_string(Map.dict_to_text(map_data))
	file.close()
	if _check(editor.open_tab(MAP_PATH) >= 0, "編集中の地図を開く"):
		await _configure(editor)
	DirAccess.remove_absolute(MAP_PATH)
	if existed:
		var remembered := FileAccess.open(REMEMBER, FileAccess.WRITE)
		remembered.store_buffer(previous)
		remembered.close()
	elif FileAccess.file_exists(REMEMBER):
		DirAccess.remove_absolute(REMEMBER)
	editor.queue_free()
	await process_frame
	_finish()


func _configure(editor: TrialEditor) -> void:
	editor._open_test_battle_setup()
	await process_frame
	var dialog = editor.find_child("TestBattleSetup", true, false)
	if not _check(dialog != null, "試験戦闘の編成を開く"):
		return
	var mode := dialog.find_child("TrialAttackLeaderMode", true, false) as OptionButton
	var person := dialog.find_child("TrialAttackPerson", true, false) as OptionButton
	var before: Dictionary = editor.map_for_save()
	var heading := dialog.find_child("TrialLeaderHeading", true, false) as Label
	(dialog.find_child("TrialDefendCount", true, false) as SpinBox).value = 0
	_check(mode.is_item_disabled(1) and person.item_count == 0 and heading != null
		and heading.text == "隊長の兵種", "作品未選択時は兵種の見出しで、人材を選べない")
	await _open_work(dialog, OTHER_WORK)
	_check(heading != null and heading.text == "隊長（兵種・人材）", "作品を選ぶと見出しに人材も出る")
	_check(_option_index(person, "saya") >= 0 and _option_index(person, "suzu") < 0, "最初に開いた作品の人材だけを表示")
	mode.select(1)
	mode.item_selected.emit(1)
	await _open_work(dialog, WORK)
	_check(mode.selected == 0 and _option_index(person, "saya") < 0 and _option_index(person, "suzu") >= 0,
		"別作品を開くと前の人材選択と候補を消す")
	mode.select(1)
	mode.item_selected.emit(1)
	var index := _option_index(person, "suzu")
	if not _check(index >= 0 and person.visible and person.get_item_text(index).contains("Lv 1")
		and person.get_item_icon(index) != null, "人材の名前・レベル・チップが見える"):
		return
	person.select(index)
	person.item_selected.emit(index)
	(dialog.find_child("TrialAddAttack", true, false) as Button).pressed.emit()
	(dialog.find_child("TrialAddDefend", true, false) as Button).pressed.emit()
	var attack_extra := dialog.find_child("TrialExtra0", true, false) as Control
	var defend_extra := dialog.find_child("TrialExtra1", true, false) as Control
	(attack_extra.find_child("Count", true, false) as SpinBox).value = 2
	(defend_extra.find_child("Count", true, false) as SpinBox).value = 1
	var setup: Dictionary = dialog._setup()
	_check(setup.teams[0].leader_person == "suzu" and setup.teams[0].troop == "soldier" and setup.teams[0].count == 0,
		"選択した人材に合わせて配属と人数を初期指定")
	_check(not Loader.test_battle_stage(setup, dialog.units).problem.is_empty(),
		"作品を渡さずに人材を出す編成は拒否")
	_check(setup.extra_squads.size() == 2 and setup.extra_squads[0].count == 2
		and setup.extra_squads[1].count == 1, "両側に足した部隊の兵数を編成に反映")
	var config := ConfigFile.new()
	_check(not dialog.get_ok_button().disabled, "作品の人材を含む編成を開始できる")
	var paths := OS.get_cmdline_user_args()
	for argument: String in paths:
		if argument.begins_with("capture="):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix("capture="))
	dialog.confirmed.emit()
	await process_frame
	_check(editor.map_for_save() == before, "作品と編成は編集中の地図を変えない")
	_check(config.load(REMEMBER) == OK
		and not config.get_value("last", "setup", {}).get("teams", [{}])[0].has("leader_person"),
		"作品の人材を共通の前回編成に保存しない")
	_check(config.get_value("last", "setup", {}).get("extra_squads", []).size() == 2,
		"両側に足した部隊を次の編成に覚える")
	if not _check(not editor.battle_args.is_empty(), "地図エディターの起動経路から一時地図を渡す"):
		return
	var args := PackedStringArray(["--headless", "--script", "res://tests/editor_trial_named_person.gd", "--quit-after", "170"])
	for argument in editor.battle_args:
		if argument != "res://scenes/main.tscn":
			args.append(argument)
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var log := "".join(output)
	print(log.strip_edges())
	_check(code == 0 and log.contains("named_person_summary: 10 OK, 0 NG") and not log.contains("ERROR"),
		"別プロセスの本物の戦闘で作品の人材を確認")


func _open_work(dialog: ConfirmationDialog, path: String) -> void:
	var button := dialog.find_child("TrialChooseWork", true, false) as Button
	button.pressed.emit()
	await process_frame
	var picker := dialog.find_child("TrialWorkPicker", true, false) as FileDialog
	picker.file_selected.emit(ProjectSettings.globalize_path(path))
	await process_frame


func _option_index(choice: OptionButton, id: String) -> int:
	for index in choice.item_count:
		if choice.get_item_metadata(index) == id:
			return index
	return -1


func _verify_battle() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	var sim = game.sim
	var stage: Dictionary = game.data.stage
	var captain: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var kind: Dictionary = sim.types[sim.utype[captain]]
	var work: Dictionary = Loader.load_json(WORK)
	var skill: Dictionary = work.battle_skills.b04_mark
	_check(stage.squads[0].leader == "b04_marking" and sim.type_ids[sim.utype[captain]] == "b04_marking", "作品固有の兵種を隊長として実際に配置")
	_check(stage.squads[0].leader_name == work.persons[1].name and stage.squads[0].leader_level == 1, "人材名とレベルを受け取る")
	_check(stage.squads[0].leader_skill == skill and kind.has(skill.kind), "設定した技を本物の戦闘用の隊長の型に反映")
	_check(game.data.effects.has("b04_damp"), "作品の独自効果も読み込む")
	_check(not game.data.map.has(Loader.TEST_BATTLE_WORK_KEY) and not game.data.map.has(Loader.TEST_BATTLE_SETUP_KEY),
		"一時編成と作品は戦闘地図に残らない")
	if _check(sim.stage_squad_ids.size() == 4 and sim.stage_squad_ids[2] >= 0 and sim.stage_squad_ids[3] >= 0,
			"人材と一緒に追加した攻め・守りの部隊を実際に出す"):
		var attack: int = sim.stage_squad_ids[2]
		var defend: int = sim.stage_squad_ids[3]
		_check(sim.squad_team[attack] == 0 and sim.squad_members[attack].size() == 3
			and sim.squad_team[defend] == 1 and sim.squad_members[defend].size() == 2,
			"追加部隊の陣営と隊長を含む人数が入力どおり")
		_check(EXTRA_ATTACK.has_point(Vector2i(sim.pos[sim.squad_leader[attack]].floor()))
			and EXTRA_DEFEND.has_point(Vector2i(sim.pos[sim.squad_leader[defend]].floor())),
			"追加部隊はそれぞれ2つ目の配置区域に入る")
	game._start_hit_log()
	_check(game._hit_log._names.get(captain, "").begins_with(stage.squads[0].leader_name), "戦闘の命中記録に人材名を表示")
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var status: int = sim.effect_ids.find("b04_damp")
	var applied := false
	sim.order_attack(sim.stage_squad_ids[0], enemy)
	for step in 60:
		sim.step()
		var effects: PackedInt32Array = sim.native.get_unit_effects(enemy)
		for row in range(0, effects.size(), 3):
			applied = applied or (effects[row] == status and effects[row + 2] > 0)
		if applied:
			break
	_check(applied, "作品の技が命中し、敵に固有の鈍足効果を付ける")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await process_frame
	_finish()


func _check(ok: bool, label: String) -> bool:
	print(("PASS " if ok else "NG ") + label)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


func _finish() -> void:
	print("named_person_summary: %d OK, %d NG" % [passed, failed])
	quit(0 if failed == 0 else 1)
