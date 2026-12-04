# 作品を書いたホストと、それを再生するホストを分ける。
extends "res://tests/editor_returning_tide_authored_siege_results.gd"

const MANIFEST := "検証の対応.json"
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

	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_reference = Loader.load_json(REFERENCE)
	var manifest: Dictionary = Loader.load_json(received.path_join(MANIFEST))
	var path := received.path_join(SCENARIO_FILE)
	var has_ids := ["bases", "factions", "chapters", "nodes"].all(
		func(key: String) -> bool: return manifest.get(key) is Dictionary)
	if _check(has_ids and FileAccess.file_exists(path), "受領した配布作品とID対応を開く"):
		_made_bases = manifest.bases
		_made_factions = manifest.factions
		_chapter_ids = manifest.chapters
		_node_ids = manifest.nodes
		await super._verify_exported_play(path)
	print("別ホストでの作品再生　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _verify_exported_play(path: String) -> void:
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
