extends "res://tests/editor_issue_1642_preview_zoom.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	var texture := Image.create(100, 100, false, Image.FORMAT_RGBA8)
	texture.fill(Color.WHITE)
	var file := ProjectSettings.globalize_path("user://stage-clip.png")
	_check(texture.save_png(file) == OK, "素材作成")
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":4.0,"tracks":[
			{"id":"actor","kind":"portrait","source":file,"start":0.0,"end":4.0,
			# 一枚絵の立ち絵は X・Y が絵の中央。100px×3倍の絵の下端が作品の下端より28px下（y=1108）に来るよう、高さの半分だけ上に置く。
			"properties":{"x":960.0,"y":1108.0 - 100.0 * 3.0 * 0.5,"scale":3.0}}]})
		board.select_track(0)
		board.seek(1.0)
		var canvas := board._canvas
		var guide := board._object_guide
		var levels := [50,25] if extent.x == 1920 else [25]
		for percent in levels:
			board._set_preview_percent(percent)
			await _settle()
			var view: Transform2D = canvas._stage_view()
			var image := root.get_texture().get_image()
			# 回転アンカー（半径16の中空円）と中心点は絵の中央(960,958)に出る。作品の下端は、中央の列を避けて左の画素で見る。
			var edge := Vector2i((canvas.global_position + view * Vector2(880,1080)).round())
			_check(edge.y + 22 < canvas.get_global_rect().end.y, "作品下端に余白がある")
			_check(image.get_pixelv(edge-Vector2i.DOWN).r > 0.90, "作品面の下端まで素材を表示")
			_check(image.get_pixelv(edge).to_html(false) == "404040", "作品の直下は余白")
			var handle: Vector2 = guide.handle_points("actor").scale
			# 頂点のアンカーは AviUtl2 の画面と同じ中空の丸なので、輪の上の画素を見る。
			var point := Vector2i((guide.global_position+handle+Vector2(guide.CORNER_RADIUS,0)).round())
			var found := false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var near := image.get_pixelv(point + Vector2i(dx, dy))
					found = found or (absf(near.r - 0.753) < 0.02 and absf(near.g - 0.753) < 0.02 and absf(near.b - 0.753) < 0.02)
			_check(point.y > edge.y and found,"余白に操作点（AviUtl2 の Anchor の色）を残す")
			_check(guide.hit_test(handle-Vector2(10,2)).is_empty(),"余白の絵は選択しない")
			if percent == 50 and extent.x == 1920 and capture:
				image.save_png(capture)
			guide._gui_input(_button(handle,true))
			guide._gui_input(_button(handle+Vector2(8,8),false))
			_check(board.shot.tracks[0].properties.scale > 3.0 and board.undo_edit(),"余白の操作点から拡大して戻す")
		if extent.x == 1920:
			board._panel_layout._detach("preview")
			await _settle()
			var win: Window = canvas.get_window()
			win.size = Vector2i(1200,800)
			await _settle()
			board._set_preview_percent(50)
			await _settle()
			var pixels := win.get_texture().get_image()
			var ratio := Vector2(pixels.get_size()) / win.get_visible_rect().size
			var boundary := Vector2i(((canvas.get_global_transform_with_canvas() * (canvas._stage_view() * Vector2(960,1080))) * ratio).round())
			_check(win != root and guide.get_window() == win, "操作枠も別窓に移る")
			_check(pixels.get_pixelv(boundary-Vector2i.DOWN).r > 0.90 and pixels.get_pixelv(boundary).to_html(false) == "404040", "別窓でも作品下端で切る")
			var grip: Vector2 = guide.get_global_transform_with_canvas() * guide.handle_points("actor").scale
			win.push_input(_button(grip,true),true)
			win.push_input(_button(grip+Vector2(8,8),false),true)
			_check(board.shot.tracks[0].properties.scale > 3.0 and board.undo_edit(), "別窓の余白から拡大して戻す")
			board._panel_layout._integrate("preview")
			await _settle()
		board.free()
	print("作品面の切り抜き 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))


func _button(point: Vector2, down: bool) -> InputEventMouseButton:
	var button := InputEventMouseButton.new()
	button.position = point
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = down
	return button
