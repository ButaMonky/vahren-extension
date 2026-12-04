extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
const UPDATED := "試戦で読み込む編集中の槍兵"


class TrialEditor extends "res://scripts/editor/editor_main.gd":
	var result := -1
	var output: Array = []

	func _launch_test_battle(args: PackedStringArray) -> int:
		var command := PackedStringArray(["--headless", "--script", "res://tests/check_motion_trial.gd", "--quit-after", "140"])
		for arg: String in args:
			if arg != "res://scenes/main.tscn":
				command.append(arg)
		result = OS.execute(OS.get_executable_path(), command, output, true)
		return 1 if result == 0 else -1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("editor_preview="):
			_run_battle()
			return
	var editor := TrialEditor.new()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	await process_frame
	var maker = editor.motion_maker
	maker.draft.name = UPDATED
	var button: Button = null
	for child in maker._toolbar.find_children("*", "Button", true, false):
		if child is Button and child.text == "試験戦闘で確認":
			button = child
			break
	if button != null:
		button.pressed.emit()
	var child_log := "".join(editor.output)
	var passed := editor.result == 0 and child_log.contains("trial draft received")
	if not passed:
		print("NG: ", child_log)
	editor.free()
	await process_frame
	print("編集中の動きで試験戦闘　成功 %d、失敗 %d" % [int(passed), int(not passed)])
	quit(0 if passed else 1)


func _run_battle() -> void:
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var unit_type: int = game.sim.utype[0]
	var trial: Dictionary = game.sim.motion_rigs.get(unit_type, {})
	var passed: bool = (trial.get("data", {}).get("name") == UPDATED and trial.get("path") == SAMPLE
		and game.sim.type_ids[unit_type] == "workshop_spearman")
	print("trial draft received" if passed else "NG: trial has no edited rig")
	game.free()
	quit(0 if passed else 1)
