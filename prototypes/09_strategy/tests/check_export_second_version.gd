# 同じ親フォルダーへ作品を書き出し直しても、上書きせず「作品-名前 (2)」「(3)」ができることを確かめる（#1242）。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const CITY := "res://data/strategy/city_workshop.json"
const TITLE := "灯が呼ぶ水門"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var temp := ProjectSettings.globalize_path("user://export-second-%d" % Time.get_ticks_usec())
	var parent := temp.path_join("配布")
	DirAccess.make_dir_recursive_absolute(parent)
	var scenario: Dictionary = Loader.load_json(CITY)
	scenario.name = TITLE
	var author := Editor.new()
	author.initial_data = scenario
	root.add_child(author)
	var first := parent.path_join("作品-" + TITLE)
	var second := first + " (2)"
	var third := first + " (3)"

	author._export_portable_folder(parent)
	_check(FileAccess.file_exists(first.path_join("シナリオ.json")), "第1版ができる")
	_check(not DirAccess.dir_exists_absolute(second), "第1版では連番を付けない")
	var before := _hashes(first)
	_check(not before.is_empty() and _opens(first), "第1版を厳格に開き直せる")

	var added: String = author.doc.add_base("新しい拠点", Vector2(100, 100), "city", "")
	_check(not added.is_empty(), "拠点を足す")
	author._export_portable_folder(parent)
	_check(FileAccess.file_exists(second.path_join("シナリオ.json")), "「作品名 (2)」ができる")
	_check(_hashes(first) == before, "第1版のファイルは1つも変わらない")
	_check(author._status.text.contains("作品-%s (2)" % TITLE), "成功通知に実際のフォルダー名が出る")
	var doc2 := Document.new()
	_check(doc2.open(second.path_join("シナリオ.json")) == OK and not doc2.get_base(added).is_empty(), "第2版に足した拠点がある")
	var doc1 := Document.new()
	_check(doc1.open(first.path_join("シナリオ.json")) == OK and doc1.get_base(added).is_empty(), "第1版に拠点は入らない")
	_check(String(doc2.data.name) == TITLE and String(doc1.data.name) == TITLE and author.doc.data.name == TITLE, "作品名は変わらない")

	author._export_portable_folder(parent)
	_check(FileAccess.file_exists(third.path_join("シナリオ.json")), "3回目は「(3)」になる")
	_check(_hashes(first) == before, "3回目のあとも第1版は不変")

	# 連番が上限まで埋まっているときは、何も書かず理由を出す。
	for number in range(4, Editor.EXPORT_NUMBER_LIMIT + 1):
		DirAccess.make_dir_absolute("%s (%d)" % [first, number])
	author._export_portable_folder(parent)
	_check(author._status.text.contains("書き出せません") and not DirAccess.dir_exists_absolute("%s (%d)" % [first, Editor.EXPORT_NUMBER_LIMIT + 1]), "上限を超えたら止めて理由を出す")

	author.queue_free()
	await process_frame
	_remove_tree(temp)
	print("作品の書き出し第2版　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _opens(folder: String) -> bool:
	return Document.new().open(folder.path_join("シナリオ.json")) == OK


# フォルダー内の全ファイルの内容ハッシュ。
func _hashes(folder: String, prefix := "") -> Dictionary:
	var result := {}
	for leaf in DirAccess.get_files_at(folder):
		result[prefix + leaf] = FileAccess.get_sha256(folder.path_join(leaf))
	for dir in DirAccess.get_directories_at(folder):
		result.merge(_hashes(folder.path_join(dir), prefix + dir + "/"))
	return result


func _remove_tree(path: String) -> void:
	for entry in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(entry))
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	DirAccess.remove_absolute(path)


func _check(ok: bool, text: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + text)
	return ok
