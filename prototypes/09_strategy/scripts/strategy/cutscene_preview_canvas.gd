# プレビュー編集のスクロール量は作品や再生用カメラに含めない。
extends "cutscene_canvas.gd"

var pan := Vector2.ZERO


func _stage_view() -> Transform2D:
	var view := super._stage_view()
	var limit := (-view.origin).max(Vector2.ZERO)
	view.origin += pan.clamp(-limit, limit)
	return view


func current_pan() -> Vector2:
	var view := _stage_view()
	return view.origin - (size - FRAME * view.x.x) * 0.5
