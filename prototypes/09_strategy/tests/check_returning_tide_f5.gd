# 灯台城の通常戦闘を、F5とタイトルの保存枠から中断・再開する。
extends "res://tests/check_returning_tide_campaign.gd"

const PROFILE_PREFIX := "vahren-tide-f5-profile-"
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
var _slot := ""


# 通常のアプリデータにあるクイック枠を上書きしない。
func _run() -> void:
	var profile := OS.get_environment("VAHREN_TIDE_F5_PROFILE").replace(String.chr(92), "/").simplify_path().trim_suffix("/")
	var user_data := OS.get_user_data_dir().replace(String.chr(92), "/").simplify_path()
	var bridge := root.get_node("Bridge")
	_slot = bridge.save_path(0)
	if not _check(profile.get_file().begins_with(PROFILE_PREFIX)
			and user_data.to_lower().begins_with(profile.to_lower() + "/")
			and not FileAccess.file_exists(_slot), "試験専用の空の保存先だけを使用"):
		_finish()
		return
	await super._run()


# 野戦は従来の実戦を使い、城攻めにだけ実際の保存と読み込みを加える。
func _fight_and_return(game: Node, attack: Dictionary, stage: Dictionary, siege := false) -> Node:
	if not siege:
		return await super._fight_and_return(game, attack, stage, false)
	var bridge := root.get_node("Bridge")
	var direction: String = stage.sides["0"].dir
	var before := _war_state(game.core, attack)
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "%s：城攻めの通常戦闘へ入る" % direction):
		return null
	var battle := await _wait_scene(game, BATTLE_SCENE)
	if battle == null:
		return null
	battle.paused = true
	var sim = battle.sim
	sim.set_auto(0, true)
	var gate := _entry_gate(battle, direction)
	if not _check(not gate.is_empty(), "%s：攻め口の門を選ぶ" % direction):
		return null
	while sim.winner == -1 and sim.tick < 5000 and is_equal_approx(sim.hp[gate.unit], sim.max_hp[gate.unit]):
		sim.step()
	var tick: int = sim.tick
	var health: float = sim.hp[gate.unit]
	var bytes: PackedByteArray = sim.capture_checkpoint()
	if not _check(sim.winner == -1 and health > 0.0 and health < sim.max_hp[gate.unit]
			and not bytes.is_empty(), "%s：門を傷めた進行中の攻城から保存" % direction):
		return null
	_send_key(KEY_F5)
	await process_frame
	# 試遊（作者画面からの通し）では保存先が試遊用に分かれるので、F5 の時点の枠を読み直す。
	_slot = bridge.save_path(0)
	_check(bridge.trial_play and _slot.begins_with(bridge.TRIAL_SAVE_DIR), "%s：試遊の F5 は試遊用の保存枠に書く" % direction)
	var saved: Dictionary = Loader.load_json(_slot)
	var active: Dictionary = saved.get("active_battle", {})
	if not _check(int(active.get("tick", -1)) == tick and active.get("attack", {}).get("to") == "tide_keep"
			and Marshalls.base64_to_raw(String(active.get("checkpoint", ""))) == bytes,
			"%s：実際のF5でクイック枠に同じ戦闘記録を書き込む" % direction):
		return null
	if not _check(_press(battle, "保存してタイトルへ"), "%s：保存してタイトルへ戻る" % direction):
		return null
	var title := await _wait_scene(battle, STRATEGY_SCENE)
	if title == null:
		return null
	if not _check(bridge.core == null and _press(title.dialog, "続きから（ロード）")
			and _press(title.dialog, "すばやく 0", true), "%s：通常タイトルの保存枠を選ぶ" % direction):
		return null
	battle = await _wait_scene(title, BATTLE_SCENE)
	if battle == null:
		return null
	sim = battle.sim
	gate = _entry_gate(battle, direction)
	if not _check(not gate.is_empty() and battle.paused and sim.tick == tick
			and sim.capture_checkpoint() == bytes and is_equal_approx(sim.hp[gate.unit], health)
			and bridge.battle_request.stage.map == SIEGE and bridge.battle_request.stage.sides["0"].dir == direction
			and _war_state(bridge.core, attack) == before, "%s：門、部隊、浮上後の戦略状態を同じ枠から復元" % direction):
		return null
	var broken := -1
	var entered := -1
	while sim.winner == -1 and sim.tick < 9000:
		sim.step()
		if broken < 0 and gate.state == "broken":
			broken = sim.tick
		if entered < 0:
			for side: int in attack.attackers.size():
				var leader: int = sim.squad_leader[sim.stage_squad_ids[side]]
				if sim.alive[leader] == 1 and KEEP_COURT.has_point(sim.pos[leader]):
					entered = sim.tick
	if not _check(sim.winner == 0 and broken > tick and entered >= broken,
			"%s：再開後に門を壊して中庭へ入り、決着する" % direction):
		return null
	print("%s：F5 %d 門 %.1f、破損 %d、入城 %d、勝利 %d" % [direction, tick, health, broken, entered, sim.tick])
	_send_key(KEY_ENTER)
	var returned := await _wait_scene(battle, STRATEGY_SCENE)
	if returned == null:
		return null
	returned.set_process(false)
	saved = Loader.load_json(_slot)
	var result := _war_state(bridge.core, attack)
	if not _check(not saved.has("active_battle") and saved.get("story", {}).get("battle_won", false)
			and result.owner == attack.attacker, "%s：同じF5枠が勝利後の戦略保存に進む" % direction):
		return null
	bridge.core = null
	change_scene_to_file(STRATEGY_SCENE)
	title = await _wait_scene(returned, STRATEGY_SCENE)
	if title == null:
		return null
	title.set_process(false)
	if not _check(_press(title.dialog, "続きから（ロード）") and _press(title.dialog, "すばやく 0", true)
			and _war_state(bridge.core, attack) == result,
			"%s：決着したF5枠を開いても領有、兵、経験値が重複しない" % direction):
		return null
	return title


func _war_state(core, attack: Dictionary) -> Dictionary:
	var people := {}
	for id: String in attack.attackers:
		var person: Dictionary = core.persons[id]
		people[id] = [person.base, int(person.troops), int(person.exp), int(person.level)]
	return {"owner": core.bases.tide_keep.owner, "faction": core.player_faction(),
		"from": core.bases.tide_keep.get("revealed_from"), "leader": core.faction("shore_watch").leader_person,
		"ren": core.persons.ren.faction, "people": people}


func _entry_gate(battle: Node, direction: String) -> Dictionary:
	var sim = battle.sim
	var column := 22 if direction == "west" else 46
	for row: Dictionary in sim.structures.list:
		if row.ob.id == "gate_wood" and floori(sim.pos[row.unit].x) == column:
			return row
	return {}


func _wait_scene(previous: Node, path: String) -> Node:
	var previous_id := previous.get_instance_id()
	for frame: int in 30:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.get_instance_id() != previous_id and current_scene.scene_file_path == path:
			return current_scene
	var bridge := root.get_node("Bridge")
	_check(false, "場面が切り替わらない　%s　%s" % [path, bridge.load_problem])
	return null


func _send_key(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key, true)
