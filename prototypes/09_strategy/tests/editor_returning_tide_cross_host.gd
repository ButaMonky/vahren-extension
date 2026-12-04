# 作品を書いたホストと、それを再生するホストを分ける。
extends "res://tests/editor_returning_tide_authored_siege_results.gd"

const PACKAGED_MAPS := ["west_reed", "east_flat", "tide_keep"]
var _output := ""


func _run() -> void:
	var received := OS.get_environment("VAHREN_CAMPAIGN_RECEIVED")
	_output = OS.get_environment("VAHREN_CAMPAIGN_ARCHIVE")
	if not _check(received.is_empty() != _output.is_empty(), "書き出し側と受取側のどちらかを指定する"):
		quit(1)
		return
	if received.is_empty():
		await super._run()
		return

	await _play_received_package(received)
	print("別ホストでの作品再生　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# ゲーム本体の地図参照だけで通らないよう、三戦場を外部素材として指定する。
func _place(editor, entry: Dictionary) -> void:
	await super._place(editor, entry)
	if entry.id not in PACKAGED_MAPS:
		return
	var source := ProjectSettings.globalize_path(Loader.battle_map_path(entry.maps.default))
	var copy := _folder.path_join("source").path_join(source.get_file())
	if not _check(DirAccess.copy_absolute(source, copy) == OK and _press(editor, "ゲーム用の地図を選ぶ…"),
			entry.name + " の地図を外部素材として選ぶ"):
		return
	_last_file(editor).file_selected.emit(copy)
	await process_frame


func _verify_exported_play(path: String) -> void:
	var scenario: Dictionary = Loader.load_json(path)
	for id: String in PACKAGED_MAPS:
		var map: String = _entry(scenario.bases, _made_bases[id]).maps.default
		if not _check(map.begins_with("./assets/") and FileAccess.file_exists(path.get_base_dir().path_join(map.trim_prefix("./"))),
				id + "：三戦場のJSONを配布先から読む"):
			return
	if _output.is_empty():
		await super._verify_exported_play(path)
		return
	var pack := ZIPPacker.new()
	if not _check(pack.open(_output) == OK, "検証用の配布アーカイブを開く"):
		return
	var ok := _package_folder(pack, path.get_base_dir(), "")
	var manifest := {
		"bases": _made_bases, "factions": _made_factions, "chapters": _chapter_ids, "nodes": _node_ids,
	}
	ok = ok and _package_bytes(pack, MANIFEST, JSON.stringify(manifest).to_utf8_buffer())
	var close_result := pack.close()
	_check(ok and close_result == OK, "配布作品と作者が作ったIDの対応を転送用に保存する")


func _package_folder(pack: ZIPPacker, folder: String, name: String) -> bool:
	for file: String in DirAccess.get_files_at(folder):
		var relative := name.path_join(file) if not name.is_empty() else file
		if not _package_bytes(pack, relative, FileAccess.get_file_as_bytes(folder.path_join(file))):
			return false
	for directory: String in DirAccess.get_directories_at(folder):
		var relative := name.path_join(directory) if not name.is_empty() else directory
		if not _package_folder(pack, folder.path_join(directory), relative):
			return false
	return true


func _package_bytes(pack: ZIPPacker, path: String, bytes: PackedByteArray) -> bool:
	if pack.start_file(path) != OK:
		return false
	var result := pack.write_file(bytes)
	return pack.close_file() == OK and result == OK
