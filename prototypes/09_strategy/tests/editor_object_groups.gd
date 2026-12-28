# 置いた物の一組（object_groups.gd）：一組にする・ほどく、押したときの選び方、写したときの名前の付け替え、組み物を置くと一組、保存と読み直し。
extends SceneTree

const MapData := preload("res://scripts/battle_map.gd")
const Ops := preload("res://scripts/editor/object_edit_ops.gd")
const Groups := preload("res://scripts/object_groups.gd")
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
	for i in 4: await process_frame
	ed.replace_map(MapData.blank_dict(32, 24), false)
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	tool._choose_mode(tool.Mode.SELECT)
	ed.begin_edit()
	ed.place_object("crates", Vector2i(5, 5))
	ed.place_object("barrel", Vector2i(6, 5))
	ed.place_object("sign", Vector2i(7, 5))
	ed.place_object("tree_round", Vector2i(12, 8))
	ed.end_edit("試験の準備")
	tool.object_selection.keep(ed, [0, 1, 2])
	tool._update_selection_details()
	await process_frame
	var make: Button = tool._inspector.find_child("ObjectGroupMake", true, false)
	check("二つ以上選ぶと「一組にする」がある", make != null)
	if make != null: make.pressed.emit()
	var g := String(ed.map.objects[0].get("group", ""))
	check("三つが同じ一組になる", g != "" and ed.map.objects[1].group == g and ed.map.objects[2].group == g and not ed.map.objects[3].has("group"))
	check("一組の物は、物ごとの定義のまま（当たり・壊れ方は変わらない）", ed.map.objects[0].def == ed.map.object_defs.crates and ed.map.objects[1].def == ed.map.object_defs.barrel)
	# 押したときの選び方
	check("一打目は組の全部を選ぶ", Groups.click(ed.map.objects, 1, [], false) == [0, 1, 2])
	check("組の全部を選んだまま同じ所を押すと、その物だけ", Groups.click(ed.map.objects, 1, [0, 1, 2], true) == [1])
	check("組でない物は一つだけ", Groups.click(ed.map.objects, 3, [], false) == [3])
	# 動かす・写す
	check("組ごと動かせる", Ops.move(ed, [0, 1, 2], Vector2i(0, 2)) == "" and int(ed.map.objects[0].y) == 7 and int(ed.map.objects[2].y) == 7)
	var clip: Array = [Ops.copy_of(ed.map.objects[0]), Ops.copy_of(ed.map.objects[1]), Ops.copy_of(ed.map.objects[2])]
	var placed := Ops.paste(ed, clip, Ops.anchor_of(clip), Vector2i(5, 14))
	var g2 := String(ed.map.objects[placed[0]].get("group", ""))
	check("写した組は新しい一組になる", placed.size() == 3 and g2 != "" and g2 != g and placed.all(func(k: int) -> bool: return ed.map.objects[k].group == g2))
	check("元の組は三つのまま", Groups.members(ed.map.objects, 0).size() == 3)
	# 保存と読み直し
	var saved: Dictionary = ed.map_for_save()
	check("一組の名前を保存する", saved.objects[0].get("group") == g and not saved.objects[3].has("group"))
	ed.replace_map(saved, false)
	check("開き直しても一組のまま", Groups.members(ed.map.objects, 0).size() == 3)
	# ほどく
	tool.object_selection.keep(ed, [0, 1, 2])
	tool._update_selection_details()
	await process_frame
	var free: Button = tool._inspector.find_child("ObjectGroupFree", true, false)
	check("一組を選ぶと「組をほどく」がある", free != null)
	if free != null: free.pressed.emit()
	check("ほどくと一組の印が消える", not ed.map.objects[0].has("group") and not ed.map.objects[2].has("group"))
	ed.undo()
	check("取り消すと一組に戻る", String(ed.map.objects[0].get("group", "")) == g)
	print("物の一組：成功 %d、失敗 %d" % [ok, ng])
	quit(1 if ng > 0 else 0)
