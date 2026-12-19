# プレビュー編集のスクロール量は作品や再生用カメラに含めない。
extends "cutscene_canvas.gd"


var pan := Vector2.ZERO
var author_text_arrival: Callable


# 編集画面本体の下見だけ。独立プレイヤーと別窓に表示を持ち替えた場合は従来どおり。
func _main_author_native_png_color() -> bool:
	return is_inside_tree() and get_viewport() == get_tree().root and _frame_buffer_preview()


func _stage_view() -> Transform2D:
	var view := super._stage_view()
	var limit := (-view.origin).max(Vector2.ZERO)
	view.origin += pan.clamp(-limit, limit)
	return view


func current_pan() -> Vector2:
	var view := _stage_view()
	return view.origin - (size - FRAME * view.x.x) * 0.5


# 色調補正などのフィルタ効果は、再生と同じ cutscene_canvas.gd の処理（cutscene_object_filter_chain.gd）で描く。
func _apply_frame(frame: Dictionary, resolution: Vector2i, force := false) -> bool:
	_stamp_author_text_arrival(frame)
	var grayscale: Array = frame.pose.grayscale_regions
	if not _inside_composition and not grayscale.is_empty() and float(grayscale[0].pose.strength) > 0.0:
		# 作品の辞書は同じまま変わるため、描く範囲を毎回の下見の姿勢に値で残す。
		# 発光の子画面にも親から同じ今回の姿勢を渡す。共有・個別の再生用Canvasは変更しない。
		var region: Dictionary = grayscale[0].track.region
		var rect := Rect2(region.x, region.y, region.width, region.height)
		if rect.is_finite():
			grayscale[0].pose["_preview_grayscale_rect"] = Rect2(Vector2.ZERO, FRAME).intersection(rect)
	return super._apply_frame(frame, resolution, force)


# 実ステージ向けの文字数だけを描画の差分判定より先に更新し、作品の本文や子画面には渡さない。
func _stamp_author_text_arrival(frame: Dictionary) -> void:
	if _inside_composition or not author_text_arrival.is_valid() or frame.pose.texts.is_empty():
		return
	var stamp: Dictionary = author_text_arrival.call(float(frame.time))
	if stamp.is_empty():
		return
	for text: Dictionary in frame.pose.texts:
		if text.id != stamp.id:
			continue
		var track: Dictionary = text.track
		var fields: Dictionary = track.get("properties", {})
		if fields.get("text", "") == stamp.body and float(fields.get("reveal_speed", 0.0)) == stamp.speed \
				and float(track.start) == stamp.start and float(track.end) == stamp.end:
			text.visible_characters = stamp.visible
		return
