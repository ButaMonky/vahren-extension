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
	var has_parent_controls := false
	for track: Dictionary in shot.get("tracks", []):
		if track.get("kind", "") in [Cuts.GROUP_CONTROL, Cuts.CAMERA_CONTROL]:
			has_parent_controls = true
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
				var area := Rect2(xy, Canvas.FRAME * float(p.scale))
				art = _image(image, Rect2(Vector2.ZERO, image.get_size()), area)
				# 描くときと同じく、標準描画の行列と絵の中心でのZ軸回転を通す。
				var turn := Transform2D(deg_to_rad(float(p.get("rotation", 0.0))), area.get_center()) \
					* Transform2D(0.0, -area.get_center())
				art.quad = world * Cuts.draw_transform(p) * turn * art.quad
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
				art.quad = view * Canvas._group_matrix(frame) * _corners(window_box)
			"text":
				var box := _text_bounds(canvas, frame)
				if not box.has_area():
					continue
				art.quad = view * Canvas._group_matrix(frame) * _corners(box)
			_:
				continue
		art.id = band.id
		art.kind = band.kind
		art.position = xy
		art.world = world
		art.anchor = world * xy
		_standard(art, band.kind, p)
		# AviUtl2 2.1.21a の画面では図形も中心に R16 の中空円が出るので、種類で分けない。
		# group_transform にはテキスト自身の変形も入るので、親制御の帯の有無で限定する。
		art.xyz_simple_rotation = not has_parent_controls \
			and canvas._camera_overview == null and camera.is_equal_approx(Transform2D.IDENTITY) \
			and is_zero_approx(float(art.get("rotation", 0.0)))
		result.append(art)
	return result


# 標準描画の値と、アンカー操作に使う点と向きを足す（AviUtl2 のプレビュー編集）。
# pivot：中心座標の点（拡大・回転の支点、中心点と回転アンカーの位置）。
# local_basis：元の大きさの絵の1単位が画面でどちらへ何px進むか（中心座標の移動に使う）。
# depth：Z による縮み。移動量を作品の距離へ直すときに割る。
static func _standard(art: Dictionary, kind: String, p: Dictionary) -> void:
	if kind not in Cuts.STANDARD_DRAW_KINDS:
		return
	for prop: String in Cuts.STANDARD_DRAW_DEFAULTS:
		art[prop] = float(p.get(prop, Cuts.STANDARD_DRAW_DEFAULTS[prop]))
	var world: Transform2D = art.world
	var pivot := pivot_point(kind, p)
	art.pivot = world * _depth_point(pivot, float(art.z))
	art.depth = Cuts.STANDARD_DEPTH_FOCUS / maxf(1.0, Cuts.STANDARD_DEPTH_FOCUS + float(art.z))
	var shape := p.duplicate()
	for prop: String in ["center_x", "center_y", "center_z"]:
		shape[prop] = 0.0
	var tilt := Cuts.standard_matrix(Vector2.ZERO, shape)
	art.local_basis = Transform2D(world.basis_xform(tilt.x), world.basis_xform(tilt.y), Vector2.ZERO)
	# 背景の x / y は左上なので、絵の中心で拡大するには拡大率の差の半分だけ位置を戻す。
	art.scale_shift = Canvas.FRAME * 0.5 if kind == "background" else Vector2.ZERO


# 中心座標の点を作品の座標で返す（背景は絵の中心、窓は枠の中心、ほかは x / y）。
static func pivot_point(kind: String, p: Dictionary) -> Vector2:
	var point := Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
	if kind == "background":
		point += Canvas.FRAME * float(p.get("scale", 1.0)) * 0.5
	elif kind == "message_window":
		point += Vector2(float(p.get("width", 0.0)), float(p.get("height", 0.0))) * 0.5
	return point


static func _depth_point(point: Vector2, z: float) -> Vector2:
	return Cuts.standard_matrix(point, {"z": z}) * Vector2.ZERO


# 選んだ物の、X・Y が中間点で動く区間の道筋（AviUtl2 の移動軌跡）。
# 線は1フレームごとの中心座標の点を結び、今のカメラと舞台の向きで画面へ写す。
# 線の上の点（path_dots）は、帯の長さを16に分けたフレーム数ごと（AviUtl2 2.1.21a の画面で
# 4.73秒の帯に17点。30fps の141フレームを9フレームごとに数えた数と合う。決まりは推定）。
# 区間の点（path_points）は X・Y のキーの時刻をまとめたもの。AviUtl2 の中間点に当たり、
# 今いる区間の開始・終了と、ほかの中間点の枠を出すのに使う。
# 中間点の無い物や、X・Y が動かない物は空を返す。
const PATH_DOT_INTERVALS := 16


static func move_path(shot: Dictionary, item: Dictionary, fps := 60.0, limit := 1200) -> Dictionary:
	var track: Dictionary = {}
	for row: Dictionary in shot.get("tracks", []):
		if row.get("id") == item.get("id"):
			track = row
			break
	if track.is_empty() or not item.has("world"):
		return {}
	var start := float(track.get("start", 0.0))
	var end := maxf(start, float(track.get("end", start)))
	var origin := Cuts.key_origin(track)
	var ordered := section_times(track)
	if ordered.size() < 2:
		return {}
	var steps := maxi(1, ceili((end - start) * fps))
	var stride := maxi(1, ceili(float(steps) / float(limit)))
	var world: Transform2D = item.world
	var kind := String(track.get("kind", ""))
	var points := PackedVector2Array()
	for step in range(0, steps + stride, stride):
		var at := minf(end, start + float(mini(step, steps)) / fps)
		points.append(world * _path_point(track, kind, at - origin))
		if step >= steps:
			break
	var dots := PackedVector2Array()
	var dot_stride := maxi(1, ceili(float(steps) / float(PATH_DOT_INTERVALS)))
	for step in range(0, steps, dot_stride):
		dots.append(world * _path_point(track, kind, start + float(step) / fps - origin))
	dots.append(points[-1])
	var sections := PackedVector2Array()
	var marks := PackedVector2Array()
	var key_times := PackedFloat64Array()
	var shown := PackedByteArray()
	for at: float in ordered:
		var point := world * _path_point(track, kind, at)
		marks.append(point)
		key_times.append(at)
		var when := origin + at
		# 分割で帯の外に残ったキーも区間の決まりには使い、枠は帯の中の分だけ出す。
		shown.append(1 if when >= start - 0.0005 and when <= end + 0.0005 else 0)
		if when > start and when < end:
			sections.append(point)
	return {"path": points, "path_start": points[0], "path_end": points[-1], "path_sections": sections,
		"path_dots": dots, "path_points": marks, "path_key_times": key_times, "path_shown": shown,
		"path_origin": origin}


# X・Y のキーの時刻（曲線の基準点からの秒）を並べたもの。分割前の補間を残す帯の外のキーも含める。
static func section_times(track: Dictionary) -> Array[float]:
	var times := {}
	var keys: Dictionary = track.get("keys", {})
	for prop: String in ["x", "y"]:
		for key: Array in keys.get(prop, []):
			times[snappedf(float(key[0]), 0.000001)] = true
	var ordered: Array[float] = []
	for at: float in times.keys():
		ordered.append(at)
	ordered.sort()
	return ordered


# 今の時刻（曲線の基準点からの秒）がどの区間にあるか。中間点ちょうどでは右の区間、最後は最終区間。
static func section_index(times: Array, at: float, slack := 0.0005) -> int:
	if times.size() < 2:
		return 0
	var left := 0
	while left + 2 < times.size() and float(times[left + 1]) <= at + slack:
		left += 1
	return left


static func _path_point(track: Dictionary, kind: String, key_time: float) -> Vector2:
	var pose := Cuts._track_pose(track, key_time)
	return _depth_point(pivot_point(kind, pose), float(pose.get("z", 0.0)))


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])


static func _image(texture: Texture2D, source: Rect2, dest: Rect2) -> Dictionary:
	return {"quad": _corners(dest), "texture": texture, "source_rect": source}


static func _portrait(canvas: Canvas, frame: Dictionary) -> Dictionary:
	if not frame.has("troop"):
		return _portrait_figure(canvas, frame, {})
	# 部隊の選択枠は全員を囲む。1人で反転も無ければ、立ち絵と同じ形（透明な所の判定も同じ）。
	var troop: Dictionary = frame.troop
	var bounds := Rect2()
	for index in troop.members.size():
		var art := _portrait_figure(canvas, frame, {"clip": troop.clip, "facing": troop.facing,
			"time": Canvas.Cuts.Troop.member_seconds(frame, index)})
		if art.is_empty():
			return {}
		if troop.members.size() == 1 and troop.mirror > 0.0:
			return art
		var single := Rect2(art.quad[0], Vector2.ZERO)
		for point: Vector2 in art.quad:
			single = single.expand(point)
		var placed := Canvas.Cuts.Troop.member_transform(troop, index) * single
		bounds = placed if index == 0 else bounds.merge(placed)
	return {"quad": _corners(bounds)}


static func _portrait_figure(canvas: Canvas, frame: Dictionary, motion: Dictionary) -> Dictionary:
	if not canvas._mask_available(frame.get("mask", {})):
		return {}
	if canvas.has_art(frame):
		var tile := canvas._frame_clip_art(frame)
		if tile.is_empty():
			return {}
		return _image(tile.texture, tile.region, Rect2(-tile.foot, tile.region.size))
	if not String(frame.source).ends_with(".json"):
		var image := canvas._texture(frame.source)
		if image == null:
			return {}
		var size := image.get_size()
		return _image(image, Rect2(Vector2.ZERO, size), Rect2(-size * 0.5, size))
	var rig := canvas._rig(frame.source)
	if rig.is_empty():
		return {}
	var p: Dictionary = frame.pose
	var sampled := Rig.sample(rig, motion.get("clip", p.clip), motion.get("time", p.get("clip_offset", frame.offset)),
			motion.get("facing", p.facing), null,
			p.expression, p.mouth, true, {"clip": p.expression_motion, "progress": p.expression_progress},
			Cuts.expression_axes(p, rig.get("clips", {})))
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
	var outline := maxi(Canvas.TextStyle.outline(p), Canvas.TextStyle.shadow(p)) if p.outline_color.a > 0.0 else 0
	if p.color.a <= 0.0 and outline == 0:
		return Rect2()
	var layout := canvas._frame_layout(frame)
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
		var at := Canvas.TextStyle.baseline(p, line, i, layout.lines.size(), Canvas.text_step(p),
			font.get_ascent(layout.size_px) * layout.ratio, font.get_height(layout.size_px) * layout.ratio)
		var width: float = Canvas.TextFace.advance(visible, font, layout.size_px, layout.extra) * layout.ratio
		var box := Rect2(at - Vector2(0, font.get_ascent(layout.size_px) * layout.ratio), Vector2(width, font.get_height(layout.size_px) * layout.ratio))
		bounds = bounds.merge(box) if bounds.has_area() else box
	return bounds.grow(outline) if bounds.has_area() else bounds


static func _line_box(baseline: Vector2, width: float, font_size: int, font: Font) -> Rect2:
	return Rect2(baseline - Vector2(0.0, font.get_ascent(font_size)), Vector2(width, font.get_height(font_size)))
