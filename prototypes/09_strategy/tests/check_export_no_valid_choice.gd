# #1365：選べる選択肢がない場面があると、配布の書き出しは止まる。文字のある行を足せば成功する。作業用の保存は妨げない。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const CITY := "res://data/strategy/city_workshop.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var temp := ProjectSettings.globalize_path("user://export-no-choice-%d" % Time.get_ticks_usec())
	var parent := temp.path_join("配布")
	DirAccess.make_dir_recursive_absolute(parent)
	var scenario: Dictionary = Loader.load_json(CITY)
	scenario.name = "選択確認"
	scenario.events = [{"id": "gate", "name": "門の章", "start": "ask", "nodes": [
		{"id": "ask", "kind": "choice", "title": "門の問い", "text": "どの門へ？", "options": [_o(""), _o(" ")]},
		{"id": "done", "kind": "end", "text": "終わり"}]}]
	scenario.intro_events = {"blue": "gate"}
	var author := Editor.new()
	author.initial_data = scenario
	root.add_child(author)
	var folder := parent.path_join("作品-選択確認")

	author._export_portable_folder(parent)
	var status: String = author._status.text
	_check(not DirAccess.dir_exists_absolute(folder), "空白だけの場面ではフォルダーを作らない")
	_check(DirAccess.get_directories_at(parent).is_empty(), "親フォルダーに何も増えない")
	_check("書き出せません" in status and "門の問い" in status and "ask" in status and "選択肢に文字を入れる" in status, "場面と直し方を案内する")
	_check(not status.contains("作品を書き出しました"), "成功表示を出さない")
	# 作業用の保存は妨げない。
	var work := temp.path_join("work.json")
	_check(author.doc.save(work) == OK and FileAccess.file_exists(work), "作業用の保存はできる")
	var reopened := Document.new()
	_check(reopened.open(work) == OK, "作業用の保存を再読込できる")

	# 1行に文字を入れると同じ操作が成功する（空行が残っていても止めない）。
	author.doc.data.events[0].nodes[0].options[0].label = "東へ"
	author._export_portable_folder(parent)
	_check(FileAccess.file_exists(folder.path_join("シナリオ.json")), "有効な1行があれば書き出せる（空行が混じっても可）")
	_check(author._status.text.contains("作品を書き出しました"), "成功を表示する")

	author.queue_free()
	await process_frame
	print("配布書き出しと選択肢：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _o(label: String) -> Dictionary:
	return {"label": label, "value": "", "next": "done"}


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", message)
