# 置いた物のイベント名を編集し、地図の読み直しと複製後の参照を確かめる。
extends SceneTree

const MapData := preload("res://scripts/battle_map.gd")
const Ops := preload("res://scripts/editor/object_edit_ops.gd")
const Clipboard := preload("res://scripts/editor/clipboard.gd")
var ok := 0
var ng := 0


func check(label: String, passed: bool) -> void:
	if passed:
		ok += 1
	else:
		ng += 1
	print("OK " if passed else "NG ", label)


func _initialize() -> void:
	await process_frame
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 4:
		await process_frame
	ed.replace_map(MapData.blank_dict(32, 24), false)
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	tool._choose_mode(tool.Mode.SELECT)
	ed.begin_edit()
	ed.place_object("tree_round", Vector2i(5, 5))
	ed.place_object("tree_round", Vector2i(11, 6))
	ed.end_edit("試験の準備")
	tool.object_selection.keep(ed, [0])
	tool._update_selection_details()
	await process_frame
	var field: LineEdit = tool._inspector.find_child("ObjectEventName", true, false)
	check("ひとつ選んだときだけ名前欄がある", field != null)
	check("地図からイベント名で物を探せる", ed.map.has_method("object_by_event_name"))
	if field != null and ed.map.has_method("object_by_event_name"):
		field.text = "  北の見張り木  "
		field.text_submitted.emit(field.text)
		check("前後の空白を除いて名前を登録", ed.map.object_by_event_name("北の見張り木").get("x", -1) == 5)
		ed.undo()
		check("取り消すと名前が消える", ed.map.object_by_event_name("北の見張り木").is_empty())
		ed.redo()
		check("やり直すと名前が戻る", ed.map.object_by_event_name("北の見張り木").get("x", -1) == 5)
		tool.object_selection.keep(ed, [1])
		tool._update_selection_details()
		await process_frame
		field = tool._inspector.find_child("ObjectEventName", true, false)
		if field != null:
			field.text = "北の見張り木"
			field.text_submitted.emit(field.text)
		check("重複名を追加しない", not ed.map.objects[1].has("event_name") and ed.map.object_by_event_name("北の見張り木").get("x", -1) == 5)
		check("移動しても参照できる", Ops.move(ed, [0], Vector2i(1, 0)) == "" and ed.map.object_by_event_name("北の見張り木").get("x", -1) == 6)
		check("種類を変えても参照できる", Ops.replace(ed, [0], "tree_pine") == "" and ed.map.object_by_event_name("北の見張り木").get("id", "") == "tree_pine")
		var copied := Ops.copy_of(ed.map.objects[0])
		check("物の複製で名前を複製しない", not copied.has("event_name"))
		var pasted := Ops.paste(ed, [ed.map.objects[0]], Vector2i(6, 5), Vector2i(20, 6))
		check("物の貼付で名前を複製しない", pasted.size() == 1 and not ed.map.objects[pasted[0]].has("event_name"))
		var clip := Clipboard.new()
		clip.copy(ed.map, Rect2i(5, 4, 4, 4))
		check("範囲の写しで名前を複製しない", clip.objects.size() == 1 and not clip.objects[0].has("event_name"))
		var saved: Dictionary = ed.map_for_save()
		check("名前つきの物だけに保存欄を追加", saved.objects[0].get("event_name") == "北の見張り木" and not saved.objects[1].has("event_name"))
		ed.replace_map(saved, false)
		check("地図を開き直しても名前が同じ", ed.map.object_by_event_name("北の見張り木").get("x", -1) == 6)
		tool.object_selection.keep(ed, [0, 1])
		tool._update_selection_details()
		await process_frame
		check("複数選んだ場合は名前欄を出さない", tool._inspector.find_child("ObjectEventName", true, false) == null)
		tool.object_selection.keep(ed, [0])
		tool._update_selection_details()
		await process_frame
		field = tool._inspector.find_child("ObjectEventName", true, false)
		if field != null:
			field.text = "  "
			field.text_submitted.emit(field.text)
		check("空欄で名前だけを外す", not ed.map.objects[0].has("event_name") and ed.map.objects[0].id == "tree_pine")
		ed.undo()
		var stored: Dictionary = ed.map_for_save()
		stored.objects[1].event_name = "北の見張り木"
		ed.replace_map(stored, false)
		check("手書きの重複では誤った物を返さない", ed.map.object_by_event_name("北の見張り木").is_empty())
	ed.queue_free()
	for i in 3:
		await process_frame
	print("物のイベント名：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
