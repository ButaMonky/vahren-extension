# 演出の背景・立ち絵を差し替えるとき、読めない素材で元の素材を失わない（#1199 #1202）。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://asset-guard-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var good_a := _png(folder.path_join("a.png"), Color.RED)
	var good_b := _png(folder.path_join("b.png"), Color.BLUE)
	var broken_png := _text(folder.path_join("壊れ.png"), "画像ではない")
	var empty_png := _text(folder.path_join("空.png"), "")
	var broken_json := _text(folder.path_join("壊れ.json"), "{ 構文が不正")
	var other_json := _text(folder.path_join("別.json"), '{"hello": 1}')
	var good_json := folder.path_join("motion.json")
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/motions/workshop_spearman/motion.json"), good_json)
	var editor := Editor.new()
	editor.initial_data = Data.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	editor._open_events()
	var events = editor.get_child(editor.get_child_count() - 1)
	events.add_event()
	events.add_node("shot")
	for i in events._event().nodes.size():
		if events._event().nodes[i].kind == "shot":
			events.select_node(i)
	await process_frame
	var cut = events._shot
	# 背景
	cut.add_track("background")
	var background: Dictionary = cut.shot.tracks.back()
	_check(background.get("source", "") == "", "新しい背景の帯は素材なし")
	await _pick(cut, background, broken_png)
	_check(background.get("source", "") == "" and not _can_undo_pick(cut), "素材なしの帯に読めないPNGを登録しない")
	await _pick(cut, background, good_a)
	_check(background.source == good_a, "正常なPNGは設定できる")
	var history := _history(cut)
	for bad in [broken_png, empty_png]:
		await _pick(cut, background, bad)
		_check(background.source == good_a and _history(cut) == history, "読めないPNG（%s）で元の背景と履歴が変わらない" % bad.get_file())
		_check(_has_message(cut, bad.get_file()), "ファイル名と選び直しを表示する（%s）" % bad.get_file())
	await _pick(cut, background, good_b)
	_check(background.source == good_b and cut.can_undo_edit(), "有効なPNGへ差し替えられる")
	cut.undo_edit()
	background = cut.shot.tracks[cut.shot.tracks.size() - 1]
	_check(background.source == good_a, "取り消しで前のPNGへ戻る")
	# 立ち絵
	cut.add_track("portrait")
	var portrait: Dictionary = cut.shot.tracks.back()
	await _pick(cut, portrait, good_a)
	_check(portrait.source == good_a, "立ち絵にPNGを設定できる")
	history = _history(cut)
	for bad in [broken_json, other_json, broken_png]:
		await _pick(cut, portrait, bad)
		_check(portrait.source == good_a and _history(cut) == history, "読めない立ち絵の素材（%s）で元の絵が変わらない" % bad.get_file())
	await _pick(cut, portrait, good_json)
	_check(portrait.source == good_json, "正しい動きの文書は選べる")
	await _pick(cut, portrait, good_a)
	_check(portrait.source == good_a, "動きの文書からPNGへ戻せる")
	# 取り消しは1段ずつ
	editor.queue_free()
	await process_frame
	DirAccess.remove_absolute(folder)
	print("演出の素材差し替えの保護　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _pick(cut, track: Dictionary, path: String) -> void:
	cut._choose_asset(track)
	var chooser: FileDialog = null
	for child in cut.get_children():
		if child is FileDialog and not child.is_queued_for_deletion():
			chooser = child
	if chooser == null:
		_check(false, "素材の選択窓が開く")
		return
	chooser.file_selected.emit(path)
	await process_frame


func _history(cut) -> Array:
	return [cut.can_undo_edit(), cut.can_redo_edit(), cut.shot.duplicate(true)]


func _can_undo_pick(cut) -> bool:
	return cut.can_undo_edit() and cut.shot.tracks.back().get("source", "") != ""


func _has_message(cut, file: String) -> bool:
	for node in cut._fields.get_children():
		if node is Label and node.text.contains(file) and node.text.contains("選び直"):
			return true
	return false


func _png(path: String, color: Color) -> String:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.save_png(path)
	return path


func _text(path: String, text: String) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
