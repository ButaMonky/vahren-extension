# 橋を実際に置き換えた合図だけを、戦闘の前後のF5を経て章へ持ち帰る。
# 戦闘中の保存枠を使うので、必ず空の専用プロフィールで実行する。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const Map := preload("res://scripts/battle_map.gd")
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
const SIGNAL_ID := "橋の崩落"
const BRIDGE_NAME := "峠の木橋"
const MAP_CUE := "gimmicks/bridge-result-test.json"
const TARGET := "b15"
const PROFILE_PREFIX := "vahren-bridge-result-profile-"

var _passed := 0
var _failed := 0
var _slot := ""


func _initialize() -> void:
	_run.call_deferred()


# クイック枠を普段のプレイと分け、各経路を同じ決着条件で比較する。
func _run() -> void:
	var profile := OS.get_environment("VAHREN_BRIDGE_RESULT_PROFILE").replace(String.chr(92), "/").simplify_path().trim_suffix("/")
	var user_data := OS.get_user_data_dir().replace(String.chr(92), "/").simplify_path()
	_slot = root.get_node("Bridge").save_path(0)
	if _check(profile.get_file().begins_with(PROFILE_PREFIX)
			and user_data.to_lower().begins_with(profile.to_lower() + "/")
			and not FileAccess.file_exists(_slot), "専用プロフィールの空のクイック枠を使う"):
		var collapsed := await _fight("collapsed")
		var missing := await _fight("missing")
		var too_late := await _fight("late")
		_check(not collapsed.is_empty() and collapsed == missing and missing == too_late,
			"橋の置き換えの有無によらず、勝者と決着した刻みは同じ")
	print("物の置き換えの合図で章へ帰還　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 章の戦闘ノードが待機している状態から、通常の出撃確認画面のボタンで入る。
func _fight(kind: String) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_result = {}
	var map_path := "user://bridge-result-%s.json" % kind
	if not _check(_write_map(map_path, kind), "橋の地図を保存する " + kind):
		return {}
	var scenario: Dictionary = Data.load_json("res://data/strategy/scenario.json")
	var story := _story()
	scenario.events = [story]
	for base: Dictionary in scenario.bases:
		if base.id == TARGET:
			base.maps = {"default": map_path}
			base.battle_time_limit_sec = 1
	var core = StrategyData.make_core(scenario)
	core.new_game(690)
	bridge.core = core
	var old_scene := _scene_id()
	change_scene_to_file(STRATEGY_SCENE)
	var game := await _wait_scene(old_scene, STRATEGY_SCENE)
	if game == null:
		return {}
	game.set_process(false)
	var attack: Dictionary = core.make_attack(["p01"], TARGET)
	core.story = {"event": story.id, "node": "battle", "waiting": true, "base": TARGET, "context": {}}
	game._open_battle_dialog(attack, "attack", false)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃確認から戦う " + kind):
		return {}
	var battle := await _wait_scene(game.get_instance_id(), BATTLE_SCENE)
	if battle == null:
		return {}
	battle.set_process(false)
	var collapses := kind == "collapsed"
	_step_to(battle, 8)
	_check(_bridge_type(battle) == "bridge_wood" and battle.sim.battle_signals().is_empty(),
		"台本が始まっても置き換えの刻みまでは合図を出さない " + kind)
	if collapses:
		battle = await _save_and_reopen(battle, "bridge_wood", [])
		if battle == null:
			return {}
	_step_to(battle, 20)
	var expected: Array = [SIGNAL_ID] if collapses else []
	var expected_bridge := "bridge_debris" if collapses else "bridge_wood"
	_check(_bridge_type(battle) == expected_bridge and battle.sim.battle_signals() == expected,
		"実際に橋が置き換わった場合だけ合図を出す " + kind)
	if collapses:
		battle = await _save_and_reopen(battle, expected_bridge, expected)
		if battle == null:
			return {}
	_step_to(battle, 31)
	_check(battle.sim.winner == 2 and battle.sim.tick == 30 and battle.end_label.visible,
		"時間切れで防衛側が勝つ " + kind)
	var result := {"winner": battle.sim.winner, "tick": battle.sim.tick}
	var battle_scene_id := battle.get_instance_id()
	_key(KEY_ENTER)
	game = await _wait_scene(battle_scene_id, STRATEGY_SCENE)
	if game == null:
		return {}
	game.set_process(false)
	_check(game.core.story.get("battle_signals", []) == expected
		and game.core.story.get("battle_timed_out") == true, "同じ勝敗と個別の合図が帰還した章に届く " + kind)
	if collapses:
		var record: Dictionary = Data.load_json(_slot)
		_check(not record.has("active_battle") and record.get("story", {}).get("battle_signals", []) == expected,
			"戦闘のクイック枠は合図を保持した帰還後の保存に進む")
	game._resume_story_battle()
	var view: Node = game._story_view
	var expected_branch := "collapsed" if collapses else "ordinary"
	_check(view != null and view.flow.current_id == expected_branch
		and not game.core.story.has("battle_signals")
		and game.core.story.get("context", {}).get("battle_signals", []) == expected,
		"章のLuaが合図に対応する結末を選び、帰還待ちを消費する " + kind)
	DirAccess.remove_absolute(map_path)
	if FileAccess.file_exists(_slot):
		DirAccess.remove_absolute(_slot)
	return result


# F5で書いたバイト列を通常タイトルの保存枠から開く。
func _save_and_reopen(battle: Node, material: String, expected: Array) -> Node:
	battle.paused = true
	var tick: int = battle.sim.tick
	var checkpoint: PackedByteArray = battle.sim.capture_checkpoint()
	_key(KEY_F5)
	await process_frame
	var saved: Dictionary = Data.load_json(_slot) if FileAccess.file_exists(_slot) else {}
	var active: Dictionary = saved.get("active_battle", {})
	if not _check(not checkpoint.is_empty() and int(active.get("tick", -1)) == tick
			and Marshalls.base64_to_raw(String(active.get("checkpoint", ""))) == checkpoint,
			"同じ刻みと戦闘状態を実際のF5で保存する %d" % tick):
		return null
	var previous := battle.get_instance_id()
	if not _check(_press(battle, "保存してタイトルへ"), "保存してタイトルへ戻る %d" % tick):
		return null
	var title := await _wait_scene(previous, STRATEGY_SCENE)
	if title == null:
		return null
	previous = title.get_instance_id()
	if not _check(_press(title.dialog, "続きから（ロード）") and _press(title.dialog, "すばやく 0", true),
			"タイトルからF5の保存枠を選ぶ %d" % tick):
		return null
	var resumed := await _wait_scene(previous, BATTLE_SCENE)
	if resumed == null:
		return null
	resumed.set_process(false)
	if not _check(resumed.sim.tick == tick and resumed.sim.capture_checkpoint() == checkpoint
			and _bridge_type(resumed) == material and resumed.sim.battle_signals() == expected,
			"橋、合図、時刻が通常の戦闘の再開で元に戻る %d" % tick):
		return null
	return resumed


# 条件だけを変え、地図と勝敗の条件は3経路でそろえる。
func _write_map(path: String, kind: String) -> bool:
	var map: Dictionary = Map.blank_dict(64, 48)
	map.points = {"blue_start": [8, 10], "red_start": [56, 38]}
	map.objects = [{"id": "bridge_wood", "x": 32, "y": 24, "h": 3, "event_name": BRIDGE_NAME}]
	var change := {"type": "object_change", "at": 1.4 if kind == "late" else 0.4,
		"object": BRIDGE_NAME if kind != "missing" else "別の橋", "to": "bridge_debris", "result_signal": SIGNAL_ID}
	map.gimmicks = [MAP_CUE]
	map.gimmick_scripts = {MAP_CUE: {"format": "vahren-gimmick", "version": 1, "name": "橋の台本",
		"start": {"type": "time", "t": 0.1}, "tracks": [change]}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(map))
	file.close()
	return true


# どちらも時間切れから戻り、合図の有無だけで章の結末を選ぶ。
func _story() -> Dictionary:
	return {"id": "bridge_change_result", "name": "峠の木橋", "start": "battle", "nodes": [
		{"id": "battle", "kind": "battle", "base": TARGET, "win": "bridge", "lose": "bridge", "timeout": "bridge"},
		{"id": "bridge", "kind": "branch", "lua": "return battle_signal('%s')" % SIGNAL_ID,
			"yes": "collapsed", "no": "ordinary"},
		{"id": "collapsed", "kind": "end", "text": "橋が落ちた。別の渡し場へ向かおう。"},
		{"id": "ordinary", "kind": "end", "text": "橋は残った。見張りを交代しよう。"},
	]}


# 実際の画面に反映させながら、速さを固定して指定の刻みまで進める。
func _step_to(battle: Node, target_tick: int) -> void:
	battle.paused = false
	for i: int in range(battle.sim.tick, target_tick):
		if battle.sim.winner != -1:
			break
		battle._process(battle.sim.dt)
	battle.paused = true


func _bridge_type(battle: Node) -> String:
	return battle.sim.map.object_by_event_name(BRIDGE_NAME).get("id", "")


func _scene_id() -> int:
	return current_scene.get_instance_id() if current_scene != null else 0


func _wait_scene(previous: int, path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and _scene_id() != previous and current_scene.scene_file_path == path:
			return current_scene
		await process_frame
	_check(false, "場面が開かない　%s　%s" % [path, root.get_node("Bridge").load_problem])
	return null


func _press(node: Node, caption: String, prefix := false) -> bool:
	if node == null:
		return false
	if node is Button and not node.disabled and (node.text.begins_with(caption) if prefix else node.text == caption):
		node.pressed.emit()
		return true
	for child: Node in node.get_children():
		if _press(child, caption, prefix):
			return true
	return false


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key, true)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
