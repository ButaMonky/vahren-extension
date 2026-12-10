# 独自の作品を戦略画面から出撃させ、増援の指示と途中保存を一続きで確かめる。
extends SceneTree

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const WORK := "res://data/strategy/north_ferry_hold/scenario.json"
var passed := 0
var failed := 0
var impacts := 0


# オートロードの準備後に通常の戦略画面を開く。
func _initialize() -> void:
	_run.call_deferred()


# 通常の出撃・セーブ・ロードによる通し試験。
func _run() -> void:
	if await _author():
		await _play()
	print("北の渡し場 成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 保存済みの台本を二画面で開き、発技の指定を編集して別名保存する。
func _author() -> bool:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await process_frame
	var field := WORK.get_base_dir().path_join("assets/ferry.json")
	editor._open_dict(Loader.load_json(field))
	editor.set_mode("gimmick")
	var split_state := {"enabled": true, "active": "iso", "linked": false, "ratio": 0.5,
		"centers": {"top": Vector2(12, 8), "iso": Vector2(12, 8)},
		"zooms": {"top": 1.3, "iso": 1.1}}
	editor.split_view.restore(split_state)
	editor.minimap.hide()
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select(2)
	tool.seek(2.4)
	var target := tool._props.find_child("GimmickTrack_target", true, false) as LineEdit
	var ok := _check(editor.split_view.enabled and tool.tracks().size() == 4
		and target != null and target.text == "kai", "真上と斜めで台本4行と指定した相手を表示")
	if ok:
		target.text = "ao"
		target.text_submitted.emit("ao")
		_check(tool.tracks()[2].target == "ao", "作者画面で発技の相手を選び直す")
		target.text = "kai"
		target.text_submitted.emit("kai")
		var path := "user://north-ferry-author-check.work.json"
		if _check(editor._save(path), "編集中の台本を別名で保存"):
			var reopened: int = editor._read_tab(path, false)
			_check(reopened >= 0 and tool.tracks().size() == 4 and tool.tracks()[2].target == "kai",
				"保存した作業地図を開き直し、発技の相手が残る")
		editor.split_view.restore(split_state)
		tool.select(2)
		var screenshot := OS.get_environment("VAHREN_NORTH_FERRY_CAPTURE")
		if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(screenshot) == OK, "二画面の記録を保存")
	editor.queue_free()
	await process_frame
	return ok


# 通常の出撃から、時間切れ後に生存者を戦略へ引き渡す。
func _play() -> void:
	var doc := Authoring.new()
	if not _check(doc.open(WORK) == OK, "作品と地図を開く " + doc.problem):
		return
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game._workshop_scenario = doc.data
	game._workshop_portable_work = Assets.portable_identity(ProjectSettings.globalize_path(WORK))
	game._start_new("ferrymen")
	var attack: Dictionary = game.core.make_attack(["mio", "nagi"], "yard")
	if not _check(not attack.is_empty(), "出撃元から前衛と増援を編成"):
		return
	game._open_battle_dialog(attack, "attack", false)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "戦略画面の出撃ボタンから通常戦闘へ"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = true
	var stage: Dictionary = battle.data.stage
	var reserve: int = stage._owners.find("nagi")
	var target: int = stage._owners.find("kai")
	var decoy: int = stage._owners.find("ao")
	if not _check(reserve >= 0 and target >= 0 and decoy >= 0 and battle.sim.pending_reserve("nagi"),
			"本人は当初未出場で、守り側に標的と囮がいる"):
		return
	_advance(battle, 29)
	battle = await _reopen(battle, "到着前")
	if battle == null:
		return
	_advance(battle, 30)
	var squad: int = battle.sim.stage_squad_ids[reserve]
	if not _check(squad >= 0 and not battle.sim.pending_reserve("nagi")
			and battle.sim.pos[battle.sim.squad_members[squad][0]].distance_to(Vector2(7.5, 7.5)) < 0.6,
			"北口に本人が一度だけ出場"):
		return
	_advance(battle, 40)
	_check(battle.sim.squad_goal[squad].is_equal_approx(Vector2(10.5, 7.5)), "到着した同じ部隊が見張り台を目指す")
	var units: int = battle.sim.n
	_advance(battle, 72)
	if not _check(not battle.sim.native.get_projectile_volleys().is_empty(), "指定した作品の技が溜めに入る"):
		return
	battle = await _reopen(battle, "溜め中")
	if battle == null:
		return
	_advance(battle, 86)
	if not _check(not battle.sim.native.get_homing_shots().is_empty(), "溜めを再開すると灯火の矢が飛ぶ"):
		return
	battle = await _reopen(battle, "飛翔中")
	if battle == null:
		return
	_advance(battle, 160)
	var mark: int = battle.sim.effect_ids.find("ferry_mark")
	_check(mark >= 0 and _marked(battle, target, mark) and not _marked(battle, decoy, mark),
		"指定したカイだけに命中Luaの印が付く")
	_check(battle.sim.n == units and battle.sim.stage_squad_ids[reserve] == squad
		and battle.sim.native.get_homing_shots().is_empty(), "再開後も二重出場や残った弾がない")
	_check(battle.sim.winner == -1 and battle.sim.time_limit_ticks() == 210
		and "残り 0:02" in battle.hud.text, "延長を一度だけ適用し、もとの期限後も戦闘画面が続く")
	_advance(battle, 210)
	_check(impacts == 1, "飛翔中から再開しても技の命中は1回だけ")
	if not _check(battle.sim.tick == 210 and battle.sim.winner == 2
			and battle.end_label.visible and "守り側の勝ち" in battle.end_label.text,
			"延長後に時間切れとなり、守り側の勝ちを表示"):
		return
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await scene_changed
	var returned := current_scene
	var core = returned.core
	_check(core.bases.yard.owner == "partners" and core.persons.nagi.base == "shed"
		and core.persons.nagi.acted and core.persons.mio.base == "shed", "Enterで生存者が出撃元へ戻り、守備側は拠点を維持")
	var bridge := root.get_node("Bridge")
	_check(not bridge.save_info(0).contains("戦闘中"), "帰還後に古い戦闘中セーブを消化する")


# 戦闘を止めたまま、製品の更新処理だけを指定した刻みまで回す。
func _advance(battle: Node, until: int) -> void:
	battle.paused = false
	while battle.sim.tick < until and battle.sim.winner == -1:
		battle._process(battle.sim.dt)
		var raw: PackedFloat32Array = battle.sim.native.get_events()
		for i in range(0, raw.size(), 5):
			if int(raw[i]) == 0:
				impacts += 1
	battle.paused = true


# 戦闘画面で中断し、タイトルの通常ロードから同じ刻みを開く。
func _reopen(battle: Node, phase: String) -> Node:
	var tick: int = battle.sim.tick
	var checksum: String = str(battle.sim.checksum())
	if not _check(_press(battle, "保存してタイトルへ"), phase + "に保存して中断"):
		return null
	var bridge := root.get_node("Bridge")
	if not _check(bridge.save_info(0).contains("戦闘中"),
			phase + "の戦闘中セーブを書き込む"):
		return null
	await scene_changed
	current_scene._load_slot(0)
	if not _check(bridge.load_problem.is_empty() and not bridge.restored_battle.is_empty(),
			phase + "から通常ロード " + bridge.load_problem):
		return null
	await scene_changed
	var reopened := current_scene
	reopened.set_process(false)
	reopened.paused = true
	if not _check(reopened.sim.tick == tick and str(reopened.sim.checksum()) == checksum,
			phase + "の戦闘状態が一致"):
		return null
	return reopened


# 本人の効果欄から命中Luaが付けた印を読む。
func _marked(battle: Node, slot: int, mark: int) -> bool:
	var squad: int = battle.sim.stage_squad_ids[slot]
	var leader: int = battle.sim.squad_members[squad][0]
	var effects: PackedInt32Array = battle.sim.native.get_unit_effects(leader)
	for index in range(0, effects.size(), 3):
		if effects[index] == mark:
			return true
	return false


# 画面上のボタンの信号で本来の処理を起動する。
func _press(parent: Node, label: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return false


# 成功と失敗を実行器へ返す。
func _check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
		print("OK ", label)
	else:
		failed += 1
		print("NG ", label)
	return condition
