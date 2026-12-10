extends "res://tests/editor_split_overlays.gd"
# #812：斜め画面の筆のまわりの数字。今さわっているマスの座標だけを「x 22」「y 15」と出す。

const Guides := preload("res://scripts/editor/canvas_guides.gd")


func _initialize() -> void:
	check("数字に軸の名前が付く（x）", Guides.projected_label(0, 22) == "x 22")
	check("数字に軸の名前が付く（y）", Guides.projected_label(1, 15) == "y 15")
	await launch()
	ed.set_mode("height")
	ed.set_view_mode("iso")
	await settle()
	var cell := Vector2i(12, 9)
	var at := pos_at(cell)
	await motion(at, root.get_mouse_position())
	await settle()
	await RenderingServer.frame_post_draw
	check("今さわっているマスが取れている", ed._hover == cell)
	var shot_path := OS.get_environment("SHOT_PATH")
	if not shot_path.is_empty():
		var image := root.get_texture().get_image()
		image.get_region(Rect2i(Vector2i(at) - Vector2i(200, 140), Vector2i(400, 280))).save_png(shot_path)
	await finish("斜め画面の定規の数字")
