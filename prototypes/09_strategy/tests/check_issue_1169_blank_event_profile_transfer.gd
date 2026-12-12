# 白紙から作った登録作品と戦闘中セーブだけを、新しいプロフィールで登録し直す。
extends "res://tests/check_issue_1169_blank_event_process_resume.gd"

const TRANSFER_ENV := "VAHREN_BLANK_PROFILE_TRANSFER"
const HANDOFF := "handoff.json"
const SLOT_FILE := "slot_0.json"
const RECEIVED := "受け取った登録作品"


# 受け手の最初の起動だけ、作品を登録し、未改変のF5枠を受け取る。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "battle":
		var expected := Marshalls.base64_to_utf8(args[1]).replace("\\", "/")
		var actual := OS.get_user_data_dir().replace("\\", "/")
		var transfer := OS.get_environment(TRANSFER_ENV).replace("\\", "/").simplify_path()
		if not _check(expected.get_file().begins_with(RESTART_PREFIX) and expected.ends_with("/" + RESTART_PREFIX + "receiver")
				and actual.to_lower().begins_with(expected.to_lower() + "/") and transfer == expected.get_base_dir(),
				"受け取り処理の前に、専用の受け手プロフィールと引き渡し先を確認する"):
			quit(1)
			return
		node_added.connect(_use_inner_file_dialog)
		if not await _receive(transfer):
			quit(1)
			return
		node_added.disconnect(_use_inner_file_dialog)
	await super._run()


# 送り手と受け手に異なるOSデータフォルダーを割り当て、戦闘中のF5だけを持ち運ぶ。
func _run_sequence() -> void:
	var store := OS.get_temp_dir().path_join(RESTART_PREFIX + Crypto.new().generate_random_bytes(16).hex_encode())
	var sender := store.path_join(RESTART_PREFIX + "sender")
	var receiver := store.path_join(RESTART_PREFIX + "receiver")
	if not _check(DirAccess.make_dir_recursive_absolute(sender) == OK
			and DirAccess.make_dir_recursive_absolute(receiver) == OK, "新規の送り手・受け手フォルダーを作る"):
		quit(1)
		return
	OS.set_environment(TRANSFER_ENV, store)
	var counts_pattern := RegEx.create_from_string("BLANK_RESTART_COUNTS=([a-z]+),([0-9]+),([0-9]+)")
	for phase: String in PHASES:
		if phase == "battle" and not _move_game(store, sender):
			quit(1)
			return
		var profile := sender if phase in ["author", "sortie"] else receiver
		for key: String in ["APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"]:
			OS.set_environment(key, profile)
		var output := []
		var status := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
			"--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path,
			"--quit-after", "5000", "--", phase, Marshalls.utf8_to_base64(profile)], output, true)
		var log := "".join(output)
		var counts := counts_pattern.search(log)
		if status != 0 or counts == null or counts.get_string(1) != phase or counts.get_string(3) != "0" \
				or "SCRIPT ERROR" in log or "\nERROR:" in log:
			print(log.strip_edges())
			push_error(phase + " の移設受入が正常終了しませんでした。")
			quit(1)
			return
		var count := counts.get_string(2).to_int()
		_passed += count
		print("移設試験 %s　成功 %d" % [phase, count])
	print("作品とF5を別プロフィールへ移設　成功 %d、失敗 0" % _passed)
	quit()


# 出撃したプロセスのF5をそのまま渡す。登録ファイルやゲーム設定はコピーしない。
func _write_receipt(phase: String) -> bool:
	if not super._write_receipt(phase):
		return false
	if phase != "sortie":
		return true
	var transfer := OS.get_environment(TRANSFER_ENV).replace("\\", "/").simplify_path()
	var sender := transfer.path_join(RESTART_PREFIX + "sender")
	var actual := OS.get_user_data_dir().replace("\\", "/")
	if not _check(transfer.get_file().begins_with(RESTART_PREFIX) and actual.to_lower().begins_with(sender.to_lower() + "/")
			and not FileAccess.file_exists(transfer.path_join(SLOT_FILE)) and not FileAccess.file_exists(transfer.path_join(HANDOFF)),
			"送り手の専用プロフィールから空の引き渡し先にだけ書く"):
		return false
	var path: String = _bridge.save_path(0)
	var digest := FileAccess.get_sha256(path)
	var saved: Dictionary = Loader.load_json(path)
	var original_f5_work: String = saved.portable_work.path
	if not _check(not digest.is_empty() and FileAccess.file_exists(original_f5_work)
			and original_f5_work.begins_with(String(_receipt.manifest).get_base_dir() + "/")
			and DirAccess.copy_absolute(ProjectSettings.globalize_path(path), transfer.path_join(SLOT_FILE)) == OK
			and FileAccess.get_sha256(transfer.path_join(SLOT_FILE)) == digest, "戦闘中F5を元作品の参照ごと無改変で渡す"):
		return false
	var handoff := _receipt.duplicate(true)
	handoff.old_work = original_f5_work
	handoff.work_id = saved.portable_work.id
	return _check(_write_json(transfer.path_join(HANDOFF), handoff), "元の作品位置・作品ID・保存照合値を記録する")


# 送り手の通常登録を指していた作品フォルダー一式を、移設先に移す。
func _move_game(transfer: String, sender: String) -> bool:
	var handoff: Variant = Loader.load_json(transfer.path_join(HANDOFF))
	if not _check(handoff is Dictionary and handoff.get("phase") == "sortie", "送り手が出撃段階を正常終了している"):
		return false
	var old_manifest: String = String(handoff.manifest).replace("\\", "/").simplify_path()
	var old_folder := old_manifest.get_base_dir()
	var new_folder := transfer.path_join(RECEIVED)
	if not _check(old_folder.begins_with(sender.replace("\\", "/") + "/") and old_manifest.get_file() == "game.json"
			and new_folder.get_base_dir() == transfer and not DirAccess.dir_exists_absolute(new_folder),
			"送り手の専用フォルダーだけを空の移設先へ移す"):
		return false
	var files := _file_hashes(old_folder)
	if not _check(files.has("game.json") and files.size() >= 3 and DirAccess.rename_absolute(old_folder, new_folder) == OK
			and not FileAccess.file_exists(old_manifest) and not FileAccess.file_exists(handoff.old_work)
			and files == _file_hashes(new_folder), "配布一式を照合し、元の登録先と旧シナリオを読めなくする"):
		return false
	handoff.old_manifest = old_manifest
	handoff.manifest = new_folder.path_join("game.json")
	return _check(_write_json(transfer.path_join(HANDOFF), handoff), "移設先の新しい登録元を記録する")


# 登録や設定の移行をせず、受け取ったgame.jsonを通常のゲーム選択から新規登録する。
func _receive(transfer: String) -> bool:
	var handoff: Variant = Loader.load_json(transfer.path_join(HANDOFF))
	if not _check(handoff is Dictionary and String(handoff.manifest) == transfer.path_join(RECEIVED).path_join("game.json")
			and not FileAccess.file_exists(handoff.old_manifest) and not FileAccess.file_exists(handoff.old_work)
			and not DirAccess.dir_exists_absolute("user://registered_games")
			and not DirAccess.dir_exists_absolute("user://game_saves")
			and FileAccess.get_sha256(transfer.path_join(SLOT_FILE)) == handoff.sha, "空の受け手と未改変のF5を確認する"):
		return false
	var game_id: String = handoff.game
	var manifest: String = handoff.manifest
	var definition: Dictionary = Loader.load_json(manifest)
	var slot: String = handoff.slot
	if not _check(definition.get("id") == game_id and Catalog.Portable.valid_game_id(game_id)
			and slot == "user://game_saves/" + game_id + "/slot_0.json" and Catalog.game(game_id).is_empty(),
			"送り手と同じIDのgame.jsonと登録専用枠を使う"):
		return false
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	if not _check(_named(current_scene, "RegisterExistingGame"), "受け手のゲーム選択で登録窓を開く"):
		return false
	await process_frame
	var dialog := _last_file(current_scene)
	if not _check(dialog != null and dialog.visible, "新しい場所のgame.jsonを選ぶ窓が出る"):
		return false
	dialog.file_selected.emit(manifest)
	await process_frame
	var identity := Catalog.work_identity(game_id, "grassland")
	if not _check(Catalog.game(game_id).get("manifest_path") == manifest and identity.get("id") == handoff.work_id,
			"新たに登録したゲームと同梱作品のIDが一致する"):
		return false
	var target := ProjectSettings.globalize_path(slot)
	if not _check(DirAccess.make_dir_recursive_absolute(target.get_base_dir()) == OK and not FileAccess.file_exists(target)
			and DirAccess.copy_absolute(transfer.path_join(SLOT_FILE), target) == OK
			and FileAccess.get_sha256(target) == handoff.sha, "受け手の空の枠にF5を未改変で移す"):
		return false
	return _check(_write_json(RECEIPT, handoff), "別起動確認用に移設後の登録元を使う")


# 戦闘の実機入口で、旧パスでなく再登録した作品と同梱戦場を使ったことを確かめる。
func _uses_moved_map(battle: Node) -> bool:
	if not _receipt.has("old_work"):
		return super._uses_moved_map(battle)
	var work: String = _bridge.core.portable_work.path
	return super._uses_moved_map(battle) and not FileAccess.file_exists(_receipt.old_work) \
		and work == Catalog.work_identity(_registered, "grassland").get("path") \
		and work.begins_with(String(_receipt.manifest).get_base_dir() + "/")


# 配布フォルダー全体を相対パスとSHAで比較する。
func _file_hashes(folder: String) -> Dictionary:
	var found := {}
	for filename: String in DirAccess.get_files_at(folder):
		found[filename] = FileAccess.get_sha256(folder.path_join(filename))
	for subfolder: String in DirAccess.get_directories_at(folder):
		var nested := _file_hashes(folder.path_join(subfolder))
		for filename: String in nested:
			found[subfolder.path_join(filename)] = nested[filename]
	return found


func _write_json(path: String, data: Dictionary) -> bool:
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return false
	out.store_string(JSON.stringify(data))
	out.close()
	return true
