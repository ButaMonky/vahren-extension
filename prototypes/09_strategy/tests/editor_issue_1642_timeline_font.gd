# 編集画面の文字を実画素で確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Face := preload("res://scripts/strategy/cutscene_ui_font.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


var board := Board.new()
var line: Control


# 文字の外接矩形を実際の描画から測る。
func _ink(image: Image, area: Rect2i) -> Rect2i:
	var bounds := Rect2i()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var color := image.get_pixel(x, y)
			if minf(color.r, minf(color.g, color.b)) <= 150.0 / 255.0:
				continue
			var pixel := Rect2i(x, y, 1, 1)
			bounds = bounds.merge(pixel) if bounds.has_area() else pixel
	return bounds


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "camera", "kind": "camera", "layer": 1, "start": 0.0, "end": 8.0, "properties": {}},
		{"id": "text", "kind": "text", "layer": 2, "start": 0.0, "end": 8.0, "properties": {"text": "霧の渡し場"}}]})
	board.select_track(1)
	board.seek(0.0)
	line = board._timeline
	var regular: Font = board._preview_row.clock.get_theme_font("font")
	print("UI書体 ", regular.get_font_name())
	if OS.get_system_font_path("Yu Gothic UI").get_file().to_lower() == "yugothm.ttc":
		_check(regular.get_font_name() == "Yu Gothic UI", "同梱の別書体を避ける")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _settle()
		var pixels := root.get_texture().get_image()
		var scale := Vector2(pixels.get_size()) / root.get_visible_rect().size
		var origin := line.get_global_rect().position
		var clock: Rect2 = board._preview_row.clock.get_global_rect()
		var footer: Rect2 = board._status.get_global_rect()
		var label := _ink(pixels, Rect2i((origin + Vector2(3, 35)) * scale, Vector2(88, 27) * scale))
		var time := _ink(pixels, Rect2i(clock.position * scale, clock.size * scale))
		var stamp := _ink(pixels, Rect2i((origin + Vector2(98, 0)) * scale, Vector2(90, 15) * scale))
		print("文字 ", extent, " Layer1 ", label, " 時計 ", time, " 目盛り ", stamp)
		if regular.get_font_name() == "Yu Gothic UI":
			_check(absf(label.size.x / scale.x - 41) <= 4 and absf(label.size.y / scale.y - 15) <= 2, "段名の実寸")
			_check(absf(time.size.x / scale.x - 78) <= 4 and absf(stamp.size.x / scale.x - 62) <= 4, "時計と目盛りの実寸")
		_check(label.has_area() and time.has_area() and stamp.has_area(), "段名と時計と目盛りが見える")
		_check(time.size.x < clock.size.x * scale.x and board._preview_row.scrub.get_global_rect().position.x >= clock.end.x, "時計と再生位置が重ならない")
		_check(pixels.get_pixelv(Vector2i(footer.get_center() * scale)) == Color("304080"), "フッターの青")
		_check(_ink(pixels, Rect2i(footer.position * scale, Vector2(260, footer.size.y) * scale)).has_area(), "左の時刻")
		_check(_ink(pixels, Rect2i((footer.end - Vector2(220, footer.size.y)) * scale, Vector2(220, footer.size.y) * scale)).has_area(), "右のシーン情報")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			pixels.save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
	# 75px間隔に入り切らない代替書体でも、最初の時刻を最後まで描く。
	root.size = Vector2i(1920, 1080)
	var wide := FontVariation.new()
	wide.base_font = regular
	wide.spacing_glyph = 3
	Face._regular = wide
	line.set_scale_level(24)
	await _settle()
	await _settle()
	var image := root.get_texture().get_image()
	var start := Vector2i(line.get_global_rect().position) + Vector2i(98, 0)
	var first := _ink(image, Rect2i(start, Vector2i(145, 15)))
	_check(first.size.x > 75 and first.size.x < 130, "幅広の書体でも時刻を途中で切らず次の表示と離す")
	Face._regular = regular
	print("表示書体 成功%d 失敗%d" % [passed, failed])
	quit(int(failed > 0))
