# #835：試験戦闘の編成で、攻めの方角を配置区域のある方角から選び、区域が無い役割を知らせる。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const FIXTURE := "user://test_battle_zone_direction.json"
const FIXTURE_FULL := "user://test_battle_zone_direction_full.json"
const LABEL := "試験戦闘の編成…"

var passed := 0
var failed := 0


class TrialEditor extends "res://scripts/editor/editor_main.gd":
	func _launch_test_battle(_args: PackedStringArray) -> int:
		return 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var remembered := "user://test_battle_setup.cfg"
	var had_memory := FileAccess.file_exists(remembered)
	var memory := FileAccess.get_file_as_bytes(remembered) if had_memory else PackedByteArray()
	# 前回の方角は東、とする（区域の無い方角が覚えてあっても区域のある方角を選ぶか）。
	var stored := ConfigFile.new()
	stored.set_value("last", "setup", {"attack_dir": "east", "teams": []})
	stored.save(remembered)
	var editor := TrialEditor.new()
	root.add_child(editor)
	await process_frame

	# 1) 西から攻める区域が2つ、守り側の区域は無い。
	_write([_zone(0, "attack", "west", Rect2i(2, 4, 5, 6)), _zone(0, "attack", "west", Rect2i(2, 14, 5, 6))])
	_check(editor.open_tab(FIXTURE) >= 0, "西の攻め側の区域だけの地図を開く")
	editor.set_mode("object")
	await process_frame
	var dialog := await _open_from_map_menu(editor)
	if _check(dialog != null, "編成の窓を開く"):
		var direction := dialog.find_child("TrialAttackDirection", true, false) as OptionButton
		var note := dialog.find_child("TrialZoneNote", true, false) as Label
		var dots := dialog.find_child("TrialPlacementPreview", true, false) as Control
		_check(direction.get_item_text(0) == "西（区域あり）", "区域のある方角が先頭に「（区域あり）」で並ぶ")
		_check(String(direction.get_item_metadata(direction.selected)) == "west", "前回が東でも、区域のある西を選ぶ")
		_check(note.visible and note.text.contains("守り側の配置区域がありません") and not note.text.contains("攻め側の配置区域がありません"), "守り側の区域が無いことを知らせる")
		var west := Vector2.ZERO
		if _check(dots != null and dots.markers.size() == 2, "初期編成の2部隊を小地図に表示する"):
			west = dots.markers[0].at
			_check(Rect2i(2, 4, 5, 6).has_point(Vector2i(west.floor())), "攻めの点が指定された西の区域に出る")
		for i in direction.item_count:
			if direction.get_item_metadata(i) == "east":
				direction.select(i)
				direction.item_selected.emit(i)
		_check(note.text.contains("東の攻め側の配置区域がありません") and note.text.contains("東の端"), "区域の無い東を選ぶと、東の端に並ぶと知らせる")
		if dots != null and dots.markers.size() == 2:
			_check(dots.markers[0].at.x > west.x and dots.markers[0].team == 0 and dots.markers[1].team == 1,
				"東を選ぶと攻めの点が東へ移り、攻めと守りを区別する")
			(dialog.find_child("TrialAddAttack", true, false) as Button).pressed.emit()
			_check(dots.markers.size() == 3, "攻めの部隊を足すと小地図の点も増える")
		var jump := dialog.find_child("TrialEditDeployment", true, false) as Button
		if _check(jump != null and jump.visible, "区域が足りない場合に配置区域の道具へのボタンを出す"):
			var capture := OS.get_environment("VAHREN_TRIAL_DEPLOY_CAPTURE")
			if not capture.is_empty() and DisplayServer.get_name() != "headless":
				await process_frame
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png(capture) == OK, "小地図と区域へ移るボタンを画面写真に残す")
			jump.pressed.emit()
			await process_frame
			_check(editor.find_child("TestBattleSetup", true, false) == null and editor.mode == "region"
				and editor.tool_i == editor._tool_numbers.tool_deploy, "編成窓を閉じて区域・配置の配置区域の道具へ移る")
		else:
			dialog.get_cancel_button().pressed.emit()
		await process_frame

	# 2) 東の攻め側と守り側の区域がそろった地図では、知らせは出ない。
	_write([_zone(0, "attack", "east", Rect2i(26, 8, 5, 6)), _zone(1, "defend", "any", Rect2i(10, 8, 6, 6))], FIXTURE_FULL)
	_check(editor.open_tab(FIXTURE_FULL) >= 0, "区域のそろった地図を開く")
	editor.map.deploy[0].team = -2
	editor.map.deploy[1].team = -2
	editor.set_mode("object")
	await process_frame
	dialog = await _open_from_map_menu(editor)
	if _check(dialog != null, "編成の窓をもう一度開く"):
		var direction := dialog.find_child("TrialAttackDirection", true, false) as OptionButton
		var note := dialog.find_child("TrialZoneNote", true, false) as Label
		var dots := dialog.find_child("TrialPlacementPreview", true, false) as Control
		_check(String(direction.get_item_metadata(direction.selected)) == "east" and not note.visible, "負の陣営番号も実際の配置どおり両陣営共通の区域として扱う（%s）" % note.text)
		var jump := dialog.find_child("TrialEditDeployment", true, false) as Button
		_check(jump != null and not jump.visible and dots != null and dots.markers.size() == 2,
			"区域がそろっていれば案内を隠し、配置点は表示する")
		dialog.get_cancel_button().pressed.emit()
		await process_frame
	DirAccess.remove_absolute(FIXTURE)
	DirAccess.remove_absolute(FIXTURE_FULL)
	editor.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(remembered))
	if had_memory:
		var back := FileAccess.open(remembered, FileAccess.WRITE)
		back.store_buffer(memory)
		back.close()
	print("試験戦闘の方角と配置区域　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _write(zones: Array, path := FIXTURE) -> void:
	var data := Map.blank_dict(34, 24)
	data.name = "方角の点検"
	data.deploy = zones
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(data))
	file.close()


func _zone(team: int, role: String, direction: String, box: Rect2i) -> Dictionary:
	return {"team": team, "role": role, "dir": direction, "name": role, "hold": true,
		"rect": [[box.position.x, box.position.y], [box.end.x - 1, box.end.y - 1]]}


func _open_from_map_menu(editor: TrialEditor) -> ConfirmationDialog:
	# 起動時に復元の確認が出ていれば「後で」で閉じる（編成の窓は確認に答えてから開くため）。
	var waiting = editor.autosave.recovery
	if is_instance_valid(waiting) and waiting.visible:
		waiting.hide()
		await process_frame
	var band: Node = editor.find_child("HeightMenuBar", true, false)
	if band != null:
		for node in band.get_children():
			if node is MenuButton and node.text == "地図":
				var popup: PopupMenu = node.get_popup()
				for index in popup.item_count:
					if popup.get_item_text(index) == LABEL:
						popup.id_pressed.emit(popup.get_item_id(index))
						await process_frame
						return editor.find_child("TestBattleSetup", true, false) as ConfirmationDialog
	return null


func _check(condition: bool, title: String) -> bool:
	print(("OK " if condition else "NG ") + title)
	if condition:
		passed += 1
	else:
		failed += 1
	return condition
