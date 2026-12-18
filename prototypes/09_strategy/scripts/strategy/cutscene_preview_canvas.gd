# プレビュー編集のスクロール量は作品や再生用カメラに含めない。
extends "cutscene_canvas.gd"

const RectClip := preload("cutscene_preview_rectangular_clip.gd")
const Orientation := preload("cutscene_preview_orientation_flip.gd")


func _init() -> void:
	_ordinary_layer_effects = true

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


# 一時的な描画色で停止中の明るさ・コントラスト・彩度の変更を親の差分判定に渡す。
# 作品や再生用の姿勢には書かず、対象があるときだけ下見の表示分を複製する。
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
	if _inside_composition or frame.pose.portraits.is_empty() or (not frame.pose.glow_regions.is_empty() and _has_glow(frame.pose.glow_regions)):
		return super._apply_frame(frame, resolution, force)
	var preview := frame
	var portraits: Array = frame.pose.portraits
	for i in portraits.size():
		var item: Dictionary = portraits[i]
		if not item.has("figure") or not item.get("track", {}).has("attached_effects"):
			continue
		var effects: Array = item.track.attached_effects
		var effect: Variant = effects[0] if effects.size() == 1 else _only_enabled_color_correction(effects)
		if effect == null or not effect.enabled or effect.filter_name != "色調補正":
			continue
		var properties: Dictionary = effect.properties
		var value := float(properties.filter_00_01)
		var contrast := float(properties.filter_00_02)
		var saturation := float(properties.filter_00_06)
		if (contrast != 100.0 or saturation != 100.0) and not _uses_default_color_correction_options(effect):
			contrast = 100.0
			saturation = 100.0
		if (value == 100.0 and contrast == 100.0 and saturation == 100.0) or _needs_portrait_surface(item) \
				or item.track.has("trail") or item.has("trail_key") or item.has("trails"):
			continue
		var flags := Cuts.heading_flags(item.track)
		if flags.upper or flags.light or item.track.has("mask") or frame.get("clip_runs", {}).has(item.id):
			continue
		if frame.pose.get("clip_masks", []).any(func(run: Dictionary) -> bool: return item.id in run.targets):
			continue
		if is_same(preview, frame):
			preview = frame.duplicate()
			preview.pose = frame.pose.duplicate()
			preview.pose.portraits = portraits.duplicate()
		var copy := item.duplicate()
		copy.pose = item.pose.duplicate()
		var c: Color = copy.pose.get("color", Color.WHITE)
		var gain := value / 100.0
		if contrast == 100.0 and saturation == 100.0:
			copy.pose["_preview_tint"] = Color(minf(c.r * gain, 1.0), minf(c.g * gain, 1.0), minf(c.b * gain, 1.0))
		else:
			# 明るさとコントラストに彩度を重ね、RGB の範囲を最後に一度だけ制限する。
			var strength := contrast / 100.0
			var slope := strength * gain
			var bias := 0.5 * (1.0 - strength)
			var red := c.r * slope + bias
			var green := c.g * slope + bias
			var blue := c.b * slope + bias
			if saturation != 100.0:
				# 通常図形の編集下見向け RGB 近似。色空間の実装や素材 α の変更は行わない。
				var gray := red * 0.299 + green * 0.587 + blue * 0.114
				var mix := saturation / 100.0
				red = lerpf(gray, red, mix)
				green = lerpf(gray, green, mix)
				blue = lerpf(gray, blue, mix)
			copy.pose["_preview_tint"] = Color(clampf(red, 0.0, 1.0),
				clampf(green, 0.0, 1.0), clampf(blue, 0.0, 1.0))
		preview.pose.portraits[i] = copy
	return super._apply_frame(preview, resolution, force)


# 無効な付加は描画対象に数えない。有効な他種や2件目で止め、一覧は作り直さない。
static func _only_enabled_color_correction(effects: Array) -> Variant:
	var picked: Variant = null
	for effect: Dictionary in effects:
		if not effect.enabled:
			continue
		if picked != null or effect.filter_name != "色調補正":
			return null
		picked = effect
	return picked


# 承認外の色空間・補正を設定したときは、従来の明るさだけを使う。
static func _uses_default_color_correction_options(effect: Dictionary) -> bool:
	var properties: Dictionary = effect.properties
	var options: Dictionary = effect.get("filter_options", {})
	return options.get("色空間", "YUV") == "YUV" and options.get("飽和する", true) \
		and properties.filter_00_03 == 0.0 and properties.filter_00_04 == 0.0 \
		and properties.filter_00_05 == 100.0


# 色ごとの SVG 再生成を避ける。白い図形に元の α を残し、描画時に RGB と帯の不透明度を一度だけ掛ける。
func _draw_portrait(frame: Dictionary, view: Transform2D, camera: Transform2D, painter: CanvasItem) -> void:
	if frame.pose.has(RectClip.MARK) and not _upper_member(frame):
		_draw_rectangular_clip(frame, view, camera, painter)
		return
	if frame.pose.has(Orientation.MARK) and not _upper_member(frame):
		_draw_orientation_flip(frame, view, camera, painter)
		return
	if frame.pose.has("_attached_plain_color") or not frame.pose.has("_preview_tint") or _upper_member(frame):
		super._draw_portrait(frame, view, camera, painter)
		return
	var mask := frame.duplicate()
	mask.pose = frame.pose.duplicate()
	var color: Color = frame.pose.get("color", Color.WHITE)
	mask.pose.color = Color(1, 1, 1, color.a)
	var art := _frame_clip_art(mask)
	if art.is_empty():
		return
	var tint: Color = frame.pose._preview_tint
	tint.a = clampf(frame.pose.opacity, 0.0, 1.0)
	var region: Rect2 = art.region
	painter.draw_set_transform_matrix(view * _portrait_pose_transform(frame.pose, camera))
	painter.draw_texture_rect_region(art.texture, Rect2(-art.foot, region.size), region, tint)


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
