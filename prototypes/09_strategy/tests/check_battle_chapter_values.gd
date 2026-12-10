# 戦略で記録した約束を台本が読み、途中保存から同じ刻みに一度だけ始まることを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Fight := preload("res://scripts/strategy/strategy_battle.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Save := preload("res://scripts/strategy/active_battle_save.gd")
const Trigger := preload("res://scripts/gimmick_trigger.gd")
const GATE := 'return chapter_value("橋の約束") == "守る" and chapter_value("警告") == false and chapter_value("回数") == 2 and chapter_value("未記録") == nil and battle_tick() >= 4'
var passed := 0
var failed := 0


func _initialize() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/bridge_repair.json")
	for side: Dictionary in doc.factions:
		side.player = side.id == "ferrymen"
	var core = Strategy.make_core(doc)
	core.new_game(937)
	var story := Flow.new()
	story.apply_world_changes = core.apply_world_changes
	_check(story.start({"id": "test", "name": "橋", "start": "remember", "nodes": [
		{"id": "remember", "kind": "lua_effect", "lua":
			'set_chapter_value("橋の約束", "守る")\nset_chapter_value("警告", false)\nset_chapter_value("回数", 2)', "next": "end"},
		{"id": "end", "kind": "end", "text": "出撃へ"},
	]}), "章のLua変更で記録を作る")
	var reopened = Strategy.make_core(doc)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(reopened.from_dict(saved).is_empty(), "記録を含む戦略セーブを開き直せる")
	var attack: Dictionary = core.make_attack(["mio"], "pass")
	var stage := Fight.build_stage(core, attack, "attack")
	_check(stage.get("_chapter_values", {}).get("橋の約束") == "守る", "通常出撃に保存した章の記録を渡す")
	core.chapter_values["橋の約束"] = "待つ"
	var different := Fight.build_stage(core, attack, "attack")
	_check(stage.get("_chapter_values", {}).get("橋の約束") == "守る", "出撃後に元の辞書を変えても戦場に影響しない")
	var sim := _sim(stage)
	var copy := _sim(Fight.build_stage(reopened, attack, "attack"))
	var blocked := _sim(different)
	var absent_stage := stage.duplicate(true)
	absent_stage.erase("_chapter_values")
	var absent := _sim(absent_stage)
	_check(sim.prepare_checkpoint() and copy.prepare_checkpoint() and blocked.prepare_checkpoint(), "同じ戦場と異なる記録の保存準備")
	for i in 3:
		sim.step()
		blocked.step()
		absent.step()
	_check(sim.gimmicks.gimmicks.is_empty() and sim.gimmicks._pending.size() == 1, "時刻が来るまで同じ台本が待機する")
	var checkpoint := sim.capture_checkpoint()
	_check(not checkpoint.is_empty() and copy.restore_checkpoint(checkpoint), "発動前の保存から同じ記録で再開する")
	_check(not blocked.restore_checkpoint(checkpoint), "別の記録を持つ出撃には途中セーブを適用しない")
	for i in 6:
		sim.step()
		copy.step()
		blocked.step()
		absent.step()
	var active: Array = sim.gimmicks.gimmicks
	_check(active.size() == 1 and active[0].start == 4 and copy.gimmicks.gimmicks == active,
		"同じ刻みに一度だけ発動し、再開後も一致する")
	_check(blocked.gimmicks.gimmicks.is_empty() and absent.gimmicks.gimmicks.is_empty()
		and blocked.gimmicks._pending.size() == 1 and absent.gimmicks._pending.size() == 1,
		"違う選択や記録なしではエラーを出さず台本が待機する")
	_check_active_save(reopened, attack)
	var condition := Trigger.new()
	condition.prepare('set_chapter_value("橋の約束", "待つ")\nreturn true', "書き込みを拒否")
	_check(not condition.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 1, 30) and not condition.problem.is_empty(),
		"ギミックの開始条件から記録を変更できない")
	print("章の記録からの戦闘ギミック 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 章の記録を持つ戦略セーブから、新旧の戦闘途中セーブを標準の入口で開く。
func _check_active_save(core, attack: Dictionary) -> void:
	for modern: bool in [false, true]:
		var stage := Fight.build_stage(core, attack, "attack")
		if not modern:
			stage.erase("_chapter_values")
		var seed_value := int(stage._seed) & 0x7fffffff
		var sim := Save.make_sim(Loader.load_all(stage), seed_value)
		if not _check(sim.prepare_checkpoint(), "通常戦闘の途中保存を準備する"):
			continue
		sim.step()
		var saved := {"version": Save.VERSION, "id": "0123456789abcdef0123456789abcdef",
			"attack": attack, "seed": seed_value, "tick": sim.tick, "awakening_keeps_bonuses": sim.awakening_keeps_bonuses,
			"checkpoint": Marshalls.raw_to_base64(sim.capture_checkpoint())}
		if modern:
			saved[Save.CHAPTER_VALUES] = true
		var restored := Save.restore(core, saved)
		_check(restored.problem.is_empty() and restored.sim.has_battle_chapter_values() == modern,
			("新しい戦闘では記録を持って再開する " if modern else "章の記録がある旧セーブも再開する ") + restored.problem)


func _sim(stage: Dictionary) -> Sim:
	var data := Loader.load_all(stage.duplicate(true))
	data.gimmicks = [{"name": "橋の合図", "trigger": {"lua": GATE}, "tracks": [{"type": "rain", "keys": [[0, 0.6]]}]}]
	var sim := Save.make_sim(data, int(stage._seed) & 0x7fffffff)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
