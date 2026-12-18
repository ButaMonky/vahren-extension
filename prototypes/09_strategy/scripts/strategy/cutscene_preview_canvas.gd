# プレビュー編集のスクロール量は作品や再生用カメラに含めない。
extends "cutscene_canvas.gd"

const RectClip := preload("cutscene_preview_rectangular_clip.gd")
const Orientation := preload("cutscene_preview_orientation_flip.gd")

var pan := Vector2.ZERO
var author_text_arrival: Callable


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
	preload("cutscene_preview_fade.gd").apply(frame, shot, _inside_composition)
	RectClip.stamp(frame, shot, _inside_composition)
	Orientation.stamp(frame, shot, _inside_composition)
	preload("cutscene_preview_object_blink.gd").stamp(frame, shot, _inside_composition)
	var grayscale: Array = frame.pose.grayscale_regions
	if not _inside_composition and not grayscale.is_empty() and float(grayscale[0].pose.strength) > 0.0:
		# 作品の辞書は同じまま変わるため、描く範囲を毎回の下見の姿勢に値で残す。
		# 発光の子画面にも親から同じ今回の姿勢を渡す。共有・個別の再生用Canvasは変更しない。
		var region: Dictionary = grayscale[0].track.region
		var rect := Rect2(region.x, region.y, region.width, region.height)
		if rect.is_finite():
			grayscale[0].pose["_preview_grayscale_rect"] = Rect2(Vector2.ZERO, FRAME).intersection(rect)
	return super._apply_frame(frame, resolution, force)


# 下見だけの矩形クリッピング・反転は専用の描き方に回す。
func _draw_portrait(frame: Dictionary, view: Transform2D, camera: Transform2D, painter: CanvasItem) -> void:
	if frame.pose.has(RectClip.MARK) and not _upper_member(frame):
		_draw_rectangular_clip(frame, view, camera, painter)
		return
	if frame.pose.has(Orientation.MARK) and not _upper_member(frame):
		_draw_orientation_flip(frame, view, camera, painter)
		return
	super._draw_portrait(frame, view, camera, painter)


# 元のテクスチャと支点はそのまま、見える矩形だけを従来と同じ1回の描画で出す。
func _draw_rectangular_clip(frame: Dictionary, view: Transform2D, camera: Transform2D, painter: CanvasItem) -> void:
	var texture: Texture2D
	var source: Rect2
	var foot: Vector2
	var light := 1.0
	if frame.has("figure"):
		var art := _frame_clip_art(frame)
		if art.is_empty():
			return
		texture = art.texture
		source = art.region
		foot = art.foot
	else:
		texture = _texture(frame.source)
		if texture == null:
			return
		var extent := texture.get_size()
		source = Rect2(Vector2.ZERO, extent)
		foot = extent * Vector2(0.5, 1.0)
		light = 1.0 - clampf(float(frame.pose.silhouette) / 100.0, 0.0, 1.0)
	var plan := RectClip.slice(source, Rect2(-foot, source.size), frame.pose[RectClip.MARK])
	if plan.is_empty():
		return
	painter.draw_set_transform_matrix(view * _portrait_pose_transform(frame.pose, camera))
	var ink := Color(light, light, light, clampf(frame.pose.opacity, 0.0, 1.0))
	painter.draw_texture_rect_region(texture, plan.destination, plan.source, ink, false, true)


# 反転専用の画像や別の描画面を作らず、いつもの素材を一回だけ描く。
func _draw_orientation_flip(frame: Dictionary, view: Transform2D, camera: Transform2D, painter: CanvasItem) -> void:
	var pose: Dictionary = frame.pose
	var placement := view * _portrait_pose_transform(pose, camera)
	var bits: int = pose[Orientation.MARK]
	var alpha := clampf(float(pose.opacity), 0, 1)
	if frame.has("figure"):
		var art := _frame_clip_art(frame)
		if art.is_empty():
			return
		var area := Rect2(-art.foot, art.region.size)
		painter.draw_set_transform_matrix(placement * Orientation.reflection(area, bits))
		painter.draw_texture_rect_region(art.texture, area, art.region, Color(1, 1, 1, alpha))
		return
	var texture := _texture(frame.source)
	if texture == null:
		return
	var extent := texture.get_size()
	var draw_area := Rect2(-extent * Vector2(0.5, 1.0), extent)
	var light := 1.0 - clampf(float(pose.silhouette) / 100.0, 0.0, 1.0)
	painter.draw_set_transform_matrix(placement * Orientation.reflection(draw_area, bits))
	painter.draw_texture(texture, draw_area.position, Color(light, light, light, alpha))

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
