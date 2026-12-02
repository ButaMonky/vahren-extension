# マップギミックの実際の設定欄で、項目ごとの曲線と再生・履歴・保存を確かめる。
extends SceneTree

const Keys := preload("res://scripts/keyframes.gd")
var passed := 0
var failed := 0


func check(label: String, condition: bool) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	await process_frame
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for frame in 4:
		await process_frame
	var tool_number: int = editor._tool_numbers.tool_gimmick
	editor._select_tool(tool_number)
	var tool = editor.tools[tool_number]
	var tracks: Array = tool.tracks()
	var screen := tracks.find_custom(func(track: Dictionary) -> bool: return track.get("type") == "screen")
	if screen < 0:
		check("既存の嵐の台本が開ける", false)
	else:
		tool.select(screen)
		await process_frame
		var edit: Button = tool._props.find_child("MotionEaseEdit0", true, false)
		if edit == null:
			check("キーから区間の曲線を開ける", false)
		else:
			edit.pressed.emit()
			var panel: VBoxContainer = tool._props.find_child("MotionEaseEditor", true, false)
			check("キーから区間の曲線を開ける", panel != null)
			if panel != null:
				await _check_ease(editor, tool, panel, screen)
	editor.queue_free()
	await process_frame
	print("ギミックの曲線：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check_ease(editor, tool, panel: VBoxContainer, screen: int) -> void:
	var before: Array = tool.tracks()[screen].darken.duplicate(true)
	var tint: Array = tool.tracks()[screen].tint.duplicate(true)
	var preset: OptionButton = panel.get_node("MotionEasePreset")
	preset.select(5)
	preset.item_selected.emit(5)
	await process_frame
	var field := panel.find_child("MotionEaseHandle1", true, false) as SpinBox
	field.value = 1.0
	var after: Array = tool.tracks()[screen].darken
	check("選んだ暗さの区間だけにベジェを設定", after[0][2] == "curve" and after[0][3][1] == 1.0 and tool.tracks()[screen].tint == tint)
	check("次の区間に波及しない", after[1] == before[1])
	var text: String = editor.gimmick_to_text(tool.doc())
	var reopened: Dictionary = JSON.parse_string(text)
	check("書き出した台本に曲線が残る", reopened.tracks[screen].darken == after)
	tool.seek(6.0)
	for frame in 3:
		await process_frame
	var progress: Label = panel.get_node("MotionEaseProgress")
	check("区間の途中へ移動すると曲線に目印が出る", progress.text.contains("時間 50%"))
	check("曲線によって同じ時刻の暗さが変わる", Keys.sample(after, 6.0) > Keys.sample(before, 6.0))
	tool.stop()
	editor.undo()
	editor.undo()
	await process_frame
	check("元に戻すと従来のイージングと値に戻る", tool.tracks()[screen].darken == before)
	var edit_again: Button = tool._props.find_child("MotionEaseEdit0", true, false)
	edit_again.pressed.emit()
	var after_undo: VBoxContainer = tool._props.find_child("MotionEaseEditor", true, false)
	check("元に戻した後、直前の種類で開ける", after_undo != null and after_undo.get_node("MotionEasePreset").get_selected_metadata() == "inout")
