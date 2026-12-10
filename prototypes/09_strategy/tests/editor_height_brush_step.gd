# #809：高さの筆は一筆ごとに少しずつ盛り、描画の高さを上限にする。C++ の計算とエディターの設定・実際の一筆を確かめる。
extends SceneTree

const SIZE := Vector2i(16, 16)
var ok := 0
var ng := 0


func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)


func one_dab(level: int, options: Dictionary) -> int:
	var heights := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	heights.fill(level)
	var engine = ClassDB.instantiate("PaintNative")
	var base := {"tool": "brush", "mode": "normal", "diameter": 3.0, "hardness": 1.0, "opacity": 1.0}
	base.merge(options, true)
	engine.begin(SIZE, heights, 64, PackedFloat32Array(), base)
	engine.dab(Vector2(8.5, 8.5))
	engine.line(Vector2(8.5, 8.5), Vector2(8.6, 8.5))
	var after: PackedInt32Array = engine.get_heights()
	engine.end()
	return after[8 * SIZE.x + 8]


func _initialize() -> void:
	await process_frame
	if not ClassDB.class_exists("PaintNative"):
		check("C++ の PaintNative を読み込める", false)
	else:
		check("上限 2 なら 4 → 6", one_dab(4, {"target": 80.0, "step_limit": 2.0}) == 6)
		check("上限 0 なら一気に 80", one_dab(4, {"target": 80.0, "step_limit": 0.0}) == 80)
		check("下げるときも 2 ずつ（100 → 98）", one_dab(100, {"target": 80.0, "step_limit": 2.0}) == 98)
		check("描画の高さを越えない（79 → 80）", one_dab(79, {"target": 80.0, "step_limit": 2.0}) == 80)
		check("加算モードには効かない", one_dab(4, {"target": 80.0, "mode": "add", "step_limit": 2.0}) == 20)
		check("消しゴムには効かない", one_dab(40, {"tool": "eraser", "target": 80.0, "step_limit": 2.0}) == 0)
		check("不透明度 50% なら 1", one_dab(4, {"target": 80.0, "step_limit": 2.0, "opacity": 0.5}) == 5)
	root.size = Vector2i(1920, 1080)
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 6: await process_frame
	ed.set_mode("height")
	for i in 6: await process_frame
	var ui = ed._height_ui
	ui.select_tool("brush")
	for i in 3: await process_frame
	check("筆の既定は一筆 2", float(ui.paint_options().step_limit) == 2.0)
	check("筆の設定に「一筆で変える高さ」がある", ed.find_child("PaintStepLimit", true, false) != null)
	for id in ["pencil", "fill", "gradient", "eraser"]:
		ui.selected_id = id
		check("%s はちょうど描画の高さにする（上限なし）" % id, float(ui.paint_options().step_limit) == 0.0)
	ui.selected_id = "brush"
	var c := Vector2i(12, 10)
	ed.set_cell(c, "", 4, -1)
	var stroke = preload("res://scripts/editor/height_stroke.gd").new()
	var seen: Array[int] = []
	for k in 3:
		stroke.start(ed, Vector2(c) + Vector2(0.5, 0.5), "筆")
		stroke.finish(ed)
		seen.append(ed.map.h_at(c))
	check("実際の一筆：4 → 6 → 8 → 10（%s）" % str(seen), seen == [6, 8, 10])
	ed.queue_free()
	for i in 3: await process_frame
	print("高さの筆の一筆の量の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
