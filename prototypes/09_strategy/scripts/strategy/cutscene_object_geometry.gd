# 描画済みの時刻と素材を使い、下見に重ねる操作枠を奥から手前へ返す。
extends RefCounted

const Canvas := preload("cutscene_canvas.gd")
const Cuts := preload("cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")


static func items(canvas: Canvas, shot: Dictionary, lock_with_layer := true) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var pose := canvas._pose
	if pose.is_empty() or not canvas.size.x or not canvas.size.y:
		return result
	var frames := {}
	for group in ["backgrounds", "portraits", "texts", "message_windows"]:
		for frame: Dictionary in pose.get(group, []):
			if not frame.has("trail_key"):
				frames[frame.id] = frame
	var editable := {}
	for track: Dictionary in shot.get("tracks", []):
		if not lock_with_layer or not track.get("locked", false):
			editable[track.id] = true
	var view := canvas._stage_view()
	var camera := canvas._camera_pose()
	for band: Dictionary in pose.get("order", []):
		if not editable.has(band.id) or not frames.has(band.id):
			continue
		var frame: Dictionary = frames[band.id]
		var p: Dictionary = frame.pose
		if float(p.opacity) <= 0.0 or float(p.get("scale", 1.0)) <= 0.0:
			continue
		var xy := Vector2(p.x, p.y)
		var world := view
		var art := {}
		match band.kind:
			"background":
				var image := canvas._texture(frame.source)
				if image == null:
					continue
				world *= canvas._background_camera(frame, camera)
				art = _image(image, Rect2(Vector2.ZERO, image.get_size()), Rect2(xy, Canvas.FRAME * float(p.scale)))
				art.quad = world * art.quad
			"portrait", Cuts.FRAME_CLIP:
				world *= camera
				art = _portrait(canvas, frame)
				if art.is_empty():
					continue
				art.quad = view * canvas._portrait_pose_transform(p, camera) * art.quad
			"message_window":
				var window_box := Rect2(xy, Vector2(float(p.width), float(p.height)))
				if not window_box.has_area():
					continue
				art.quad = view * _corners(window_box)
			"text":
				var box := _text_bounds(canvas, frame)
				if not box.has_area():
					continue
				art.quad = view * _corners(box)
			_:
				continue
		art.id = band.id
		art.position = xy
		art.world = world
		art.anchor = world * xy
		# 操作枠のつまみは今までどおり。標準描画で足した拡大率・回転（テキスト・窓・背景）はまだ枠に出さない。
		var own: Dictionary = Cuts.CHANNELS.get(band.kind, {})
		if own.has("scale"):
			art.scale = float(p.scale)
		if own.has("rotation") or (band.kind == "background" and float(p.get("rotation", 0.0)) != 0.0):
			art.rotation = float(p.rotation)
		result.append(art)
	return result


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])


static func _image(texture: Texture2D, source: Rect2, dest: Rect2) -> Dictionary:
	return {"quad": _corners(dest), "texture": texture, "source_rect": source}


static func _portrait(canvas: Canvas, frame: Dictionary) -> Dictionary:
	if not canvas._mask_available(frame.get("mask", {})):
		return {}
	if frame.has("frame_clip"):
		var tile := canvas._frame_clip_art(frame)
		if tile.is_empty():
			return {}
		return _image(tile.texture, tile.region, Rect2(-tile.foot, tile.region.size))
	if not String(frame.source).ends_with(".json"):
		var image := canvas._texture(frame.source)
		if image == null:
			return {}
		var size := image.get_size()
		return _image(image, Rect2(Vector2.ZERO, size), Rect2(-size * Vector2(0.5, 1.0), size))
	var rig := canvas._rig(frame.source)
	if rig.is_empty():
		return {}
	var p: Dictionary = frame.pose
	var sampled := Rig.sample(rig, p.clip, p.get("clip_offset", frame.offset), p.facing, null,
			p.expression, p.mouth, true, {"clip": p.expression_motion, "progress": p.expression_progress},
			Cuts.expression_axes(p))
	var rig_path := Rig.image_path(Canvas.SOURCE_BASE, frame.source)
	var points := PackedVector2Array()
	for part: Dictionary in sampled.parts:
		var image := canvas._texture(Rig.image_path(rig_path, part.image))
		if image == null and not String(part.get("mouth_fallback", "")).is_empty():
			image = canvas._texture(Rig.image_path(rig_path, part.mouth_fallback))
			part.pivot = part.mouth_fallback_pivot
		if image != null:
			points.append_array(RigArt.part_geometry(part, image.get_size()).points)
	if points.is_empty():
		return {}
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return {"quad": _corners(bounds)} if bounds.has_area() else {}


# テキストはカメラ固定。組版済みの改行・発言者名・表示済みの文字だけを囲む。
static func _text_bounds(canvas: Canvas, frame: Dictionary) -> Rect2:
	var p: Dictionary = frame.pose
	var outline := int(roundf(p.outline_size)) if p.outline_color.a > 0.0 else 0
	if p.color.a <= 0.0 and outline == 0:
		return Rect2()
	var layout := canvas._text_layout(frame.id, p.text, roundi(p.line_width), String(frame.get("font", "")))
	var font: Font = layout.font
	var end := String(p.text).length()
	if int(frame.visible_characters) >= 0:
		if layout.boundaries == null:
			layout.boundaries = TextServerManager.get_primary_interface().string_get_character_breaks(p.text, "ja")
		var limit := int(frame.visible_characters)
		var boundaries: PackedInt32Array = layout.boundaries
		if boundaries.is_empty():
			end = mini(end, limit)
		elif limit < boundaries.size():
			end = 0 if limit == 0 else boundaries[limit - 1]
	var bounds := Rect2()
	var left: bool = p.get("align", "center") == "left"
	var speaker: String = frame.get("speaker", "")
	if not speaker.strip_edges().is_empty():
		var width := canvas._text_line_width(speaker, Canvas.TEXT_SPEAKER_SIZE, font)
		var name_y: float = p.y + float(p.get("name_dy", -55.0))
		bounds = _line_box(Vector2(p.x if left else p.x - width / 2.0, name_y), width, Canvas.TEXT_SPEAKER_SIZE, font)
	for i in layout.lines.size():
		var line: Dictionary = layout.lines[i]
		if line.start >= end:
			break
		var visible := String(p.text).substr(line.start, mini(line.end, end) - int(line.start))
		if visible.strip_edges().is_empty():
			continue
		var at := Vector2(p.x if left else p.x - float(line.width) / 2.0, p.y + i * Canvas.TEXT_LINE_SPACING)
		var width := canvas._text_line_width(visible, Canvas.TEXT_FONT_SIZE, font)
		var box := _line_box(at, width, Canvas.TEXT_FONT_SIZE, font)
		bounds = bounds.merge(box) if bounds.has_area() else box
	return bounds.grow(outline) if bounds.has_area() else bounds


static func _line_box(baseline: Vector2, width: float, font_size: int, font: Font) -> Rect2:
	return Rect2(baseline - Vector2(0.0, font.get_ascent(font_size)), Vector2(width, font.get_height(font_size)))
