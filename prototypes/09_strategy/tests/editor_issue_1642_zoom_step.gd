# 実機で計測したズーム操作の倍率列を確認する。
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
	_choose(zoom, "25%")
	for expected in [28, 31, 34, 37, 41, 45, 50, 55, 61, 67]:
		_choose(zoom, "ズームイン")
		_check(canvas.editor_percent == expected, "25%%から拡大 %d" % expected)
	_choose(zoom, "50%")
	for expected in [45, 41, 37, 33, 30, 27, 24, 22, 20, 18, 16, 14, 13, 12, 11, 10, 10]:
		_choose(zoom, "ズームアウト")
		_check(canvas.editor_percent == expected, "50%%から縮小 %d" % expected)
	_choose(zoom, "25%")
	_choose(zoom, "ズームアウト")
	_check(canvas.editor_percent == 23, "端数0.5を切り上げ")
	_choose(zoom, "800%")
	for i in 50:
		_choose(zoom, "ズームイン")
	_check(canvas.editor_percent == 4000, "拡大の上限")
	for i in 39:
		_choose(zoom, "ズームアウト")
	_check(canvas.editor_percent == 67, "上限から39回で67%")
	var bounds := canvas.size
	canvas.size = Vector2(1324, 720)
	_choose(zoom, "WindowSize")
	_choose(zoom, "ズームアウト")
	_check(canvas.editor_percent == 59, "実機と同じ高さ720pxの枠から縮小")
	canvas.size = bounds
	_choose(zoom, "50%")
	_choose(zoom, "ズームイン")
	await _settle()
	var pixels := root.get_texture().get_image()
	var left := Vector2i(canvas.get_global_rect().get_center()) - Vector2i(528, 0)
	_check(pixels.get_pixelv(left + Vector2i(2, 0)) == Color.BLACK and pixels.get_pixelv(left - Vector2i(2, 0)).is_equal_approx(Color("404040")), "55%で1056px幅")
	_check(original == board.shot and is_equal_approx(board._timeline._zoom, 1.0), "作品と時間軸の倍率を維持")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		pixels.save_png(capture)
	board.free()
	print("段階ズーム 成功 %d 失敗 %d" % [passed, failed])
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
