# 単独編集窓の倍率と、縮小字幕の描画先を実画面で確かめる。
# ゲーム側の台詞と画像の補間設定には影響させない。
extends "res://scripts/strategy/cutscene_editor_window.gd"

var failures := 0
var count := 0

# 試験の失敗を終了コードにも反映する。
func _check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failures += 1
		push_error(label)

# 実際の起動と同じ流れで画面サイズを切り替える。
func _open() -> void:
	await super()
	root.mode = Window.MODE_WINDOWED
	_check(board.selected >= 0 and board.shot.tracks[board.selected].id == "voice", "表示中の船頭を選択")
	var canvas = board._canvas
	var nested: SubViewport = canvas._new_composition(Vector2i(320,180))
	var child = nested.get_child(0)
	_check(not child.editor_backdrop and child._texts.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "子演出は透明背景のまま字幕を補間")
	nested.queue_free()
	_check(canvas._texts.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "字幕の補間")
	_check(canvas._window_painter.get_index() < canvas._texts.get_index() and canvas._texts.get_index() < canvas._choice_painter.get_index(), "会話の重なり順")
	_check(canvas._window_painter.texture_filter == 0 and canvas._choice_painter.texture_filter == 0, "会話枠と選択肢は親を継承")
	var game := Board.Canvas.new()
	root.add_child(game)
	_check(game._texts.texture_filter == 0 and game._window_painter == null, "通常再生を維持")
	game.queue_free()
	for s in [Vector2i(1920,1080), Vector2i(1366,768), Vector2i(1823,1136)]:
		root.size = s
		await process_frame
		await process_frame
		board._timeline.fit_view()
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		print(s, " ", root.get_visible_rect().size, " ", board._timeline.size)
		_check(im.get_size() == s and root.get_visible_rect().size == Vector2(s), "実寸 " + str(s))
		_check(board._inspector.get_global_rect().end.x <= s.x, "設定欄の右端")
		_check(board._timeline.get_global_rect().end.y <= s.y, "時間軸の下端")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			im.save_png(path.get_basename() + str(s.x) + ".png")
			if s.x == 1823:
				im.get_region(Rect2i(0,int(board._timeline.global_position.y)-40,840,200)).save_png(path)
	print("文字表示 ", count - failures, "件合格、失敗 ", failures)
	quit(int(failures > 0))
