# プレビューの固定倍率と枠合わせを実画素で確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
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


# メニューに接続した既存の操作を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false)
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var zoom := view.get_node(view.get_item_submenu(_index(view, "プレビュー編集の拡大表示"))) as PopupMenu
	var original := board.shot.duplicate(true)
	var canvas := board._canvas
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		for percent in [25, 50, 100, 200, 300, 400, 800]:
			var label := str(percent) + "%"
			_choose(zoom, label)
			await _settle()
			zoom.about_to_popup.emit()
			_check(zoom.is_item_checked(_index(zoom, label)), "選択中の倍率 " + label)
			var transform: Transform2D = canvas._stage_view()
			var center := transform * Vector2(960, 540)
			_check(center.is_equal_approx(canvas.size / 2), "中央維持 " + label)
			var scale := Vector2(extent) / root.get_visible_rect().size
			if percent == 25 or percent == 50:
				scale = Vector2(root.get_texture().get_image().get_size()) / root.get_visible_rect().size
			_check(absf(transform.x.x * 1920 * scale.x - 19.2 * percent) < 1.0, "実寸 " + label)
			if percent == 25 or percent == 50:
				var pixels := root.get_texture().get_image()
				var point := Vector2i((canvas.global_position + center) * scale)
				var edge := point - Vector2i(roundi(9.6 * percent), 0)
				_check(pixels.get_pixelv(edge + Vector2i(2, 0)) == Color.BLACK and pixels.get_pixelv(edge - Vector2i(2, 0)).is_equal_approx(Color("404040")), "実画素で倍率を確認 " + label)
				var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
				if percent == 50 and not capture.is_empty():
					pixels.save_png(capture if extent.x == 1920 else capture.get_basename() + "-small.png")
		_choose(zoom, "WindowSize")
		await _settle()
		_check(is_equal_approx(canvas._stage_view().x.x, minf(canvas.size.x / 1920, canvas.size.y / 1080)), "枠に合わせる")
	_choose(zoom, "50%")
	for extent in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = extent
		await _settle()
		var pixels := root.get_texture().get_image()
		var scale := Vector2(pixels.get_size()) / root.get_visible_rect().size
		var left := Vector2i(canvas.get_global_rect().get_center() * scale) - Vector2i(480, 0)
		_check(pixels.get_pixelv(left + Vector2i(2, 0)) == Color.BLACK and pixels.get_pixelv(left - Vector2i(2, 0)).is_equal_approx(Color("404040")), "倍率を選び直さずウィンドウだけ変更")
	_check(original == board.shot, "作品の値は変えない")
	board.free()
	print("プレビュー表示倍率 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 表示された項目を名前で探し、項目番号の変化に依存しない。
func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


# 無効な項目を直接実行して成功させない。
func _choose(menu: PopupMenu, label: String) -> void:
	menu.about_to_popup.emit()
	var i := _index(menu, label)
	if i < 0 or menu.is_item_disabled(i):
		_check(false, "選択できない " + label)
		return
	menu.index_pressed.emit(i)
