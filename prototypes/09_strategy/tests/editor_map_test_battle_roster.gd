# 配置区域と試戦専用編成を制作画面から通常戦闘へ渡す。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const FIXTURE := "user://test_battle_roster_map.json"
const AREA := Rect2i(4, 3, 26, 18)
const ATTACK := Rect2i(20, 8, 6, 7)
const DEFEND := Rect2i(7, 8, 6, 7)
const EVENT := "編成点検の橋"
const LABEL := "試験戦闘の編成…"

var passed := 0
var failed := 0


class TrialEditor extends "res://scripts/editor/editor_main.gd":
	var launches: Array[PackedStringArray] = []

	func _launch_test_battle(args: PackedStringArray) -> int:
		launches.append(args.duplicate())
		return 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("editor_preview="):
			await _run_battle()
			return
	root.size = Vector2i(1920, 1080)
	# 前回の編成を覚える機能（#589）の記録を消し、既定の編成から始める。終わったら元に戻す。
	var remembered := "user://test_battle_setup.cfg"
	var had_memory := FileAccess.file_exists(remembered)
	var memory := FileAccess.get_file_as_bytes(remembered) if had_memory else PackedByteArray()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(remembered))
	var editor := TrialEditor.new()
	root.add_child(editor)
	await process_frame
	var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(_test_map()))
	file.close()
	_check(editor.open_tab(FIXTURE) >= 0, "試験用の橋と配置区域を開く")
	editor.set_mode("object")
	await process_frame
	var immediate := _workbench_button(editor, "試験戦闘")
	if _check(immediate != null, "既存の即時試戦ボタンがある"):
		immediate.pressed.emit()
		_check(editor.launches.size() == 1, "即時試戦が従来どおり起動する")
		if not editor.launches.is_empty():
			_child(editor.launches[-1], 8, "legacy")
	var dialog := await _open_from_map_menu(editor)
	if _check(dialog != null, "地図メニューから編成画面を開く"):
		await _exercise_dialog(editor, dialog)
	DirAccess.remove_absolute(FIXTURE)
	editor.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(remembered))
	if had_memory:
		var stored := FileAccess.open(remembered, FileAccess.WRITE)
		stored.store_buffer(memory)
		stored.close()
	_finish()


func _open_from_map_menu(editor: TrialEditor) -> ConfirmationDialog:
	# 起動時に復元の確認が出ていれば「後で」で閉じる（編成の窓は確認に答えてから開くため）。
	var waiting = editor.autosave.recovery
	if is_instance_valid(waiting) and waiting.visible:
		waiting.hide()
		await process_frame
	var band: Node = editor.find_child("HeightMenuBar", true, false)
	if band != null:
		for node in band.get_children():
			if node is MenuButton and node.text == "地図":
				var popup: PopupMenu = node.get_popup()
				for index in popup.item_count:
					if popup.get_item_text(index) == LABEL:
						popup.id_pressed.emit(popup.get_item_id(index))
						await process_frame
						return editor.find_child("TestBattleSetup", true, false) as ConfirmationDialog
	return null


func _workbench_button(editor: TrialEditor, label: String) -> Button:
	var band: Node = editor.find_child("HeightMenuBar", true, false)
	if band != null:
		for node in band.get_children():
			if node is Button and node.text == label:
				return node
	return null


func _test_map() -> Dictionary:
	var data := Map.blank_dict(34, 24)
	data.name = "試戦編成の橋"
	var absent := "gimmicks/test_battle_roster_fixture.json"
	data.gimmicks = [absent]
	data.gimmick_scripts = {absent: {"format": "vahren-gimmick", "version": 1, "name": EVENT,
		"start": {"type": "time", "t": 0},
		"trigger": {"area": "木橋", "object": "試戦の木橋", "lua": "return units_on_footing() >= 20"},
		"tracks": [{"type": "shake", "keys": [[0.0, 0.0, "linear"], [0.2, 1.0, "linear"]]}]}}
	data.areas = {"木橋": [[AREA.position.x, AREA.position.y], [AREA.end.x - 1, AREA.end.y - 1]]}
	data.deploy = [_deployment(0, "attack", "east", ATTACK), _deployment(1, "defend", "any", DEFEND)]
	for y in range(AREA.position.y, AREA.end.y):
		for x in range(AREA.position.x, AREA.end.x):
			data.objects.append({"id": "bridge_wood", "x": x, "y": y})
	data.objects[0].event_name = "試戦の木橋"
	return data


func _deployment(team: int, role: String, direction: String, box: Rect2i) -> Dictionary:
	return {"team": team, "role": role, "dir": direction, "name": role, "hold": true,
		"rect": [[box.position.x, box.position.y], [box.end.x - 1, box.end.y - 1]]}


func _exercise_dialog(editor: TrialEditor, first: ConfirmationDialog) -> void:
	var initial: Dictionary = editor.map_for_save()
	var expected_count := editor.launches.size()
	var totals := first.find_child("TrialRosterTotals", true, false) as Label
	_check(totals != null and totals.text.contains("合計 8人"), "画面に隊長込みの既定人数を表示")
	_check(first.size.y <= 430, "編成画面が地図全体を覆わず操作欄が収まる")
	(first.find_child("TrialAttackCount", true, false) as SpinBox).value = 9
	first.get_cancel_button().pressed.emit()
	await process_frame
	_check(editor.launches.size() == expected_count and editor.map_for_save() == initial
		and not is_instance_valid(first), "キャンセルは起動せず地図も変更しない")

	for count in [19, 20]:
		var dialog := await _open_from_map_menu(editor)
		if not _check(dialog != null, "編成画面を改めて開ける"):
			return
		var selected := _select(dialog, "TrialAttackDirection", "east")
		selected = _select(dialog, "TrialAttackLeader", "archer") and selected
		selected = _select(dialog, "TrialAttackTroop", "soldier") and selected
		selected = _select(dialog, "TrialDefendLeader", "soldier") and selected
		selected = _select(dialog, "TrialDefendTroop", "archer") and selected
		_check(selected, "画面から進入の方角と攻守の隊長・兵種を選ぶ")
		(dialog.find_child("TrialAttackCount", true, false) as SpinBox).value = 9
		(dialog.find_child("TrialDefendCount", true, false) as SpinBox).value = count - 11
		totals = dialog.find_child("TrialRosterTotals", true, false) as Label
		_check(totals.text.contains("合計 %d人" % count) and not dialog.get_ok_button().disabled,
			"隊長を含めた合計と開始可否を%d人で表示" % count)
		var capture := OS.get_environment("VAHREN_TRIAL_ROSTER_CAPTURE")
		if count == 20 and not capture.is_empty():
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "20人の編成画面を保存する")
		dialog.get_ok_button().pressed.emit()
		expected_count += 1
		if _check(editor.launches.size() == expected_count, "入力した編成で試戦開始"):
			var token := _token(editor.launches[-1])
			var snapshot: Dictionary = Loader.load_json("user://editor_preview_%s.json" % token)
			_check(snapshot.has(Loader.TEST_BATTLE_SETUP_KEY), "試戦の一時ファイルだけに編成を添付")
			_child(editor.launches[-1], count, "configured")
		await process_frame
		_check(not is_instance_valid(dialog), "試戦が起動したら編成画面を閉じる")

	var invalid := await _open_from_map_menu(editor)
	var attack_leader := invalid.find_child("TrialAttackLeader", true, false) as OptionButton
	attack_leader.set_item_metadata(attack_leader.selected, "no_such_unit")
	attack_leader.item_selected.emit(attack_leader.selected)
	var status := invalid.find_child("TrialRosterStatus", true, false) as Label
	invalid.confirmed.emit()
	_check(invalid.get_ok_button().disabled and status.text.contains("隊長が見つかりません")
		and editor.launches.size() == expected_count, "存在しない兵種は理由を表示して開始しない")
	invalid.canceled.emit()
	await process_frame

	var rectangle: Rect2i = editor.map.deploy[0].rect
	editor.map.deploy[0].rect = Rect2i(rectangle.position, Vector2i.ONE)
	var crowded := await _open_from_map_menu(editor)
	_select(crowded, "TrialAttackDirection", "east")
	status = crowded.find_child("TrialRosterStatus", true, false) as Label
	crowded.confirmed.emit()
	_check(crowded.get_ok_button().disabled and status.text.contains("攻めの配置先に空きが足りません")
		and editor.launches.size() == expected_count, "配置区域の空き不足は側と使えるマス数を知らせて開始しない")
	crowded.canceled.emit()
	editor.map.deploy[0].rect = rectangle
	await process_frame

	var malformed := {"attack_dir": "east", "teams": [
		{"leader": "soldier", "troop": "soldier", "count": 1.5},
		{"leader": "soldier", "troop": "soldier", "count": 3}]}
	_check(Loader.test_battle_stage(malformed, Loader.units_for({})).problem.contains("整数"),
		"外から入った小数の兵数も受け入れない")
	_check(editor.map_for_save() == initial and not editor.map_for_save().has(Loader.TEST_BATTLE_SETUP_KEY),
		"編成を試しても地図の書き出し内容に編成が入らない")
	editor.set_mode("gimmick")
	await process_frame
	var legacy_band := editor.find_child("TestBattleRoster", true, false) as Button
	if _check(legacy_band != null and legacy_band.is_visible_in_tree(), "ギミックの帯にも編成を開く入口がある"):
		legacy_band.pressed.emit()
		await process_frame
		var from_band := editor.find_child("TestBattleSetup", true, false) as ConfirmationDialog
		_check(from_band != null and from_band.visible, "ギミックの帯から同じ編成画面を開く")
		if from_band != null:
			from_band.canceled.emit()
			await process_frame
	var immediate := editor.find_child("TestBattle", true, false) as Button
	immediate.pressed.emit()
	if _check(editor.launches.size() == expected_count + 1, "編成試戦の後も即時試戦を使える"):
		_child(editor.launches[-1], 8, "legacy")


func _select(dialog: ConfirmationDialog, node_name: String, value: String) -> bool:
	var button := dialog.find_child(node_name, true, false) as OptionButton
	if button == null:
		return false
	for index in button.item_count:
		if button.get_item_metadata(index) == value:
			button.select(index)
			button.item_selected.emit(index)
			return true
	return false


func _token(args: PackedStringArray) -> String:
	for argument: String in args:
		if argument.begins_with("editor_preview="):
			return argument.trim_prefix("editor_preview=")
	return ""


func _child(args: PackedStringArray, expected: int, trial: String) -> void:
	var command := PackedStringArray(["--headless", "--script", "res://tests/editor_map_test_battle_roster.gd", "--quit-after", "170"])
	for argument in args:
		if argument != "res://scenes/main.tscn":
			command.append(argument)
	command.append("roster_count=%d" % expected)
	command.append("roster_case=" + trial)
	var output := []
	var code := OS.execute(OS.get_executable_path(), command, output, true)
	var log := "".join(output)
	_check(code == 0 and log.contains("trial_roster_result=pass") and not log.contains("SCRIPT ERROR"), "通常の試験戦闘で%d人を読み込む" % expected)
	if code != 0 or not log.contains("trial_roster_result=pass") or log.contains("SCRIPT ERROR"):
		print(log)
	else:
		for line: String in log.split("\n"):
			if line.begins_with("trial_teams="):
				print(line.strip_edges())


func _run_battle() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	var expected := 0
	var configured := false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("roster_count="):
			expected = int(argument.trim_prefix("roster_count="))
		elif argument == "roster_case=configured":
			configured = true
	var sim = game.sim
	var formation := Vector2i.ZERO
	for team in 2:
		var slot: int = sim.stage_squad_ids[team]
		if slot >= 0 and sim.squad_team[slot] == team:
			formation[team] = sim.squad_members[slot].size()
	_check(formation.x + formation.y == expected and formation.x > 0 and formation.y > 0, "両陣営の実際の人数")
	_check(not game.data.map.has(Loader.TEST_BATTLE_SETUP_KEY), "読み込んだ地図に一時編成を残さない")
	if configured:
		var attack: int = sim.stage_squad_ids[0]
		var defend: int = sim.stage_squad_ids[1]
		var lead_attack: int = sim.squad_leader[attack]
		var lead_defend: int = sim.squad_leader[defend]
		_check(formation == Vector2i(10, expected - 10), "画面で決めた攻守の人数")
		_check(ATTACK.has_point(Vector2i(sim.pos[lead_attack].floor())) and DEFEND.has_point(Vector2i(sim.pos[lead_defend].floor())),
			"選んだ東側攻め口と守り側の配置区域")
		_check(sim.type_ids[sim.utype[lead_attack]] == "archer" and sim.type_ids[sim.utype[lead_defend]] == "soldier"
			and sim.type_ids[sim.utype[sim.squad_members[attack][1]]] == "soldier"
			and sim.type_ids[sim.utype[sim.squad_members[defend][1]]] == "archer", "画面どおりの隊長と兵種を両陣営に配置")
		_check(game.data.stage.sides["0"].dir == "east" and not sim.gimmicks._pending.is_empty(),
			"進入方向と橋の開始条件を読み込む")
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		var bridge: Dictionary = sim.map.object_by_event_name("試戦の木橋")
		var footing: Vector2i = sim.gimmicks._count_units(AREA, bridge, {})[2]
		_check(footing == formation, "橋の足場に実際に立った人数を両軍で照合")
		var fired := 0
		for tick in 22:
			sim.step()
			for entry: Dictionary in sim.gimmicks.gimmicks:
				if entry.data.name == EVENT and entry.start == sim.tick:
					fired += 1
		_check(fired == (1 if expected == 20 else 0), "橋は19人で始まらず20人で一度だけ始まる")
		print("trial_teams=%s,%s trial_footing=%s,%s trial_fires=%d" % [formation.x, formation.y, footing.x, footing.y, fired])
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await process_frame
	_finish()


func _check(condition: bool, title: String) -> bool:
	print(("OK " if condition else "NG ") + title)
	if condition:
		passed += 1
	else:
		failed += 1
	return condition


func _finish() -> void:
	print("戦闘の読み込み確認　成功 %d、失敗 %d" % [passed, failed])
	print("trial_roster_result=" + ("pass" if failed == 0 else "fail"))
	quit(int(failed > 0))
