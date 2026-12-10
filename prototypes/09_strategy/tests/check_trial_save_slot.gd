# #1275：制作の「試遊」で F5 しても、通常プレイのクイックセーブは変わらない。試遊の記録は試遊用の枠へ。
extends SceneTree

var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _f5(game: Node) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_F5
	key.pressed = true
	game._unhandled_input(key)

func _run() -> void:
	var bridge := root.get_node("Bridge")
	bridge.select_game_profile("")
	var game := (load("res://scenes/strategy.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	var normal_path := ProjectSettings.globalize_path(bridge.save_path(0))
	var backup := normal_path + ".trial-test-backup"
	var had_normal := FileAccess.file_exists(normal_path)
	if had_normal:
		DirAccess.rename_absolute(normal_path, backup)
	game._start_new("blue")
	_f5(game)
	check(FileAccess.file_exists(normal_path), "通常プレイの F5 は通常の枠に書く")
	var normal_sha := FileAccess.get_sha256(normal_path)
	game._open_strategy_workshop()
	var editor: Control = game.get_child(game.get_child_count() - 1)
	editor.doc.data.name = "試遊だけの名前"
	editor._play()
	check(bridge.trial_play, "試遊に入ると試遊用の枠になる")
	game._start_new("blue")
	_f5(game)
	var trial_path := ProjectSettings.globalize_path(bridge.save_path(0))
	check(trial_path != normal_path and FileAccess.file_exists(trial_path), "試遊の F5 は試遊用の枠に書く：" + trial_path)
	check(FileAccess.get_sha256(normal_path) == normal_sha, "通常プレイの枠は変わらない")
	check(String(game.core.log_lines.back()).contains("試遊用"), "試遊用の枠に保存したと知らせる")
	game._open_slots(false, true)
	check(game.dialog.find_child("TrialSaveNote", true, false) != null, "試遊中のロード一覧に「試遊用の保存枠」の説明")
	game._close_dialog()
	# 標準のシナリオへ戻ると、通常の続きからは試遊前の通常プレイ。
	game._open_title()
	var back := _find_button(game.dialog, "標準のシナリオへ")
	if back: back.pressed.emit()
	check(not bridge.trial_play and bridge.load_game(0) and bridge.core.scenario.get("name", "") != "試遊だけの名前", "標準へ戻ると通常の枠から試遊前の続きを読める")
	DirAccess.remove_absolute(trial_path)
	DirAccess.remove_absolute(normal_path)
	if had_normal:
		DirAccess.rename_absolute(backup, normal_path)
	bridge.core = null
	game.queue_free()
	await process_frame
	print("試遊の保存枠　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func _find_button(parent: Node, text: String) -> Button:
	if parent == null: return null
	for b: Button in parent.find_children("*", "Button", true, false):
		if b.text == text: return b
	return null

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
