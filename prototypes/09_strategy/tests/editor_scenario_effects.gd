# 戦略シナリオに状態効果と耐性を作り、作品を移動した後の通常戦闘で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const LEGACY := "res://data/strategy/city_workshop.json"
const EFFECT := "ashen_mist"
const RESIST := "ashen"
const TARGET := "workshop_city"
const VULNERABLE := "marshal"
const RESISTANT := "keeper"
const ATTACKER := "pilot"
const WORLD_FILE := "シナリオ.json"

var _passed := 0
var _failed := 0
var _scratch := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	_scratch = "user://scenario-effects-%d/" % Time.get_ticks_usec()
	var origin := _scratch.path_join("original")
	var offline := _scratch.path_join("offline")
	var moved := _scratch.path_join("moved")
	DirAccess.make_dir_recursive_absolute(origin)
	var external_map := ProjectSettings.globalize_path(origin.path_join("map.json"))
	var stock_checksum := FileAccess.get_sha256("res://data/effects.json")
	var editor := Editor.new()
	editor.initial_data = _fixture(external_map)
	if not _check(FileAccess.file_exists(external_map), "外部の戦闘用地図を一時フォルダーに作る"):
		_finish()
		return
	root.add_child(editor)
	if await _author(editor):
		var reopened := _relocate(editor, origin, offline, moved)
		if not reopened.is_empty():
			var stage := _strategy_stage(reopened)
			editor.queue_free()
			await process_frame
			if not stage.is_empty() and "--author-only" not in OS.get_cmdline_user_args():
				await _battle(stage)
	var old := Editor.Document.new()
	_check(FileAccess.get_sha256("res://data/effects.json") == stock_checksum and old.open(LEGACY) == OK
		and not old.data.has("effect_defs"), "本体の効果と従来のシナリオはそのまま使える")
	if is_instance_valid(editor):
		editor.queue_free()
		await process_frame
	_finish()


# 既存の戦略地図に、条件をそろえた小さな戦闘だけを用意する。効果や耐性は画面から作る。
func _fixture(external_map: String) -> Dictionary:
	var world: Dictionary = Data.load_json(LEGACY)
	world.name = "灰霧の試作"
	world.bases[1].maps = {"default": external_map}
	world.bases[1].erase("battle_gimmicks")
	for person: Dictionary in world.persons:
		if person.id == VULNERABLE:
			person.base = TARGET
			person.faction = "wild"
			person.leader = "knight"
		if person.id in [ATTACKER, VULNERABLE, RESISTANT]:
			person.troops = 0
	var terrain: Dictionary = {
		"format": "vahren-map", "version": 2, "name": "灰霧の試験用地図", "size": [24, 16],
		"terrain_palette": {"g": "grass"}, "terrain": [], "height": [],
		"objects": [], "gimmicks": [], "zones": [],
		"deploy": [
			{"name": "攻めの場所", "role": "attack", "dir": "west", "rect": [[5, 7], [5, 7]], "hold": true},
			{"name": "守りの奥", "role": "defend", "rect": [[10, 6], [10, 6]], "hold": true},
			{"name": "守りの手前", "role": "defend", "rect": [[10, 8], [10, 8]], "hold": true}],
	}
	for y in 16:
		terrain.terrain.append("g".repeat(24))
		terrain.height.append("04".repeat(24))
	var file := FileAccess.open(external_map, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(terrain))
		file.close()
	return world


# 効果・技・兵種は、通常の三つの制作画面で編集する。
func _author(editor: Editor) -> bool:
	if not _check(_press(editor, "効果を作る…"), "戦略の道具から作品の効果を作る画面を開く"):
		return false
	var effects := _last_dialog(editor)
	var id := _field(effects, "ScenarioEffectId") as LineEdit
	var add := _field(effects, "ScenarioEffectAdd") as Button
	if not _check(id != null and add != null, "効果のIDを入力して追加できる"):
		return false
	id.text = EFFECT
	add.pressed.emit()
	var name_field := _field(effects, "ScenarioEffect_name") as LineEdit
	var duration := _field(effects, "ScenarioEffect_duration_sec") as SpinBox
	var damage_kind := _field(effects, "ScenarioEffect_hp_kind") as OptionButton
	var damage := _field(effects, "ScenarioEffect_hp_amount") as SpinBox
	var period := _field(effects, "ScenarioEffect_period_sec") as SpinBox
	var resist := _field(effects, "ScenarioEffect_resist") as LineEdit
	if not _check(name_field != null and duration != null and damage != null and damage_kind != null and period != null and resist != null,
			"選択した効果の名前・持続・間隔・体力・耐性を編集する"):
		return false
	_submit(name_field, "灰霧")
	_submit(resist, RESIST)
	duration.value = 3.0
	period.value = 1.0
	damage_kind.select(1)
	damage_kind.item_selected.emit(1)
	damage.value = 8.0
	if not _check(editor._dirty and editor.doc.data.get("effect_defs", {}).has(EFFECT),
			"作品内の効果を追加すると未保存として扱う"):
		return false
	var capture := OS.get_environment("VAHREN_EFFECT_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(effects.get_texture().get_image().save_png(capture) == OK, "効果の制作画面を写す")
	_close(effects)
	if not _check(_press(editor, "技を作る…"), "戦闘の技を作る画面を開く"):
		return false
	var skill_window := _last_dialog(editor)
	if not _check(_press(skill_window, "範囲技を追加"), "二人に同時に当たる範囲技を追加する"):
		return false
	var options := _field(skill_window, "SkillOnHitEffect") as OptionButton
	if not _check(_select(options, EFFECT) and options.get_item_text(options.selected) == "灰霧"
			and _press(skill_window, "選んだ人材に割り当てる"), "自作の灰霧を命中時の効果に選び隊長へ割り当てる"):
		return false
	(_field(skill_window, "SkillReach") as SpinBox).value = 7.0
	(_field(skill_window, "SkillRadius") as SpinBox).value = 3.5
	_close(skill_window)
	if not _check(_press(editor, "効果を作る…"), "作った灰霧を効果一覧で開き直せる"):
		return false
	var revisited := _last_dialog(editor)
	var remove := _field(revisited, "ScenarioEffectRemove") as Button
	var notice := _field(revisited, "ScenarioEffectStatus") as Label
	if not _check(remove != null and notice != null, "効果一覧に削除と通知の欄がある"):
		return false
	remove.pressed.emit()
	_check(notice.text.contains("使われています") and editor.doc.data.effect_defs.has(EFFECT),
		"技で参照中の効果を消さず、使っている技を知らせる")
	var used_duration := _field(revisited, "ScenarioEffect_duration_sec") as SpinBox
	used_duration.value = 0.0
	_check(notice.text.contains("続く秒を0") and is_equal_approx(used_duration.value, 3.0) and
		is_equal_approx(float(editor.doc.data.effect_defs[EFFECT].duration_sec), 3.0),
		"技で参照中の効果は時間を0にせず、入力前の値に戻す")
	_close(revisited)
	if not _check(_press(editor, "兵種と配属…"), "兵種と配属の画面を開く"):
		return false
	var roster := _last_dialog(editor)
	var kinds := _field(roster, "UnitRosterKind") as ItemList
	if not _check(_select(kinds, "knight"), "元の騎士を選ぶ"):
		return false
	var stock := _field(roster, "RosterResistance_" + RESIST) as SpinBox
	_check(stock != null and not stock.editable, "本体の騎士の耐性は閲覧専用")
	var duplicate := _field(roster, "UnitRosterDuplicate") as Button
	if not _check(duplicate != null and not duplicate.disabled, "騎士を作品内の兵種に複製できる"):
		return false
	duplicate.pressed.emit()
	var type: String = kinds.get_item_metadata(kinds.get_selected_items()[0])
	var resistance := _field(roster, "RosterResistance_" + RESIST) as SpinBox
	if not _check(resistance != null and resistance.editable, "複製した騎士で灰霧への耐性を編集できる"):
		return false
	resistance.value = 50.0
	var people := _field(roster, "RosterPerson") as OptionButton
	var leader := _field(roster, "RosterLeader") as OptionButton
	if not _check(_select(people, RESISTANT) and _select(leader, type)
			and is_equal_approx(float(editor.doc.data.unit_defs[type].resist[RESIST]), 0.5),
			"50%の耐性は0.5として保存し、番兵長だけに配属できる"):
		return false
	_close(roster)
	return true


# 保存と持ち運びの通常ボタンで作品を書き、元の地図を見えなくしてから開き直す。
func _relocate(editor: Editor, origin: String, offline: String, moved: String) -> Dictionary:
	var plain := ProjectSettings.globalize_path(_scratch.path_join("draft.json"))
	if not _check(_press(editor, "名前を付けて保存…"), "通常の保存を開く"):
		return {}
	var save := _file_dialog(editor, FileDialog.FILE_MODE_SAVE_FILE)
	if save == null:
		_check(false, "保存先の窓が出る")
		return {}
	save.hide()
	save.file_selected.emit(plain)
	if not _check(FileAccess.file_exists(plain) and not editor._dirty, "作品の下書きを保存し未保存表示を消す"):
		return {}
	if not _check(_press(editor, "作品を書き出す…"), "持ち運べる作品の書き出しを開く"):
		return {}
	var export := _file_dialog(editor, FileDialog.FILE_MODE_OPEN_DIR)
	if export == null:
		_check(false, "書き出し先の窓が出る")
		return {}
	export.hide()
	export.dir_selected.emit(ProjectSettings.globalize_path(_scratch))
	var package := _scratch.path_join("作品-灰霧の試作")
	if not _check(FileAccess.file_exists(package.path_join(WORLD_FILE))
			and DirAccess.rename_absolute(package, moved) == OK
			and DirAccess.rename_absolute(origin, offline) == OK
			and not DirAccess.dir_exists_absolute(origin), "外部地図の元を隠し、作品フォルダーを別の場所へ移す"):
		return {}
	if not _check(_press(editor, "開く…"), "通常の開くボタンから移動した作品を選ぶ"):
		return {}
	var open := _file_dialog(editor, FileDialog.FILE_MODE_OPEN_FILE)
	if open == null:
		_check(false, "開くファイルの窓が出る")
		return {}
	open.hide()
	open.file_selected.emit(ProjectSettings.globalize_path(moved.path_join(WORLD_FILE)))
	var world := editor.doc.data
	var map_path: String = world.bases[1].maps.default
	var effects: Dictionary = world.get("effect_defs", {})
	if not _check(map_path.begins_with(ProjectSettings.globalize_path(moved.path_join("assets")))
			and FileAccess.file_exists(map_path) and effects.has(EFFECT)
			and effects[EFFECT].resist == RESIST and is_equal_approx(float(effects[EFFECT].hp_per_period), -8.0),
			"移動先から外部の地図と作者が作った効果を読み直す"):
		return {}
	return world


# 保存後の出撃先と人材から通常のステージを組み、試験側で戦闘用の効果を書き足さない。
func _strategy_stage(world: Dictionary) -> Dictionary:
	var core = Strategy.make_core(world)
	core.new_game(4831)
	# 天気による演出を外し、作った効果だけを観測する。
	core.weather[core.bases[TARGET].region] = "clear"
	if not _check(core.can_attack([ATTACKER], TARGET).is_empty(), "保存した作品の道を使って実際に出撃できる"):
		return {}
	var attack: Dictionary = core.make_attack([ATTACKER], TARGET)
	var stage := StrategyBattle.build_stage(core, attack, "attack")
	if not _check(stage._owners == [ATTACKER, VULNERABLE, RESISTANT]
			and stage.squads[0].get("leader_skill", {}).get("on_hit_effect") == EFFECT
			and stage.squads[1].leader == "knight" and stage.squads[2].leader != "knight",
			"戦略の出撃処理が技と異なる耐性の二人を渡す"):
		return {}
	return stage


# 通常戦闘の直接攻撃と、実際に発生した周期ダメージを別々に観測する。
func _battle(stage: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	await process_frame
	var sim = game.sim
	if not _check(sim != null and sim.n == 3 and sim.effect_ids.has(EFFECT)
			and sim.native.has_method("get_unit_effects"), "通常戦闘に作者の灰霧と三人が登録される"):
		await _close_battle(game)
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var attacker: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var unguarded: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var guarded: int = sim.squad_leader[sim.stage_squad_ids[2]]
	var status: int = sim.effect_ids.find(EFFECT)
	var direct := {}
	var ticks := {}
	var both_affected := false
	var before_hit_clear := true
	for step in 360:
		sim.step()
		game.view.on_step()
		var raw: PackedFloat32Array = sim.native.get_events()
		for item in range(0, raw.size(), 5):
			var kind := int(raw[item])
			var from := int(raw[item + 1])
			var to := int(raw[item + 2])
			var amount := float(raw[item + 4])
			if kind == 0 and from == attacker and to in [unguarded, guarded] and not direct.has(to):
				direct[to] = amount
			elif kind == 4 and to in [unguarded, guarded] and not ticks.has(to):
				ticks[to] = amount
		var without: PackedInt32Array = sim.native.get_unit_effects(unguarded)
		var with: PackedInt32Array = sim.native.get_unit_effects(guarded)
		if direct.is_empty() and (not without.is_empty() or not with.is_empty()):
			before_hit_clear = false
		if without.size() == 3 and with.size() == 3 and without[0] == status and with[0] == status:
			both_affected = both_affected or (without[1] == 1 and with[1] == 1)
		if ticks.size() >= 2:
			break
	_check(direct.size() == 2 and direct.get(unguarded, 0.0) > 0 and direct.get(guarded, 0.0) > 0,
		"武器の直接ダメージは耐性の有無に関係なく二人に当たる")
	_check(before_hit_clear and both_affected, "命中する前は状態が無く、命中後に灰霧が二人に一度ずつ付く")
	_check(is_equal_approx(float(ticks.get(unguarded, 0.0)), -8.0)
		and is_equal_approx(float(ticks.get(guarded, 0.0)), -4.0),
		"保存した灰霧で周期ごとの体力が8減り、耐性50%なら4だけ減る")
	await _close_battle(game)


func _close_battle(game: Node) -> void:
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _press(parent: Node, caption: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == caption and not button.disabled:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, caption)


func _field(panel: Node, node_name: String) -> Node:
	return panel.find_child(node_name, true, false) if panel != null else null


func _submit(field: LineEdit, text: String) -> void:
	field.text = text
	field.text_submitted.emit(text)


func _select(picker: Control, id: String) -> bool:
	if picker == null:
		return false
	for i in picker.item_count:
		if picker.get_item_metadata(i) == id:
			picker.select(i)
			picker.item_selected.emit(i)
			return true
	return false


func _last_dialog(owner: Node) -> AcceptDialog:
	for i in range(owner.get_child_count() - 1, -1, -1):
		var child := owner.get_child(i) as AcceptDialog
		if child != null and child.visible and not child.is_queued_for_deletion():
			return child
	return null


func _file_dialog(owner: Node, mode: FileDialog.FileMode) -> FileDialog:
	for child: Node in owner.get_children():
		if child is FileDialog and child.file_mode == mode and not child.is_queued_for_deletion():
			return child
	return null


func _close(dialog: AcceptDialog) -> void:
	if dialog != null:
		dialog.hide()
		dialog.confirmed.emit()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok


# この試験の一時フォルダーに作った素材だけを片づける。
func _clean(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for subfolder in DirAccess.get_directories_at(folder):
		_clean(folder.path_join(subfolder))
	DirAccess.remove_absolute(folder)


func _finish() -> void:
	_clean(_scratch)
	print("作品の状態効果と耐性　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
