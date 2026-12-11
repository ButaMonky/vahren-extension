# 戦闘の勝ち条件（人物・目印を倒したら決着）が、全滅を待たずに結果を決めることを確かめる。
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const Objectives := preload("res://scripts/battle_objectives.gd")
const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(Objectives.valid([]), "空の一覧は有効")
	_check(Objectives.valid([{"kind": "defeat", "person": "p01", "winner": "attack"}]), "人材を倒す条件は有効")
	_check(Objectives.valid([{"kind": "defeat", "mark": "boss", "winner": "defend"}]), "目印を倒す条件は有効")
	for bad in [{"kind": "defeat", "winner": "attack"}, {"kind": "defeat", "person": "a", "mark": "b", "winner": "attack"},
			{"kind": "defeat", "person": "", "winner": "attack"}, {"kind": "defeat", "person": "a", "winner": "blue"},
			{"kind": "capture", "person": "a", "winner": "attack"}, "x"]:
		_check(not Objectives.valid([bad]), "不正な条件は無効：%s" % str(bad))
	_check(Objectives.clean([{"kind": "defeat", "person": "a", "winner": "attack"}, {"kind": "x"}]).size() == 1, "使える条件だけにする")

	var core = StrategyData.make_core()
	core.new_game(690)
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	var baseline := StrategyBattle.run_auto(StrategyBattle.build_stage(core, attack, "attack"))
	# 人材：基準の戦闘では攻め側の p01 が最後に倒れて守り側が勝つ。同じ刻みは全滅が先に決まる。
	core.bases["b15"][Objectives.BASE_FIELD] = [{"kind": "defeat", "person": "p01", "winner": "defend"}]
	var stage := StrategyBattle.build_stage(core, attack, "attack")
	_check(stage.get(Objectives.RULE_FIELD, []).size() == 1, "戦闘の設定に勝ち条件が渡る")
	var by_person := StrategyBattle.run_auto(stage)
	_check(by_person.winner == baseline.winner and by_person.ticks == baseline.ticks, "本人が倒れる刻みに全滅も起きたら、全滅の決着が先")
	core.bases["b15"].erase(Objectives.BASE_FIELD)
	_check(not StrategyBattle.build_stage(core, attack, "attack").has(Objectives.RULE_FIELD), "条件がなければ戦闘の設定に何も足さない")
	# 目印：30部隊の標準の戦場で、先頭の部隊（青）が倒れたら決着する。
	var plain := _finish(_stage("none"))
	var blue := _finish(_stage("defend"))
	_check(blue.winner == 1 and blue.tick < plain.tick, "目印の部隊が倒れたら、全滅を待たず守り側の勝ちで決着（%d 刻み < %d）" % [blue.tick, plain.tick])
	var flipped := _finish(_stage("attack"))
	_check(flipped.winner == 0 and flipped.tick == blue.tick, "勝つ側は条件の指定どおり（攻め側の勝ちなら青の勝ち）")
	var unmatched := _finish(_stage("defend", "none"))
	_check(unmatched.tick == plain.tick and unmatched.winner == plain.winner, "存在しない目印は何も起こさない")
	print("勝ち条件の試験　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 標準の戦場の先頭の部隊に「boss」の目印を付け、倒れたら winner 側の勝ちにする。
func _stage(winner: String, target := "boss") -> Dictionary:
	var stage: Dictionary = Loader.load_json("res://data/stage.json")
	stage.squads[0]["mark"] = "boss"
	if winner != "none":
		stage[Objectives.RULE_FIELD] = [{"kind": "defeat", "mark": target, "winner": winner}]
	return stage


func _finish(stage: Dictionary) -> Dictionary:
	var sim = ActiveBattle.make_sim(Loader.load_all(stage), 7, stage)
	while sim.winner == -1 and sim.tick < 20000:
		sim.step()
	return {"winner": sim.winner, "tick": sim.tick}


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
