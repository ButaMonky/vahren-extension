# 護衛を指定区域へ進め、戦闘中の勝敗指定と途中再開を確かめる。
extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const FINISH := {"type": "battle_finish", "at": 0.0, "side": "attack"}
const ARRIVED := {"lua": "return battle_person_in_area('escort', 'exit')"}
var data := Loader.load_all()
var passed := 0
var failed := 0


# 戦闘を組む前にオートロードを準備する。
func _initialize() -> void:
	_run.call_deferred()


# 指定区域、再開、同時に決着する場合を確認する。
func _run() -> void:
	var sim := _fixture([FINISH], ARRIVED)
	var restored := _fixture([FINISH], ARRIVED)
	var prepared := sim.prepare_checkpoint() and restored.prepare_checkpoint()
	sim.order_move(0, Vector2(9.5, 6.5))
	_advance(sim, 5)
	_check(sim.winner == -1 and prepared,
		"到着前は戦闘を継続し、保護中の進行を保存できる")
	var save := sim.capture_checkpoint()
	_check(restored.restore_checkpoint(save), "到着前の保存を復元する")
	var opposite := _fixture([FINISH], ARRIVED, 1)
	var renamed := _fixture([FINISH], ARRIVED, 0, 0, "decoy")
	_check(opposite.prepare_checkpoint() and not opposite.restore_checkpoint(save),
		"同じ地図でも攻め側と守り側が逆の記録は拒む")
	_check(renamed.prepare_checkpoint() and not renamed.restore_checkpoint(save),
		"人材IDと部隊の対応を変えた記録は拒む")
	_advance(sim, 180)
	_advance(restored, 180)
	_check(sim.winner == 0 and sim.native.get_winner() == 0 and sim.tick < 180
		and sim.winner == restored.winner and sim.checksum() == restored.checksum(),
		"同じ人材が出口に達することで攻め側勝利となり、再開後も一致")
	var ended_at := sim.tick
	sim.step()
	_check(sim.tick == ended_at and sim.winner == 0, "決着後に戦闘が再開しない")

	var unknown := _fixture([FINISH], {"lua": "return battle_person_in_area('missing', 'exit')"})
	_advance(unknown, 8)
	_check(unknown.winner == -1 and unknown.gimmicks.gimmicks.is_empty(), "欠場した人材は到着した扱いにならない")
	var missing_area := _fixture([FINISH], {"lua": "return battle_person_in_area('escort', 'missing')"})
	_advance(missing_area, 8)
	_check(missing_area.winner == -1 and missing_area.gimmicks.gimmicks.is_empty(), "見つからない区域は成立しない")

	var delayed_track := FINISH.merged({"at": 0.5}, true)
	var pending := _fixture([delayed_track], ARRIVED)
	var after_save := _fixture([delayed_track], ARRIVED)
	var ready := pending.prepare_checkpoint() and after_save.prepare_checkpoint()
	pending.order_move(0, Vector2(9.5, 6.5))
	while pending.tick < 120 and pending.gimmicks.gimmicks.is_empty():
		pending.step()
	_check(ready and pending.winner == -1 and not pending.gimmicks.gimmicks.is_empty()
		and after_save.restore_checkpoint(pending.capture_checkpoint()), "到着後も勝敗を待つ台本は途中保存できる")
	_advance(pending, 180)
	_advance(after_save, 180)
	_check(pending.winner == 0 and pending.checksum() == after_save.checksum(),
		"発生済み台本の未実行の決着がロード後も走る")

	var duplicate := _fixture([FINISH], ARRIVED, 0, 0, "escort")
	duplicate.order_move(0, Vector2(9.5, 6.5))
	_advance(duplicate, 120)
	_check(duplicate.winner == -1 and not duplicate.battle_person_in_area("escort", "exit"),
		"名前が重複している人材を勝手に選ばない")
	var defeated := _fixture([], {})
	defeated.order_move(0, Vector2(9.5, 6.5))
	_advance(defeated, 120)
	var arrived := defeated.battle_person_in_area("escort", "exit")
	var location: Vector2 = defeated.pos[defeated.squad_members[0][0]]
	defeated.native.add_hazard({"shape": "circle", "center": location, "radius": 0.5,
		"t0": defeated.tick + 1, "t1": defeated.tick + 2, "dps": 300000.0})
	defeated.step()
	_check(arrived and defeated.battle_person_state("escort") == "defeated"
		and not defeated.battle_person_in_area("escort", "exit"), "区域に倒れた本人は到着済みと判定しない")

	var defender_blue := _fixture([FINISH], {}, 1)
	defender_blue.step()
	_check(defender_blue.winner == 1 and StrategyBattle.collect(defender_blue, {"_attack_team": 1,
		"_owners": ["escort", "guard"]}).winner == "attack", "プレイヤーが防衛側でも攻め側と青赤を取り違えない")
	var defend := FINISH.merged({"side": "defend"}, true)
	var first := _fixture([defend, FINISH], {})
	first.step()
	_check(first.winner == 1, "同じ刻みの勝敗指定は台本の先頭を採用")
	var timeout := _fixture([FINISH.merged({"at": 1.0}, true)], {}, 0, 1)
	_advance(timeout, 30)
	_check(timeout.winner == 2, "同じ刻みに時間切れとなった場合は既存の決着を採用")
	print("護衛の到着と決着 成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


# 実戦と同じ計算部に、2部隊と1つの出口を読み込む。
func _fixture(tracks: Array, trigger: Dictionary, attack_team := 0, limit := 0, enemy := "guard") -> Sim:
	var map := Map.new()
	var blank := Map.blank_dict(40, 30)
	blank.areas = {"exit": [[9, 6], [10, 7]]}
	map.setup(blank, data.terrains, data.rules, data.objects)
	var stage := {"_attack_team": attack_team, "_owners": ["escort", enemy], "squads": [
		{"team": 0, "leader": "soldier", "x": 6.5, "y": 6.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "soldier", "x": 37.5, "y": 27.5, "facing": [-1, 0], "hold": true, "troops": []},
	]}
	if limit > 0:
		stage.time_limit_sec = limit
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 331, [{"name": "出口までの護衛", "tracks": tracks, "trigger": trigger}],
		data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 決着がつくまで時間を進める。
func _advance(sim: Sim, until: int) -> void:
	while sim.tick < until and sim.winner == -1:
		sim.step()


# 失敗箇所を試験の集計に残す。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
