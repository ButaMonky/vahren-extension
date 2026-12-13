# #817：戦闘台本の当たり判定で形を「流れ」にすると道筋・前線の欄が出て、道筋を文字でも地図のクリックでも
# 書け、保存・開き直した後も残ることを作者画面で確かめる。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(Map.blank_dict(48, 36))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	await process_frame
	var hazard := _add_track(tool, "当たり判定")
	var shape := editor.find_child("GimmickTrack_shape", true, false) as OptionButton
	var sweep := editor.find_child("GimmickTrack_sweep", true, false) as OptionButton
	_check(shape != null and sweep != null and shape.get_item_text(shape.selected) == "四角"
		and sweep.get_item_text(sweep.selected).contains("今まで通り"), "新しい当たり判定は四角・今まで通りの流され方で出る")
	_check(editor.find_child("GimmickTrack_path", true, false) == null, "四角のときは流れの欄を出さない")
	if shape == null:
		_finish(editor)
		return
	for i in shape.item_count:
		if shape.get_item_text(i).begins_with("流れ"):
			shape.select(i)
			shape.item_selected.emit(i)
	await process_frame
	await process_frame
	var path := editor.find_child("GimmickTrack_path", true, false) as LineEdit
	_check(hazard.shape == "flow" and path != null, "形を流れにすると道筋の欄が出る")
	if path == null:
		_finish(editor)
		return
	path.text = "2,5 20,5 20,25"
	path.text_submitted.emit(path.text)
	_check(hazard.path == [[2, 5], [20, 5], [20, 25]], "道筋を文字で書ける：" + str(hazard.get("path")))
	tool.picking = "flow_path"
	_check(tool.status_text().begins_with("流れの道筋を足しています"), "地図で点を足している間は案内が出る")
	tool.begin_stroke(Vector2i(24, 30))
	tool.end_stroke()
	_check(hazard.path.size() == 4 and hazard.path[3] == [24, 30] and tool.picking == "flow_path", "地図のクリックで点を足せる")
	tool.pick(Vector2i.ZERO)
	_check(tool.picking == "", "右クリックで点を足すのをやめる")
	var saved: Variant = JSON.parse_string(Map.dict_to_text(editor.map_for_save()))
	editor._open_dict(saved)
	editor.set_mode("gimmick")
	tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(0)
	tool.selected = 0
	tool._build_props()
	await process_frame
	var again: Dictionary = tool.tracks()[0]
	var path_again := editor.find_child("GimmickTrack_path", true, false) as LineEdit
	_check(again.get("shape") == "flow" and path_again != null and path_again.text == "2,5 20,5 20,25 24,30",
		"保存・開き直した後も流れの道筋が残る")
	_finish(editor)


func _finish(editor: Node) -> void:
	editor.queue_free()
	for i in 4:
		await process_frame
	print("流れの道筋の作者画面（#817）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _add_track(tool: Variant, label: String) -> Dictionary:
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with(label):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	tool.selected = tool.tracks().size() - 1
	tool._build_props()
	return tool.tracks()[-1]


func _check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
		print("OK " + label)
	else:
		failed += 1
		print("NG " + label)
	return condition
