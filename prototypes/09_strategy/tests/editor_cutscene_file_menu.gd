# 上のメニュー「ファイル」の作品の項目と「アプリケーションを再起動」を確かめる（#1563）。
# 制作画面の中では保存・別名保存・閉じる・終了が制作画面のいつもの操作になり、外では押せない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const AppMenu := preload("res://scripts/strategy/cutscene_app_menu.gd")
var failed := 0
var passed := 0
var quits := 0


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


func _enabled(menu: PopupMenu, label: String) -> bool:
	menu.about_to_popup.emit()
	var i := _index(menu, label)
	return i >= 0 and not menu.is_item_disabled(i)


func _choose(menu: PopupMenu, label: String) -> void:
	if not _enabled(menu, label):
		_check(false, "選択できない " + label)
		return
	menu.index_pressed.emit(_index(menu, label))


func _file_menu(board: Control) -> PopupMenu:
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	return (bar.get_child(0) as MenuButton).get_popup()


func _count_quit() -> void:
	quits += 1


func _run() -> void:
	root.size = Vector2i(1600, 900)
	root.gui_embed_subwindows = true
	await _settle()
	# 制作画面の外：作品の操作は押せず、Ex に無い仕組みの2項目は説明を出す。
	var alone := Board.new()
	root.add_child(alone)
	alone.edit_shot({"duration": 2.0, "tracks": []})
	await _settle()
	var file := _file_menu(alone)
	for label: String in ["プロジェクトを新規作成", "プロジェクトを開く", "プロジェクトを閉じる", "プロジェクトを保存", "プロジェクトを別名で保存", "プロジェクトを保存して終了", "終了"]:
		_check(not _enabled(file, label), "制作画面の外では押せない " + label)
	_choose(file, "最近使ったプロジェクト")
	await _settle()
	var note := alone.get_node_or_null(NodePath(AppMenu.DIALOG_NAME)) as AcceptDialog
	_check(note != null and (note.get_node("Body") as RichTextLabel).text.contains("開く"), "最近使った作品の説明")
	alone.queue_free()
	await _settle()
	# 制作画面の中：イベント編集のカットエディターから作品を保存し、閉じ、終了する。
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "ev", "name": "試験", "start": "a", "nodes": [
		{"id": "a", "kind": "shot", "next": "done", "shot": {"duration": 2.0, "tracks": []}}, {"id": "done", "kind": "end"}]}]
	data.intro_events = {"blue": "ev"}
	var map := Editor.new()
	map.initial_data = data
	map.quit_action = _count_quit
	root.add_child(map)
	await _settle()
	var events: Control = map._open_events("ev", "a")
	await _settle()
	var board: Control = events._shot
	file = _file_menu(board)
	for label: String in ["プロジェクトを新規作成", "プロジェクトを開く", "プロジェクトを閉じる", "プロジェクトを保存", "プロジェクトを別名で保存", "プロジェクトを保存して終了", "終了"]:
		_check(_enabled(file, label), "制作画面の中では押せる " + label)
	var path := ProjectSettings.globalize_path("user://test_cutscene_file_menu_%d.json" % OS.get_process_id())
	map._path = path
	# 開いたファイルとの食い違いの確認（#1267）は、この試験の新しい保存先では使わない。
	map._disk_hash = ""
	_choose(file, "プロジェクトを保存")
	await _settle()
	_check(FileAccess.file_exists(path) and not map._dirty, "作品を保存する %s %s %s" % [FileAccess.file_exists(path), map._dirty, map._status.text])
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	_choose(edit, "アプリケーションを再起動")
	await _settle()
	_check(quits == 0 and map._status.text.contains("再起動できません"), "閉じても終了しない作りでは再起動しない")
	_choose(file, "終了")
	await _settle()
	_check(quits == 1, "保存済みなら終了する")
	_choose(file, "プロジェクトを閉じる")
	await _settle()
	_check(not is_instance_valid(events) or events.is_queued_for_deletion(), "イベント編集を閉じて地図へ戻る")
	DirAccess.remove_absolute(path)
	print("ファイルメニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
