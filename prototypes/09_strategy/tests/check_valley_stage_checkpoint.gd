# 対象部隊が倒れた後の追撃中止を含め、通常戦闘の保存と再開を確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")
const STAGE := "res://data/stage_temae_yarare.json"
const PERSON := "temae_captain"
const SEED := 12345

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 全32部隊と、もともと成功していた先頭4部隊を同じ時刻で比べる。
func _run() -> void:
	var stage: Dictionary = Loader.load_json(STAGE)
	_check_stage(stage)
	stage.squads.resize(4)
	_check_stage(stage)
	print("嵐の谷の戦闘保存　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check_stage(stage: Dictionary) -> void:
	var label := "%d部隊" % stage.squads.size()
	var data := Loader.load_all(stage)
	var source := ActiveBattle.make_sim(data, SEED, stage)
	var restored := ActiveBattle.make_sim(data, SEED)
	if not _check(source.prepare_checkpoint() and restored.prepare_checkpoint(), label + "の保存を準備"):
		return
	while source.tick < 59 and source.winner == -1:
		source.step()
	_check(source.tick == 59 and source.battle_person_state(PERSON) == "defeated",
		label + "で対象人材が倒れ、戦闘が進む")
	var cues_before := _defeat_cues(source)
	_check(cues_before.size() == 1, label + "で戦闘不能の演出が1回始まる")
	var bytes := source.capture_checkpoint()
	var resumed := not bytes.is_empty() and restored.restore_checkpoint(bytes)
	if not _check(resumed, label + "で保存した部隊を復元: " + restored.checkpoint_problem):
		return
	_check(restored.tick == source.tick and restored.alive == source.alive and restored.checksum() == source.checksum(),
		label + "で時刻・生存・照合値が復元前と同じ")
	_check(_defeat_cues(restored) == cues_before, label + "で演出の開始を再開後も保持")
	for i in 60:
		source.step()
		restored.step()
	_check(restored.checksum() == source.checksum() and _defeat_cues(restored) == cues_before,
		label + "で戦闘が合流し、演出が二重に始まらない")


# 見本の演出と元からの天気の台本を区別する。
func _defeat_cues(sim: RefCounted) -> Array[int]:
	var starts: Array[int] = []
	for item: Dictionary in sim.gimmicks.gimmicks:
		if item.data.get("name") == "手前やられの見本":
			starts.append(item.start)
	return starts


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + message)
	return ok
