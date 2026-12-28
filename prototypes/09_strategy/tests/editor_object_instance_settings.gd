# 置いた物ごとの設定：看板の文字、子の物を出さない・止めている。地図の欄で変え、取り消し・保存・開き直しで保たれる。
extends SceneTree

const MapData := preload("res://scripts/battle_map.gd")
const Signs := preload("res://scripts/object_signs.gd")
var ok := 0
var ng := 0


func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)


func _initialize() -> void:
	await process_frame
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 4:
		await process_frame
	ed.replace_map(MapData.blank_dict(32, 24), false)
	var sign_def: Dictionary = (ed.map.object_defs.get("tree_round", {}) as Dictionary).duplicate(true)
	sign_def["sign"] = {"text": "宿屋", "offset": [0, -30]}
	sign_def["children"] = [{"effect": "smoke", "when": "working"}]
	ed.map.object_defs["test_signboard"] = sign_def
	var lamp_def: Dictionary = (ed.map.object_defs.get("street_lamp", {}) as Dictionary).duplicate(true)
	lamp_def["light"] = {"radius": 3, "off_when_stopped": true}
	lamp_def.erase("children")
	ed.map.object_defs["test_lamp_off"] = lamp_def
	ed.map.common_object_defs = ed.map.object_defs
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	tool._choose_mode(tool.Mode.SELECT)
	ed.begin_edit()
	ed.place_object("test_signboard", Vector2i(5, 5))
	ed.place_object("tree_round", Vector2i(11, 6))
	ed.place_object("test_lamp_off", Vector2i(14, 9))
	ed.end_edit("試験の準備")
	tool.object_selection.keep(ed, [0])
	tool._update_selection_details()
	await process_frame
	var field: LineEdit = tool._inspector.find_child("ObjectSignText", true, false)
	check("看板の物には文字の欄がある", field != null)
	check("欄の薄い字は素材の文字", field != null and field.placeholder_text == "宿屋")
	if field != null:
		field.text = "酒場\\n二階"
		field.text_submitted.emit(field.text)
		check("置いた物に文字が入る（\\n は改行）", ed.map.objects[0].get("sign_text", "") == "酒場\n二階")
		check("描く文字も置いた物の文字", Signs.sign_of(ed.map.objects[0].def, ed.map.objects[0]).text == "酒場\n二階")
		ed.undo()
		check("取り消すと素材の文字に戻る", not ed.map.objects[0].has("sign_text"))
		ed.redo()
		var saved: Dictionary = ed.map_for_save()
		check("文字のある物だけ保存する", saved.objects[0].get("sign_text") == "酒場\n二階" and not saved.objects[1].has("sign_text"))
		ed.replace_map(saved, false)
		check("開き直しても文字が同じ", ed.map.objects.size() == 3 and ed.map.objects[0].get("sign_text", "") == "酒場\n二階")
	tool.object_selection.keep(ed, [0])
	tool._update_selection_details()
	await process_frame
	var stop: CheckBox = tool._inspector.find_child("ObjectStopped", true, false)
	var hide: CheckBox = tool._inspector.find_child("ObjectHideChildren", true, false)
	check("子のある物には「子を出さない」「止めている」", stop != null and hide != null)
	if stop != null:
		stop.button_pressed = true
		check("止めている印が付く", ed.map.objects[0].get("stopped") == true)
		ed.undo()
		check("取り消すと外れる", not ed.map.objects[0].has("stopped"))
		var pasted: Array = preload("res://scripts/editor/object_edit_ops.gd").paste(ed, [ed.map.objects[0]], Vector2i(5, 5), Vector2i(20, 10))
		await process_frame
		var parents: Array = ed.map.child_effects.map(func(c: Dictionary) -> Dictionary: return c._parent)
		check("写した物は自分の子を持つ（前の物の子を使い回さない）", pasted.size() == 1 and parents.size() == 2 and not is_same(parents[0], parents[1]))
		var clip = preload("res://scripts/editor/clipboard.gd").new()
		clip.copy(ed.map, Rect2i(4, 4, 4, 4))
		check("範囲の写しに内部の欄を入れない", clip.objects.size() >= 1 and not (clip.objects[0] as Dictionary).keys().any(func(k) -> bool: return String(k).begins_with("_")))
		ed.undo()
	tool.object_selection.keep(ed, [1])
	tool._update_selection_details()
	await process_frame
	check("看板でない物には文字の欄が無い", tool._inspector.find_child("ObjectSignText", true, false) == null)
	check("子の無い物には子の欄が無い", tool._inspector.find_child("ObjectHideChildren", true, false) == null)
	tool.object_selection.keep(ed, [2])
	tool._update_selection_details()
	await process_frame
	var lamp_stop: CheckBox = tool._inspector.find_child("ObjectStopped", true, false)
	check("「止めている物では消す」明かりには「止めている」がある（子を出さないは無い）", lamp_stop != null and lamp_stop.text.contains("明かり") and tool._inspector.find_child("ObjectHideChildren", true, false) == null)
	print("置いた物ごとの設定：成功 %d、失敗 %d" % [ok, ng])
	quit(1 if ng > 0 else 0)
