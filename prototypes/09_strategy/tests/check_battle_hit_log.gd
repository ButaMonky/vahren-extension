# 作者が通常戦闘で開く技の命中ログを、実際の命中通知と照合する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
	var stage := _author_trial()
	if stage.is_empty():
		quit(1)
		return
	await process_frame
	var bridge := root.get_node("Bridge")
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	if "--bench-off" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _measure(game, null)
	else:
		var sim = game.sim
		_check(game.find_child("BattleHitLog", true, false) == null and not sim.want_events, "初期状態ではログを作らない")
		_key(KEY_F8)
		var panel: Control = game.find_child("BattleHitLog", true, false)
		if _check(panel != null and panel.is_visible_in_tree(), "通常戦闘でF8からログを開く"):
			await _observe(game, panel)
	bridge.battle_request.clear()
	bridge.core = null
	for player: AudioStreamPlayer in root.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await create_timer(0.25).timeout
	print("戦闘の命中ログ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 作品の制作画面で連鎖弾を追加して割り当て、再読込した技を実戦の出撃情報に渡す。
func _author_trial() -> Dictionary:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	editor._open_combat_skills("pilot")
	var dialog: AcceptDialog = editor.get_child(-1)
	var add: Button = dialog.find_child("SkillAddMenu", true, false)
	add.pressed.emit()
	if not _check(_press(dialog, "連鎖弾を追加"), "技の作者画面から連鎖弾を作る"):
		return {}
	var id: String = dialog._active
	var title: LineEdit = dialog.find_child("SkillName", true, false)
	title.text = "水路の連鎖"
	title.text_changed.emit(title.text)
	var reach: SpinBox = dialog.find_child("SkillReach", true, false)
	reach.value = 10.0
	var on_hit: OptionButton = dialog.find_child("SkillOnHitEffect", true, false)
	for option in on_hit.item_count:
		if on_hit.get_item_metadata(option) == "poison":
			on_hit.select(option)
			on_hit.item_selected.emit(option)
			break
	if not _check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].battle_skill == id,
			"イサへ作者の技を割り当てる"):
		return {}
	editor.doc.data.battle_skills["call_help"] = Skill.summon_wave("橋頭の援軍", "soldier")
	editor.doc.data.battle_skills.call_help.reach = 10.0
	editor.doc.data.persons[1].battle_skill = "call_help"
	var file := "user://hit-log-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var restored := editor.doc.save(file) == OK and saved.open(file) == OK
	DirAccess.remove_absolute(file)
	dialog.hide()
	editor.queue_free()
	if not _check(restored and saved.data.battle_skills[id].on_hit_effect == "poison", "保存した技と命中効果を読み直す"):
		return {}
	var core = Strategy.make_core(saved.data)
	core.new_game(651)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 651
	var stage := Battle.build_stage(core, attack, "attack")
	# 同時に複数の技が届くよう、既存試戦の近距離の配置を使う。
	var trial: Dictionary = Loader.load_json("res://data/stage_motion.json")
	var coords: Array = trial.squads
	for i in stage.squads.size():
		var pos: Dictionary = coords[int(stage.squads[i].team)]
		stage.squads[i].x = pos.x
		stage.squads[i].y = pos.y + (2 if i == 1 else 0)
		stage.squads[i].facing = pos.facing
		stage.squads[i].troops = [{"type": "soldier", "count": 5}] if i == 2 else []
	var bridge := root.get_node("Bridge")
	bridge.core = core
	bridge.battle_request = {"stage": stage, "attack": attack}
	return stage


func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label and not button.disabled and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false


func _observe(game: Node, panel: Control) -> void:
	var sim = game.sim
	sim.want_events = true
	var targets := {}
	var caller := false
	var spawned := false
	var periodic := false
	var delivered := false
	for i in 240:
		game._process(sim.dt)
		var raw: PackedFloat32Array = sim.native.get_events()
		for k in range(0, raw.size(), 5):
			var source := int(raw[k + 1])
			var target := int(raw[k + 2])
			var target_text := "#%d" % target
			for row: PackedStringArray in panel._history:
				if int(row[0]) != sim.tick or not row[3].ends_with(target_text):
					continue
				if int(raw[k]) == 0 and row[4] == "%+.2f" % -raw[k + 4]:
					if row[1] == "水路の連鎖 [chain_1]" and row[2] == "イサ #%d" % source:
						targets[target] = true
						delivered = delivered or sim.events.any(func(e: Dictionary): return e.type == "hit" and e.to == target)
					if sim.summon_sources[source] >= 0 and row[2].contains("召喚元 マレ #") and row[2].contains("橋頭の援軍"):
						caller = true
				if int(raw[k]) == 4 and row[1] == "状態効果（合計）" and row[2] == "記録なし" and row[4] == "%+.2f" % raw[k + 4]:
					periodic = true
		for row: PackedStringArray in panel._history:
			if row[1] == "召喚・橋頭の援軍 [call_help]" and row[2].begins_with("マレ #"):
				spawned = true
	_check(targets.size() >= 2, "作者の連鎖技について、同じ発動者から異なる対象への実命中を刻みと威力で照合")
	_check(spawned and caller, "召喚した刻み、追加された兵とその攻撃の呼び手を照合")
	_check(periodic, "周期ダメージは実際の刻み・対象・合計量を持ち、発生元を推定しない")
	_check(delivered and sim.want_events, "併用中の命中通知を横取りしない")
	var hash_on: String = sim.checksum()
	var count: int = panel._history.size()
	panel.record(sim)
	_check(panel._history.size() == count, "同じ刻みに重複記録しない")
	var search: LineEdit = panel.find_child("HitLogFilter", true, false)
	search.grab_focus()
	var before: Vector2 = game.camera.position
	Input.action_press("ui_right")
	game.paused = true
	game._process(sim.dt)
	Input.action_release("ui_right")
	_check(game.camera.position == before, "検索欄で右矢印を使っても戦場のカメラを動かさない")
	game.paused = false
	search.text = "水路の連鎖"
	search.text_changed.emit(search.text)
	var table: Tree = panel.find_child("HitLogRows", true, false)
	var root_item := table.get_root()
	var filtered := root_item.get_child_count() > 0
	for item: TreeItem in root_item.get_children():
		filtered = filtered and item.get_text(1).begins_with(search.text)
	_check(filtered, "混戦の表を試した技に絞り込める")
	search.clear()
	search.text_changed.emit("")
	var capture := OS.get_environment("VAHREN_HIT_LOG_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		_check(shot.get_size() == Vector2i(1920, 1080) and shot.save_png(capture) == OK, "1920×1080の戦闘画面を保存")
	_key(KEY_F8)
	_check(not panel.visible and sim.want_events, "閉じても元の購読設定を保つ")
	_key(KEY_F8)
	_check(panel._history.size() == count, "同じ戦闘の履歴を閉じて再び開ける")
	_key(KEY_F8)
	game._restart(651)
	for i in 240:
		game._process(game.sim.dt)
	_check(game.sim.checksum() == hash_on and panel._history.size() == count, "無効時には蓄積せず、同じ種で結果が一致する")
	_key(KEY_F8)
	_check(panel._history.is_empty(), "別の戦闘の番号と履歴を引き継がない")
	for i in panel.LIMIT + 5:
		panel._append(i, "試験", "発生元", "対象", "0")
	search.text_changed.emit("")
	root_item = table.get_root()
	_check(root_item.get_child_count() == panel.LIMIT and root_item.get_child(0).get_text(0) == str(panel.LIMIT + 4)
			and root_item.get_child(panel.LIMIT - 1).get_text(0) == "5", "上限を超えた分だけ古い通知を捨て、新しい順に表示")
	if "--bench" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _measure(game, panel)
	_check_followup_and_heal(game, panel)


# 追加効果、派生した設置、別の味方への回復を一つの混戦で区別する。
func _check_followup_and_heal(game: Node, panel: Control) -> void:
	var squads: Array = game.data.stage.squads
	var shot := Skill.homing_shot("灯火弾")
	shot.reach = 10.0
	shot.impact_splash = {"radius": 2.0, "power": 50.0}
	squads[0].leader_skill = shot
	squads[0].leader_impact_followup = {"field": Skill.ground_field("残り火"), "delay": 0.1}
	squads[1].leader_skill = Skill.ally_heal("手当て")
	game._restart(651)
	var sim = game.sim
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[0], "radius": 0.19,
			"dps": 100.0, "t0": 1, "t1": 9})
	for tick in 200:
		game._process(sim.dt)
	var observed := {}
	for row: PackedStringArray in panel._history:
		if row[1] == "危険区域（6刻み換算）" and row[2] == "記録なし":
			observed.hazard = true
		if row[2].begins_with("イサ #"):
			observed[row[1]] = true
		if row[1] == "手当て" and row[2].begins_with("マレ #") and row[3].begins_with("イサ #") and float(row[4]) > 0:
			observed.heal = true
	_check(observed.has("灯火弾") and observed.has("灯火弾（爆風）") and observed.has("灯火弾 → 残り火"),
			"直接命中・爆風・派生設置に別の技のIDを付けず、着弾からの効果を区別する")
	_check(observed.has("hazard"), "危険区域の通知は6刻み換算と表示する")
	_check(observed.has("heal"), "実際の回復で技・回復した人材・対象と増加量が分かる")


func _measure(game: Node, panel: Control) -> void:
	var modes := [false, true] if panel != null else [false]
	for enabled: bool in modes:
		if panel != null and panel.visible != enabled:
			_key(KEY_F8)
		game._restart(651)
		game.set_process(true)
		var intervals: Array[float] = []
		var calls: Array[float] = []
		var previous := Time.get_ticks_usec()
		for frame in 150:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if frame >= 30:
				intervals.append((now - previous) / 1000.0)
				calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			previous = now
		intervals.sort()
		calls.sort()
		print("命中ログ%s　120フレーム 中央 %.2fms、95%% %.2fms、描画呼出の中央値 %d" %
				["有効" if enabled else "無効", intervals[59], intervals[113], int(calls[59])])
		game.set_process(false)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		root.push_input(key, true)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
