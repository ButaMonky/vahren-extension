# 差し替え前に残った一時セーブを使わず、確定済みの戦略と戦闘を読み直す。
extends "res://tests/check_game_save_profiles.gd"

const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")


# プレイヤーのどの保存枠も使わず、試験が作った場所だけで読み書きする。
class RecoveryBridge extends "res://scripts/bridge.gd":
	var directory := "user://save-interruption-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]

	func save_path(slot: int) -> String:
		return directory.path_join("slot_%d.json" % slot)


func _run() -> void:
	var bridge := RecoveryBridge.new()
	bridge.select_game_profile("examples")
	var saves: Array[String] = []
	var temporary: Array[String] = []
	for slot in 3:
		var save: String = bridge.save_path(slot)
		saves.append(save)
		temporary.append(save + ".674.tmp")
	if not _check(not DirAccess.dir_exists_absolute(bridge.directory), "過去の保存を使わない試験先"):
		bridge.free()
		_finish()
		return

	_check_regular_save(bridge, saves, temporary)
	_check_active_save(bridge, saves, temporary)
	bridge.core = null
	bridge.battle_request.clear()
	bridge.restored_battle.clear()
	for path: String in saves + temporary:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(bridge.directory)
	bridge.free()
	_finish()


func _check_regular_save(bridge: Node, saves: Array[String], temporary: Array[String]) -> void:
	bridge.core = Data.make_core()
	bridge.core.new_game(771)
	bridge.core.year = 771
	if not _check(bridge.save_game(1), "最初の通常セーブを確定"):
		return
	var committed := FileAccess.get_file_as_bytes(saves[1])
	bridge.core = Data.make_core()
	bridge.core.new_game(772)
	bridge.core.year = 772
	# 同じ書き込み処理を使い、正式名への差し替え前にある完全なJSONを用意する。
	var newer: Dictionary = bridge._campaign_snapshot()
	if not _check(Authoring._write_document(temporary[1], newer) == OK
			and Authoring._write_document(temporary[2], newer) == OK,
			"既存枠と空き枠の横に新しい一時セーブを用意"):
		return
	bridge.core = null
	_check("771年" in bridge.save_info(1) and bridge.load_game(1)
		and bridge.core.seed_value == 771 and FileAccess.get_file_as_bytes(saves[1]) == committed,
		"確定済みの通常枠は、年・種・ファイル内容が変わらない")
	_check(bridge.save_info(2) == "（空き）" and not bridge.load_game(2) and not FileAccess.file_exists(saves[2]),
		"最初の保存が未確定なら正式な枠として出ない")
	bridge.core = Data.make_core()
	bridge.core.new_game(773)
	bridge.core.year = 773
	_check(bridge.save_game(1) and bridge.load_game(1) and bridge.core.year == 773 and bridge.core.seed_value == 773,
		"一時ファイルが残っていても通常枠に正常に保存し直せる")


func _check_active_save(bridge: Node, saves: Array[String], temporary: Array[String]) -> void:
	bridge.core = Data.make_core()
	bridge.core.new_game(772)
	if not _check(_save_battle(bridge), "通常出撃の実際の戦闘を途中保存"):
		return
	var committed := FileAccess.get_file_as_bytes(saves[0])
	var old: Dictionary = Loader.load_json(saves[0])
	var id: String = old.active_battle.id
	var tick: int = old.active_battle.tick
	if not _check(bridge.load_game(0), "確定直後の戦闘を再開できる"):
		return
	var sim = bridge.restored_battle.sim
	for i in 3:
		sim.step()
	var pending := old.duplicate(true)
	pending.active_battle.id = "未確定の途中保存"
	pending.active_battle.tick = sim.tick
	pending.active_battle.checkpoint = Marshalls.raw_to_base64(sim.capture_checkpoint())
	if not _check(not pending.active_battle.checkpoint.is_empty() and pending.active_battle.tick > tick
			and Authoring._write_document(temporary[0], pending) == OK,
			"後の時刻の戦闘データを一時ファイルとして置く"):
		return
	bridge.core = null
	bridge.restored_battle.clear()
	if not _check("戦闘中" in bridge.save_info(0) and bridge.load_game(0)
			and bridge.battle_save_id == id and bridge.restored_battle.sim.tick == tick
			and FileAccess.get_file_as_bytes(saves[0]) == committed, "確定した戦闘ID・時刻・バイト列から再開"):
		return
	sim = bridge.restored_battle.sim
	sim.step()
	_check(sim.tick == tick + 1 and bridge.save_active_battle(sim, old.active_battle.seed, {})
		and bridge.load_game(0) and bridge.battle_save_id != id and bridge.restored_battle.sim.tick == tick + 1,
		"戦闘を進め、同じ枠に保存し直して進んだ分を再開できる")
	_check(FileAccess.file_exists(temporary[0]) and FileAccess.file_exists(temporary[1])
		and "773年" in bridge.save_info(1), "戦闘枠の再保存は一時ファイルや通常枠を変更しない")


func _finish() -> void:
	print("保存の中断と再開：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
