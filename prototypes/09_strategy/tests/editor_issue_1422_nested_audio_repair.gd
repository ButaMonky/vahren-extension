# 壊れた共用音源を、作品検査から同名の子帯ごとに修復する。
extends "res://tests/check_broken_cutscene_audio.gd"

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")


# 検査・既存の修復窓・配布後の子の帯を同じ作品で確かめる。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_folder = ProjectSettings.globalize_path("user://nested-audio-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var shared := _folder.path_join("共用.wav")
	var good := _folder.path_join("交換用.wav")
	if _check(_save_wav(shared) and _save_wav(good), "正常なWAVを二つ作る"):
		await _exercise(shared, good)
	_finish()


# 健康な作品と同じパスを使い、二本の子帯を別々に直して配布する。
func _exercise(shared: String, good: String) -> void:
	var data := _scenario({"nested": _scene("入れ子の場面", [
		{"id": "child", "kind": "composition", "title": "波止場",
			"start": 0.25, "end": 1.0, "shot": {"duration": 1.0, "tracks": [
				_audio("first", "同名の効果音", shared, 0.1, 0.95),
				_audio("second", "同名の効果音", shared, 0.45, 1.0),
			]}},
	])})
	_check(_audio_issues(Inspector.inspect(data)).is_empty() and _save_bytes(shared, "not a wave".to_utf8_buffer()),
		"正常だった音源を同じパスで壊して検査し直す")
	var rows := _audio_issues(Inspector.inspect(data))
	var first := _issue_for(rows, "first")
	var second := _issue_for(rows, "second")
	if not _check(rows.size() == 2 and not first.is_empty() and not second.is_empty(),
		"同名の子帯ごとに一行ずつ素材修復の対象になる"):
		return
	_check(first.track == 0 and second.track == 0 and is_equal_approx(first.time, 0.35)
		and is_equal_approx(second.time, 0.70) and "読めません" in second.message,
		"親タイムラインの帯番号と時刻、音源が読めないことを保持する")
	var clipped: Dictionary = data.duplicate(true)
	clipped.events[0].nodes[0].shot.tracks[0].end = 0.6
	var clipped_rows := _audio_issues(Inspector.inspect(clipped))
	var clipped_second := _issue_for(clipped_rows, "second")
	_check(clipped_rows.size() == 2 and not clipped_second.is_empty() and not clipped_second.has("time"),
		"親が使う時間範囲の外にある音源も修復対象に残す")
	var clipped_doc := Document.new()
	clipped_doc.data = clipped
	_check(not clipped_second.is_empty() and clipped_doc.repair_asset(clipped_second, good)
		and _child_audio(clipped_doc.data, "first").source == shared,
		"親の再生範囲に入らない子帯も、その帯だけを修復できる")
	var original := FileAccess.get_sha256(shared)
	var editor := Editor.new()
	editor.initial_data = data
	root.add_child(editor)
	await process_frame
	var live: Dictionary = editor.doc.data
	var before := _issue_for(_audio_issues(Inspector.inspect(live)), "first")
	_child_audio(live, "first").locked = true
	var locked := _issue_for(_audio_issues(Inspector.inspect(live)), "first")
	_check(not editor.doc.repair_asset(locked, good), "鍵の付いた子帯の素材は変えられない")
	_child_audio(live, "first").erase("locked")
	if await _replace_from_inspection(editor, "first", good):
		_check(_child_audio(live, "first").source == good and _child_audio(live, "second").source == shared,
			"選んだ子帯だけが更新され、同じファイルを使うもう一方を保つ")
		_check(not editor.doc.repair_asset(before, good) and _audio_issues(Inspector.inspect(live)).size() == 1,
			"古い検査行を使い直せず、未修復の子帯だけが残る")
		if await _replace_from_inspection(editor, "second", good):
			_check(_audio_issues(Inspector.inspect(live)).is_empty() and FileAccess.get_sha256(shared) == original,
				"両方の修復で指摘が消え、元の音源を上書きしない")
			await _verify_package(editor.doc, good)
	editor.queue_free()
	await process_frame


# 作品検査で子の帯を見つけ、「問題の場所へ」から既存の置換操作を行う。
func _replace_from_inspection(editor: Control, id: String, path: String) -> bool:
	if not _check(Menu.press_item(editor, "作品の検査…"), "作品の検査を開く"):
		return false
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var row := -1
	if list != null:
		for index in list.item_count:
			var issue: Dictionary = list.get_item_metadata(index)
			if issue.get("track_path") == ["child", id]:
				row = index
				break
	if not _check(row >= 0, "子帯を使う指摘を選ぶ " + id):
		return false
	list.select(row)
	for button: Button in editor._project_issues.find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			break
	await process_frame
	await process_frame
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	var focused := false
	for child: Node in editor.get_children():
		if child is EventEditor and child._shot._repair_track_path == ["child", id]:
			focused = true
	if not _check(replace != null and focused, "指定された子帯へ移って素材修復窓を開く " + id):
		return false
	var window := replace.get_window()
	replace.pressed.emit()
	for chooser: FileDialog in window.find_children("*", "FileDialog", true, false):
		chooser.file_selected.emit(path)
		await process_frame
		await process_frame
		return _check(not is_instance_valid(window) or not window.visible, "選んだ子帯に正常なWAVを設定 " + id)
	return _check(false, "音源のファイル選択を開く")


# 同梱音を移設先で再生し、同じファイルが後で壊れた場合も子帯をたどる。
func _verify_package(doc, good: String) -> void:
	var package := _folder.path_join("配布")
	var moved := _folder.path_join("移設先")
	if not _check(doc.export_portable(package) == OK and DirAccess.rename_absolute(package, moved) == OK,
		"修復後に配布して移す " + doc.problem):
		return
	var path := moved.path_join("シナリオ.json")
	var opened := Document.new()
	if not _check(opened.open(path) == OK, "移設先の作品を厳格に開く"):
		return
	var wav: String = _child_audio(opened.data, "first").source
	if not _check(wav.begins_with(moved) and wav == _child_audio(opened.data, "second").source
		and DirAccess.rename_absolute(good, good + ".offline") == OK,
		"元音源がなくても同じ同梱ファイルを二本が参照する"):
		return
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.shot = opened.data.events[0].nodes[0].shot
	canvas.seek(0.8, true)
	_check(canvas._playing.size() == 2 and canvas._playing.values().all(
		func(player: AudioStreamPlayer) -> bool: return player.stream != null and player.playing),
		"移設先の二つの子帯が同梱音源で再生状態になる")
	canvas.queue_free()
	await process_frame
	var absent := wav + ".offline"
	if not _check(DirAccess.rename_absolute(wav, absent) == OK, "同梱音源の欠落を試す"):
		return
	_check(opened.open(path) != OK and "素材が見つかりません" in opened.problem,
		"既存の欠落案内を維持する")
	if not _check(DirAccess.rename_absolute(absent, wav) == OK
		and _save_bytes(wav, "replaced with invalid audio".to_utf8_buffer()), "同梱音源を名前を保ったまま壊す"):
		return
	_check(opened.open(path) != OK and "音声を開けません" in opened.problem,
		"配布後の破損を厳格な読込で指摘する")
	var editing := Document.new()
	if not _check(editing.open_for_editing(path) == OK and editing.repairing_assets
		and _audio_issues(Inspector.inspect(editing.data)).size() == 2,
		"編集用に開いて壊れた同梱音源の二つの使用箇所を検査する"):
		return
	var issues := editing.asset_issues()
	if not _check(issues.size() == 2 and DirAccess.rename_absolute(good + ".offline", good) == OK
		and editing.repair_asset(issues[0], good, true) and editing.asset_issues().is_empty(),
		"同梱音の破損を既存の一括修復で直す"):
		return
	var recovered := _folder.path_join("再配布")
	var read_again := Document.new()
	_check(editing.export_portable(recovered) == OK and read_again.open(recovered.path_join("シナリオ.json")) == OK,
		"修復した移設先の作品を再配布して厳格に開く")


# 一つの子帯をIDで照合する。
func _issue_for(rows: Array[Dictionary], id: String) -> Dictionary:
	for issue: Dictionary in rows:
		if issue.get("track_path") == ["child", id] and issue.get("route") == "repair_event":
			return issue
	return {}


# 参照の状態を作品データから読む。
func _child_audio(data: Dictionary, id: String) -> Dictionary:
	for track: Dictionary in data.events[0].nodes[0].shot.tracks[0].shot.tracks:
		if track.id == id:
			return track
	return {}
