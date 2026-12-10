# 戦略画面へ戻った直後のセーブを、別の戦略画面で読み直す。
# 実際の戦闘から勝敗の分岐へ進み、戦闘結果の二重適用がないことを確認する。
extends SceneTree

const Battle := preload("res://scripts/strategy/strategy_battle.gd")

var _passed := 0
var _failed := 0
var _bridge: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_bridge = root.get_node("Bridge")
	var path: String = _bridge.save_path(0)
	var previous := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	await _check_campaign(["pilot", "escort"], true)
	await _check_campaign(["pilot"], false)
	_bridge.core = null
	if previous.is_empty():
		DirAccess.remove_absolute(path)
	else:
		var saved := FileAccess.open(path, FileAccess.WRITE)
		if saved != null:
			saved.store_buffer(previous)
		else:
			_check(false, "試験前のクイックセーブを復元できる")
	print("戦闘結果の保存と再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_campaign(units: Array, expect_win: bool) -> void:
	var game := await _open_title()
	_press_dialog_button(game, "水路の街の見本を遊ぶ")
	game._start_new("blue")
	var intro: Control = game._story_view
	intro._advance()
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	intro._footer.get_child(1).pressed.emit()
	_check(game.core.story.get("waiting", false) and game.core.story.get("base") == "workshop_city",
		"作者が作った出撃指示へ進む")

	# 旧版と同じ出撃待ちのセーブを作り、クイックロードで現在の状態を入れ替える。
	game.core.persons.pilot.exp = 4
	_press_key(game, KEY_F5)
	var old_core: RefCounted = game.core
	game.core.persons.pilot.exp = 99
	_press_key(game, KEY_F9)
	_check(game.core != old_core and game.core == _bridge.core and game.core.persons.pilot.exp == 4,
		"F9で保存した勢力・人材に戻る")
	_check(game.core.story.get("waiting", false) and game._story_view == null,
		"旧版と同じ出撃待ちからロードしても、結果画面に進まない")
	game.core.persons.pilot.exp = 4

	var attack: Dictionary = game.core.make_attack(units, "workshop_city")
	if attack.has("error"):
		_check(false, "指定された部隊で出撃できる")
		return
	attack.seed = 41902
	game.core.weather["center"] = "clear"
	var initial_experience := _experience(game)
	game._fight(attack, Battle.build_stage(game.core, attack, "attack"))
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	while sim.winner == -1 and sim.tick < 9200:
		sim.step()
	_check(sim.winner in [0, 1, 2] and (sim.winner == 0) == expect_win,
		"普通の戦闘画面で予定の勝敗になる")
	var winning_person := "pilot" if expect_win else "keeper"
	var surviving_winner: bool = sim.battle_person_state(winning_person) == "alive"
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	var owner: String = game.core.bases.workshop_city.owner
	var experience := _experience(game)
	_check(game.dialog != null and game._story_view == null and game.core.story.get("waiting", false),
		"戦闘の結果を閉じるまでは物語の続きを出さない")
	var prior: int = initial_experience[winning_person]
	var current: int = experience[winning_person]
	_check(owner == ("blue" if expect_win else "wild") and (current > prior if surviving_winner else current == prior),
		"領地と、生存した勝利側の本人にだけ付く経験値を戦闘結果に反映する")
	_press_key(game, KEY_F5)

	game = await _open_title()
	_press_dialog_button(game, "続きから（ロード）")
	_press_dialog_button(game, "すばやく 0")
	var after: Control = game._story_view
	_check(after != null and after.flow.current_id == ("return_home" if expect_win else "rain_loss"),
		"タイトルから読み直し、保存した勝敗に対応する演出を再開する")
	_check(game.core.bases.workshop_city.owner == owner and _experience(game) == experience,
		"再開しても領地と経験値を重ねて反映しない")
	if after == null:
		return
	after._advance()
	_check(after.flow.current().kind == "end", "保存した戦闘から物語の結末まで進める")
	after._footer.get_child(1).pressed.emit()
	game._process(0.0)
	_check(game._story_view == null and game.core.story.is_empty() and _experience(game) == experience,
		"結末を閉じた後に勝敗をもう一度通知しない")


# 元の戦略画面を解放してタイトルから読み込む。
func _open_title() -> Node:
	_bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	return game


# 画面で使うロードなどのボタンを押す。
func _press_dialog_button(game: Node, prefix: String) -> void:
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		if button.text.begins_with(prefix):
			button.pressed.emit()
			return
	_check(false, "画面にボタンがある：" + prefix)


# 戦略画面の通常のキー処理を通す。
func _press_key(game: Node, code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	game._unhandled_input(key)


# レベルを含め、経験値が再開によって変わらないことを確認する。
func _experience(game: Node) -> Dictionary:
	var pilot: Dictionary = game.core.persons.pilot
	var keeper: Dictionary = game.core.persons.keeper
	return {"pilot": pilot.exp + 10000 * (pilot.level - 1), "keeper": keeper.exp + 10000 * (keeper.level - 1)}


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
