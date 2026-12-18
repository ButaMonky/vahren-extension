# 普通の文字と付加縁取りを、正式なPNG/図形/影を保護したまま両Canvasで確認する。
# 実際の通常＋は作者側テスト、ここでは個々の帯に付けた効果の描画を分けて検証。
extends "res://tests/cutscene_object_filters.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://object-filters-a-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(BASE)
	image.save_png(folder.path_join("base.png"))
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _attached_outline_and_text(label)
		canvas.queue_free()
		canvas = null
		await process_frame
	_finish()


func _read(points: Array) -> Array:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = root.get_final_transform() * canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		var p := Vector2i((transform * point).round())
		if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(p):
			_check(false, "測定位置が画面外: %s" % str(p))
			result.append(Color.TRANSPARENT)
		else:
			result.append(image.get_pixelv(p))
	return result


# In-memory edits only: every change goes through the same Canvas; no save/reload.
func _attached_outline_and_text(label: String) -> void:
	var outline := _effect("縁取り", {"effect_23_01": 8.0, "effect_23_02": 0.0}, {"縁色": "00ff00"})
	var gray := _effect("色調補正", {"filter_00_06": 0.0})
	var roi := Vector2(1013, 590)
	_show(_shot([]))
	var neutral: Array = await _read([roi, FAR, INSIDE])
	_show(_shot([gray, outline]))
	var after_gray: Array = await _read([roi, FAR, INSIDE])
	_show(_shot([outline, gray]))
	var before_gray: Array = await _read([roi, FAR, INSIDE])
	var green_gray := _expected_yuv(Color.GREEN, [100.0, 100.0, 0.0, 0.0, 100.0, 0.0])
	var base_gray := _expected_yuv(BASE, [100.0, 100.0, 0.0, 0.0, 100.0, 0.0])
	_check(_near(after_gray[0], Color.GREEN) and _near(before_gray[0], green_gray), "%s 付加縁は行の並び通り" % label)
	_check(_near(before_gray[1], neutral[1], 1) and _near(after_gray[1], neutral[1], 1) and _near(after_gray[2], base_gray), "%s 付加縁は元の中心・外を変形しない" % label)
	_show(_shot([outline], {"opacity": 0.5}))
	var translucent: Array = await _read([roi, FAR, INSIDE])
	var inside_background: Color = neutral[0]
	_check(_near(translucent[0], inside_background.lerp(Color.GREEN, 0.5), 4)
		and _near(translucent[2], inside_background.lerp(BASE, 0.5), 4), "%s 付加縁と元絵の透明度は一度だけ" % label)
	outline.enabled = false
	_show(_shot([gray, outline]))
	_check(_near((await _read([roi]))[0], neutral[0], 1), "%s 付加縁OFFで元の範囲" % label)
	outline.enabled = true
	outline.properties.effect_23_01 = 0.0
	_show(_shot([gray, outline]))
	var no_width: Array = await _read([roi, INSIDE])
	_check(_near(no_width[0], neutral[0], 1) and _near(no_width[1], base_gray), "%s 幅ゼロは縁の面を要求せず色調は保護" % label)
	outline.properties.effect_23_01 = 8.0
	outline.filter_options["パターン画像"] = folder.path_join("base.png")
	_show(_shot([gray, outline]))
	var unsupported: Array = await _read([roi, INSIDE])
	_check(_near(unsupported[0], neutral[0], 1) and _near(unsupported[1], base_gray), "%s 未対応のパターン縁は色調と元の範囲を保護" % label)
	outline.filter_options["パターン画像"] = ""
	var box := {"id": "box", "kind": Cuts.FRAME_CLIP, "start": 0.0, "end": 2.0,
		"figure": {"type": "四角形", "rounded": false},
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0, "figure_size": 100.0, "color": "#cc6633ff", "opacity": 1.0},
		"attached_effects": [outline]}
	_show({"duration": 2.0, "tracks": [box]})
	_check(_near((await _read([Vector2(1013, 540)]))[0], Color.GREEN), "%s 図形も同じ付加縁" % label)
	var shot := _shot([])
	shot.tracks[0].properties.x = 1350.0
	var text := {"id": "sample_text", "kind": "text", "start": 0.0, "end": 2.0,
		"text_style": {"plain_default": true},
		"properties": {"x": 960.0, "y": 500.0, "text": "HH", "text_size": 64.0, "color": "#cc6633ff"}}
	shot.tracks.append(text)
	var peer := Vector2(1350, 590)
	var points := []
	for y in range(432, 506, 2):
		for x in range(895, 1025, 2):
			points.append(Vector2(x, y))
	points.append(peer)
	_show(shot)
	var warm: Array = await _read(points)
	var witness := -1
	for i in range(points.size() - 1):
		if _near(warm[i], BASE):
			witness = i
			break
	if not _check(witness >= 0 and _near(warm.back(), BASE), "%s 文字と隣帯の元画素がある" % label):
		return
	text.attached_effects = [gray]
	# Same shot and glyph, then adjust both controls without assigning a new texture.
	_show(shot)
	var gray_px: Array = await _read([points[witness], peer])
	_check(_near(gray_px[0], base_gray) and _near(gray_px[1], warm.back()), "%s 普通文字の彩度0、隣帯そのまま" % label)
	gray.properties.filter_00_05 = 130.0
	canvas.seek(0.5)
	var bright_px: Array = await _read([points[witness], peer])
	var bright_gray := _expected_yuv(BASE, [100.0, 100.0, 0.0, 0.0, 130.0, 0.0])
	_check(_near(bright_px[0], bright_gray) and _near(bright_px[1], warm.back()), "%s 停止中に文字輝度だけ変更" % label)
	var old_percent: int = canvas.editor_percent
	canvas.editor_percent = 50
	canvas._on_resize()
	var zoomed: Array = await _read([points[witness], peer])
	_check(_near(zoomed[0], bright_gray, 5) and _near(zoomed[1], warm.back(), 4), "%s 停止中のズームでも文字と隣帯の相対位置は同じ" % label)
	canvas.editor_percent = old_percent
	canvas._on_resize()
	gray.enabled = false
	canvas.seek(0.5)
	var restored: Array = await _read([points[witness], peer])
	_check(_near(restored[0], warm[witness]) and _near(restored[1], warm.back()), "%s 普通文字OFFは元の文字へ戻る" % label)
	text.attached_effects = [outline]
	_show(shot)
	var glyph_outline: Array = await _read(points)
	var edges := 0
	for i in range(points.size() - 1):
		if glyph_outline[i].g > warm[i].g + 0.25 and glyph_outline[i].g > glyph_outline[i].r + 0.35:
			edges += 1
	_check(edges >= 8 and _near(glyph_outline[witness], warm[witness])
		and _near(glyph_outline.back(), warm.back()), "%s 普通文字も同じ付加縁、元の画素と隣帯は保護" % label)
