# #1264：戦略画面のF5が書き込みに失敗したとき、イベント表示中でも見える通知を出す。
extends SceneTree

var _passed := 0
var _failed := 0
var _bridge: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_bridge = root.get_node("Bridge")
	_bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		if button.text.begins_with("水路の街の見本を遊ぶ"):
			button.pressed.emit()
			break
	game._start_new("blue")
	var intro: Control = game._story_view
	_check(is_instance_valid(intro), "イベント表示中から始まる")
	intro._advance()

	var path: String = ProjectSettings.globalize_path(_bridge.save_path(0))
	var dir := path.get_base_dir()
	var backup := dir + "_f5test_backup"
	var had_dir := DirAccess.dir_exists_absolute(dir)
	if had_dir:
		DirAccess.rename_absolute(dir, backup)
	# 最初のセーブ（成功）。通知は出ない。
	_press_f5(game)
	_check(FileAccess.file_exists(path), "(e) 成功時は保存される")
	_check(not _notice_visible(game), "(e) 成功時は失敗表示が出ない")
	_check(String(game.core.log_lines[-1] if not game.core.log_lines.is_empty() else "").contains("すばやくセーブしました"), "(e) 成功時は従来のログ")
	var before_hash := FileAccess.get_sha256(path)
	var before_story: Dictionary = game.core.story.duplicate(true)

	# 保存先を壊す：保存ディレクトリを一時退避し、同名のファイルで塞ぐ。
	var kept := dir + "_f5test_kept"
	DirAccess.rename_absolute(dir, kept)
	var blocker := FileAccess.open(dir, FileAccess.WRITE)
	blocker.store_string("x")
	blocker.close()
	intro._advance()  # イベントを少し進めてから失敗させる
	var story_at_failure: Dictionary = game.core.story.duplicate(true)
	_press_f5(game)
	_check(_notice_visible(game), "(a) 失敗するとイベント表示中でも通知が出る")
	var text := _notice_text(game)
	_check(text.contains("保存できませんでした") and text.contains("これまでのセーブは残っています") and text.contains(_bridge.save_problem) and not _bridge.save_problem.is_empty(),
		"(a) 文面に失敗・以前のセーブ・原因が入る")
	_check(is_instance_valid(game._story_view) and game._story_view == intro, "(b) イベント表示は残る")
	_check(game.core.story == story_at_failure, "(b) 失敗でイベントの位置は変わらない")
	_press_f5(game)
	_press_f5(game)
	_check(game._save_notice_layer.find_children("*", "Label", true, false).size() == 1, "連続失敗で通知が積み上がらない")
	game._hide_save_failure()
	_check(not _notice_visible(game), "通知は隠せる（時間で消える）")

	# 障害を解く：塞いだファイルを消し、元のディレクトリに戻す。
	DirAccess.remove_absolute(dir)
	DirAccess.rename_absolute(kept, dir)
	_check(FileAccess.get_sha256(path) == before_hash, "(c) 失敗後も元のセーブは変わらない")
	game.core.story = story_at_failure.duplicate(true)
	game.core.persons[game.core.persons.keys()[0]]["exp"] = 7777
	_press_f5(game)
	_check(FileAccess.get_sha256(path) != before_hash, "(d) 障害を解くと再試行で保存できる")
	_check(not _notice_visible(game), "(d) 成功すれば失敗表示は出ない")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(saved is Dictionary and saved.get("story") == JSON.parse_string(JSON.stringify(story_at_failure)),
		"(d) 読み戻すと新しい位置になる")

	# 後始末
	if had_dir:
		_remove_tree(dir)
		DirAccess.rename_absolute(backup, dir)
	else:
		_remove_tree(dir)
	_bridge.core = null
	print("戦略F5の保存失敗通知　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _remove_tree(path: String) -> void:
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


func _press_f5(game: Node) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_F5
	key.pressed = true
	game._unhandled_input(key)


func _notice_visible(game: Node) -> bool:
	return is_instance_valid(game._save_notice_layer) and game._save_notice_layer.visible


func _notice_text(game: Node) -> String:
	return (game._save_notice_layer.get_node("SaveFailurePanel/Message") as Label).text


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗: ", label)
