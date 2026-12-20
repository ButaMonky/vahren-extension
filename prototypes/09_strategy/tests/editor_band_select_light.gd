# 帯を選ぶたびに設定欄を作り直すときの重さ（一瞬止まる）を減らした作りを確かめる。
# - 編集画面の既定の書体は、英数字はそのまま、日本語の字形を UI の書体から引く
#   （引けないと、日本語の欄を作るたびに OS へ代わりの書体を問い合わせて重くなる）。
# - 数値欄の使わない ↺ ボタンは文字を持たない（↺ は多くの書体に無く、字形探しが重い）。
# - 選んだ帯にキーの位置の黄色い点を描かない（AviUtl2 の帯には中間点の印しか無い）。
# 時間は環境で大きく変わるので測らない。作りだけを確かめる。
# 点の試験は画素を見るので xvfb-run で動かす（headless では描画されないので飛ばす）。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const UiFont := preload("res://scripts/strategy/cutscene_ui_font.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


# 選んだ帯の中にキーの点の色（#ffdf9d、選んだキーは #ffbb6e）が無いこと。
func _no_key_dots(board: Board) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var track: Dictionary = board.shot.tracks[0]
	track.keys = {"x": [[0.0, 0.0, "linear_curve"], [1.0, 100.0, "linear_curve"], [2.0, 200.0]]}
	board.edit_shot(board.shot.duplicate(true))
	board.select_track(0)
	board.channel = "x"
	# 選んだキー（範囲選択などで付く）の点も出ないこと。
	board._key_selection[[board.shot.tracks[0].id, "x", 2.0]] = true
	board._timeline.fit_view()
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var view: Control = board._timeline
	var image := view.get_viewport().get_texture().get_image()
	var top: float = view.HEADER + view._band_slots[0] * view.row_height - view._scroll_y()
	var band: Rect2 = view._band_rect(board.shot.tracks[0], top)
	band = Rect2(view.get_global_transform_with_canvas() * band.position, band.size).intersection(Rect2(Vector2.ZERO, image.get_size()))
	var dots := 0
	for y in range(int(band.position.y), int(band.end.y)):
		for x in range(int(band.position.x), int(band.end.x)):
			var c := image.get_pixel(x, y)
			if absf(c.r - 1.0) < 0.04 and absf(c.g - 0.875) < 0.04 and absf(c.b - 0.616) < 0.05:
				dots += 1
			elif absf(c.r - 1.0) < 0.04 and absf(c.g - 0.733) < 0.04 and absf(c.b - 0.431) < 0.05:
				dots += 1
	_check(band.has_area() and dots == 0, "選んだ帯にキーの点が出ない（%d 画素）" % dots)


func _run() -> void:
	root.gui_embed_subwindows = true
	var plain := Control.new()
	root.add_child(plain)
	var inherited := plain.get_theme_default_font()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font := board.get_theme_default_font()
	_check(font is FontVariation and (font as FontVariation).base_font == inherited, "英数字は今までの書体のまま")
	_check(font is FontVariation and (font as FontVariation).fallbacks.has(UiFont.regular()), "日本語は UI の書体から引く")
	_check(UiFont.with_japanese(inherited) == font, "同じ元の書体には同じ書体を使い回す")
	board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [
		{"id": "a", "name": "文字", "layer": 1, "kind": "text", "start": 0.0, "end": 2.0, "properties": {"text": "テスト", "x": 0.0, "y": 0.0}},
		{"id": "b", "name": "時間", "layer": 2, "kind": "time_control_object", "start": 0.0, "end": 2.0, "properties": {"position": 0.0}, "keys": {}}]})
	board.select_track(0)
	await process_frame
	var slider: Variant = board._property_rows.get("x", {}).get("input")
	_check(slider != null and slider.get("strip") != null, "数値欄ができる")
	if slider != null:
		var buttons: Array = slider.strip.get_children().filter(func(node: Node) -> bool: return node is Button)
		var reset: Array = buttons.filter(func(button: Button) -> bool: return not button.visible)
		_check(buttons.size() == 3 and reset.size() == 1 and reset[0].text == "", "使わない ↺ ボタンは隠れて文字を持たない")
		var before := float(slider.value)
		slider.initial = before + 5.0
		slider._button("↺")
		_check(is_equal_approx(float(slider.value), before + 5.0), "↺ の働き（初期値に戻す）は今までどおり")
		slider.value = before
	board.select_track(1)
	await process_frame
	_check(board.selected == 1 and board._property_rows.has("position"), "別の帯を選ぶと設定欄が作り直される")
	board.select_track(0)
	await process_frame
	_check(board.selected == 0 and board._property_rows.has("x"), "戻しても設定欄が作り直される")
	await _no_key_dots(board)
	board.free()
	plain.free()
	print("帯の選択を軽くした作り 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
