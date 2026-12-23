# プレビュー編集のスクロール量は作品や再生用カメラに含めない。
extends "cutscene_canvas.gd"


signal author_transparency_changed(active: bool)

var pan := Vector2.ZERO
var author_text_arrival: Callable
var _author_transparency_preview := false


# 動かせる量は、画面からはみ出したシーンの枠（解像度の枠）の分。
func _stage_view() -> Transform2D:
	var view := super._stage_view()
	var limit := (-(view * _view_area().position)).max(Vector2.ZERO)
	view.origin += pan.clamp(-limit, limit)
	return view


func current_pan() -> Vector2:
	return _stage_view().origin - super._stage_view().origin


# 作品の透明度はそのまま。共用描画の暗い下地だけ、この作者画面で省く。
func draws_opaque_backdrop() -> bool:
	return super.draws_opaque_backdrop() and not _author_transparency_preview


func set_author_transparency_preview(requested: bool) -> bool:
	var active := requested and editor_backdrop and not _inside_composition \
		and _glow_scene == null and _draw_depth.is_empty() and _frame_buffer_draw_pose.is_empty() \
		and _composition_count == 0 and _direct_transparency_pose(_pose)
	if active != _author_transparency_preview:
		_author_transparency_preview = active
		author_transparency_changed.emit(active)
		queue_redraw()
	return active


func _direct_transparency_pose(pose: Dictionary) -> bool:
	if pose.is_empty():
		return false
	for layer: String in ["effects", "glow_regions", "distortion_regions", "grayscale_regions", "frame_buffers", \
			"compositions", "particles", "gpu_particles", "texts", "message_windows", "choices"]:
		if not pose.get(layer, []).is_empty():
			return false
	for image: Dictionary in pose.get("backgrounds", []) + pose.get("portraits", []):
		var band: Dictionary = image.get("track", {})
		if String(image.get("source", "")).get_extension().to_lower() != "png" \
				or image.get("blend", "normal") != "normal" or not image.get("mask", {}).is_empty() \
				or image.has("trail_key") or image.has("figure") or image.has("frame_clip") \
				or not band.get("attached_effects", []).is_empty() \
				or image.get("portrait_frame", {}).get("mode", "none") != "none":
			return false
	return true


# 色調補正などのフィルタ効果は、再生と同じ cutscene_canvas.gd の処理（cutscene_object_filter_chain.gd）で描く。
func _apply_frame(frame: Dictionary, resolution: Vector2i, force := false) -> bool:
	# 下見の棋盤が効果や画面コピーの入力に入りそうなら、共用描画へ渡す前に戻す。
	if _author_transparency_preview and (not _direct_transparency_pose(frame.pose) or int(frame.get("count", 0)) != 0 \
			or not frame.get("children", []).is_empty() or not frame.get("clip_runs", {}).is_empty()):
		set_author_transparency_preview(false)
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
