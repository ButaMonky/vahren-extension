# #810：高さの筆は「水のマスは変えない」（既定オン）なら水のマスを動かさず、まわりの地面だけを上げる。
extends SceneTree

const Stroke := preload("res://scripts/editor/height_stroke.gd")
var ok := 0
var ng := 0


func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)


func settle() -> void:
	for i in 4: await process_frame


func paint_once(ed, c: Vector2i) -> void:
	var stroke = Stroke.new()
	stroke.start(ed, Vector2(c) + Vector2(0.5, 0.5), "筆")
	stroke.finish(ed)


func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	ed.set_mode("height")
	await settle()
	var ui = ed._height_ui
	ui.select_tool("brush")
	await settle()
	check("「水のマスは変えない」は既定でオン", ui.protect_water)
	check("筆の設定に「水のマスは変えない」がある", ed.find_child("PaintProtectWater", true, false) != null)
	ui._paint.step_limit = 0.0
	var water := Vector2i(12, 10)
	var land := Vector2i(13, 10)
	for c in [water, land]: ed.set_cell(c, "grass", 4, -1)
	ed.set_cell(water, "water", 4, -1)
	paint_once(ed, water)
	check("水のマスは高さ 4 のまま（%d）" % ed.map.h_at(water), ed.map.h_at(water) == 4)
	check("となりの地面は上がる（%d）" % ed.map.h_at(land), ed.map.h_at(land) > 4)
	ed.set_cell(land, "grass", 4, -1)
	ui.protect_water = false
	paint_once(ed, water)
	check("オフにすると水のマスも上がる（%d）" % ed.map.h_at(water), ed.map.h_at(water) > 4)
	ui.protect_water = true
	ed.set_cell(water, "water", 4, -1)
	ed.set_cell(land, "grass", 4, -1)
	var weights := Stroke.protect_liquid(ed, PackedFloat32Array())
	check("守りの重み：水は0・地面は1", weights.size() == ed.map.terrain.size() and weights[ed.map.idx(water)] == 0.0 and weights[ed.map.idx(land)] == 1.0)
	ed.queue_free()
	await settle()
	print("水を守る高さの筆の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
