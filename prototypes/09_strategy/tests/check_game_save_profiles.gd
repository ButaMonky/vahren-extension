# 標準と見本の同じ保存枠を使い、通常・途中保存・戦闘終了の書き換えを確認する。
extends SceneTree

const Data := preload("res://scripts/strategy/strategy_data.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bridge := root.get_node("Bridge")
	if not _check(bridge.has_method("select_game_profile"), "ゲーム一覧から保存先を選べる"):
		_finish()
		return
	var standard_path: String = bridge.save_path(0)
	_check(bridge.game_profile.is_empty() and standard_path == "user://saves/slot_0.json",
		"従来どおり直接起動した場合の保存先")
	_check(bridge.select_game_profile("standard") and bridge.save_path(0) == standard_path,
		"標準ゲームは以前と同じ保存先")
	var invalid: bool = not bridge.select_game_profile("../another")
	_check(invalid and bridge.game_profile == "standard", "未登録の区分では保存先を切り替えない")
	bridge.select_game_profile("examples")
	var examples_path: String = bridge.save_path(0)
	if not _check(examples_path != standard_path and not FileAccess.file_exists(standard_path)
			and not FileAccess.file_exists(examples_path), "別々の空の試験用保存枠"):
		_finish()
		return
	bridge.select_game_profile("")
	bridge.core = Data.make_core()
	bridge.core.new_game(771)
	bridge.core.year = 771
	_check(bridge.save_game(0), "従来の経路で標準の通常セーブを書ける")
	var standard_bytes := FileAccess.get_file_as_bytes(standard_path)
	bridge.select_game_profile("examples")
	_check(bridge.save_info(0) == "（空き）" and not bridge.load_game(0), "見本の空き枠から標準の記録は開かない")
	bridge.core = Data.make_core()
	bridge.core.new_game(772)
	bridge.core.year = 772
	_check(bridge.save_game(0) and "772年" in bridge.save_info(0) and bridge.load_game(0)
		and bridge.core.seed_value == 772, "見本の通常セーブを同じ枠番号で読み書きできる")
	if _check(_save_battle(bridge), "見本の枠に実際の戦闘途中を保存する"):
		var battle_id: String = bridge.battle_save_id
		var examples_bytes := FileAccess.get_file_as_bytes(examples_path)
		_check("戦闘中" in bridge.save_info(0) and bridge.load_game(0) and bridge.restored_battle.sim.tick > 0,
			"見本の戦闘の保存時刻を再開する")
		bridge.select_game_profile("standard")
		_check("771年" in bridge.save_info(0) and bridge.load_game(0) and bridge.core.seed_value == 771
			and bridge.restored_battle.is_empty(), "標準の旧形式セーブからは見本の戦闘を再開しない")
		_check(bridge.finish_battle_slot(battle_id)
			and standard_bytes == FileAccess.get_file_as_bytes(standard_path)
			and examples_bytes == FileAccess.get_file_as_bytes(examples_path), "別区分で戦闘枠の書き換えを行わない")
		bridge.select_game_profile("examples")
		var finished: bool = bridge.load_game(0) and bridge.finish_battle_slot(battle_id)
		_check(finished and "戦闘中" not in bridge.save_info(0) and bridge.load_game(0)
			and bridge.restored_battle.is_empty() and bridge.core.seed_value == 772
			and standard_bytes == FileAccess.get_file_as_bytes(standard_path), "戦闘を終えた見本の枠だけを通常セーブに進める")
	DirAccess.remove_absolute(standard_path)
	DirAccess.remove_absolute(examples_path)
	bridge.select_game_profile("")
	_finish()


func _save_battle(bridge: Node) -> bool:
	var attack: Dictionary = bridge.core.make_attack(["p01"], "b15")
	var stage := Battle.build_stage(bridge.core, attack, "attack")
	var seed_value := int(stage._seed) & 0x7fffffff
	var sim := Active.make_sim(Loader.load_all(stage), seed_value, stage)
	if sim == null or not sim.prepare_checkpoint():
		return false
	sim.step()
	bridge.battle_request = {"attack": attack, "stage": stage}
	return bridge.save_active_battle(sim, seed_value, {})


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("ゲームの保存区分　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
