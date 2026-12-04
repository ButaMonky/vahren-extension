# 試験戦闘の編成の使いやすさ（#589 前半）：窓を重ねない・見出し・配置区域の表示名。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const FIXTURE := "user://test_battle_setup_ux_map.json"

var passed := 0
var failed := 0


class TrialEditor extends "res://scripts/editor/editor_main.gd":
	func _launch_test_battle(_args: PackedStringArray) -> int:
		return 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := TrialEditor.new()
	root.add_child(editor)
	await process_frame
	var data := Map.blank_dict(24, 18)
	data.name = "編成の表示"
	var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(data))
	file.close()
	_check(editor.open_tab(FIXTURE) >= 0, "試験用の地図を開く")
	await process_frame
	_check(editor.deploy_caption({"name": "defend", "role": "defend", "team": 1, "dir": ""}) == "守り側・赤",
		"名前が defend のままなら英字を出さず役割だけ")
	_check(editor.deploy_caption({"name": "", "role": "attack", "team": 0, "dir": "east"}) == "攻め側・東から・青",
		"名前がなければ役割だけ")
	_check(editor.deploy_caption({"name": "北の門", "role": "attack", "team": 0, "dir": "north"}) == "北の門（攻め側・北から・青）",
		"作者が付けた名前は名前と役割を出す")
	# 復元の確認が出ている間は、編成の窓を重ねて出さない。
	# 起動時の復元の確認がすでに出ていればそれを使い、なければ同じ形の窓を出す（排他の窓を2つ重ねない）。
	var made := false
	var waiting = editor.autosave.recovery
	if not (is_instance_valid(waiting) and waiting.visible):
		waiting = AcceptDialog.new()
		waiting.title = "復元できる作業があります"
		editor.add_child(waiting)
		editor.autosave.recovery = waiting
		waiting.popup_centered()
		made = true
	await process_frame
	editor._open_test_battle_setup()
	await process_frame
	_check(editor.find_child("TestBattleSetup", true, false) == null, "先の確認が出ている間は編成の窓を出さない")
	waiting.hide()
	await process_frame
	await process_frame
	var dialog := editor.find_child("TestBattleSetup", true, false) as ConfirmationDialog
	_check(dialog != null, "先の確認に答えると、編成の窓を開く")
	if dialog != null:
		var headings: Array[String] = []
		for label: Label in dialog.find_children("*", "Label", true, false):
			headings.append(label.text)
		_check(headings.has("隊長の兵種") and headings.has("兵の兵種") and not headings.has("隊長"), "見出しは「隊長の兵種」「兵の兵種」")
		dialog.queue_free()
	if made:
		editor.autosave.recovery = null
		waiting.queue_free()
	DirAccess.remove_absolute(FIXTURE)
	editor.queue_free()
	await process_frame
	print("試験戦闘の編成の使いやすさ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
