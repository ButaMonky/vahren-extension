# 戦闘の途中保存からクリック待ちを再開し、保存時の文字送りの時刻を保つことを確かめる。
# 戦闘の準備と戦闘不能時に起こる二つの演出は既存の試験を使う。
extends "res://tests/check_battle_dialogue_pause.gd"

const GRAPHEME_SHOT := {"duration": 1.0, "tracks": [
	{"id": "words", "kind": "text", "start": 0.0, "end": 1.0,
		"properties": {"text": "か\u3099👩‍🚀<p>あ<w0.2>い<p>", "reveal_speed": 10.0}}
]}


var _exercised := false


# 準備中に処理が止まっても、保存の再開まで試せなければ失敗にする。
func _initialize() -> void:
	await _author()
	if not map_data.is_empty():
		await _battle()
	check(_exercised, "途中保存の照合を最後まで実行")
	print("書記素の戦闘台詞再開：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 古い試験の地図に、二つのクリック待ちを含む台詞を入れる。
func _author() -> void:
	await super._author()
	if not map_data.is_empty():
		map_data.gimmick_scripts.values()[0].tracks[0].shot = GRAPHEME_SHOT.duplicate(true)


# 戦闘不能の直後に始まる台詞を、途中保存から復元する。
func _exercise(game: Node, sim: Sim) -> void:
	game.speed_i = 2
	game._process(sim.dt)
	var captain: int = sim.squad_leader[sim.stage_squad_ids[0]]
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[captain], "radius": 0.1,
		"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 30000.0})
	game._process(sim.dt * 8)
	var view = game.gimmick_view
	if not check(view.dialogue_active() and view._dialogue.id == "0/0", "戦闘不能で最初の台詞を始める"):
		return
	var tick := sim.tick
	view.advance_dialogue(0.32 - view._dialogue_clock.e)
	check(view._dialogue_clock.waiting and view._dialogue_clock.next_stop == 0
		and is_equal_approx(view._dialogue_clock.t, 0.2), "新しい台詞の最初の待ちは0.2秒")
	view.continue_dialogue()
	view.advance_dialogue(0.71)
	check(_at_second_pause(view, 0.6, 1.03), "新しい台詞の二つ目の待ちは0.6秒")
	var checkpoint := sim.capture_checkpoint()
	if not check(not checkpoint.is_empty(), "クリック待ち中の戦闘の途中保存を作る"):
		return
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"dialogue": view.dialogue_state()}))
	if not _restore(game, checkpoint, saved):
		return
	view = game.gimmick_view
	check(game.sim.tick == tick and _at_second_pause(view, 0.6, 1.03),
		"途中保存から戦闘の刻みと二つ目の待ちを復元する")
	view.continue_dialogue()
	game._process(0.41)
	check(not view.dialogue_active() and game.sim.tick == tick and "0/0" in view.dialogue_state().completed,
		"続きから台詞を完了し、完了のフレームでは戦闘を進めない")
	game._process(0.15)
	check(view.dialogue_active() and view._dialogue.id == "1/0", "完了した台詞を繰り返さず次の台詞を始める")
	game._process(0.50)
	game._process(game.sim.dt)
	check(not view.dialogue_active() and game.sim.tick > tick and view.dialogue_state().completed.size() == 2,
		"二つの台詞が完了し、戦闘が進む")
	_exercised = true


# 戦闘と表示を作り直し、保存した台詞を通常の復元処理へ渡す。
func _restore(game: Node, checkpoint: PackedByteArray, saved: Dictionary) -> bool:
	var restored := _fixture()
	if not check(restored.prepare_checkpoint() and restored.restore_checkpoint(checkpoint), "戦闘の途中保存を読み込む"):
		return false
	game.sim = restored
	game._setup_battle_view()
	game._restore_battle_view(saved)
	return true


# クリック待ちの位置、ボタン、待ち時間をまとめて照合する。
func _at_second_pause(view, time: float, elapsed: float) -> bool:
	if not view.dialogue_active() or view._dialogue.id != "0/0":
		return false
	var clock = view._dialogue_clock
	return clock.waiting and clock.next_stop == 1 and view._dialogue_continue.visible \
		and is_equal_approx(clock.t, time) and is_equal_approx(clock.e, elapsed) \
		and clock.waits.size() == 2 and is_equal_approx(clock.waits[0], 0.12) \
		and is_equal_approx(clock.waits[1], 0.31)
