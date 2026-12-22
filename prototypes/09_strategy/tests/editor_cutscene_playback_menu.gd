# 上のメニューの「表示＞プレビュー再生」のシーン再生・再生バッファの4項目と、「編集＞キャッシュを破棄」を確かめる。
extends "res://tests/editor_issue_1641_main_menu.gd"


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_node(parent.get_item_submenu(_index(parent, label))) as PopupMenu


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
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var play := _sub(view, "プレビュー再生")
	_check(board._panel_layout._closed.has("player"), "シーン再生は最初は閉じている")
	board.seek(1.0)
	_choose(play, "シーン再生・停止")
	await _settle()
	_check(board._playing and not board._panel_layout._closed.has("player"), "シーン再生の窓を開いて再生")
	for i in 10:
		await process_frame
	_choose(play, "シーン再生・停止")
	await _settle()
	_check(not board._playing and is_equal_approx(board.time, 1.0), "停止で再生を始めた位置へ戻る %s" % board.time)
	_choose(play, "シーン再生・一時停止")
	await _settle()
	_check(board._playing, "一時停止の項目で再生")
	for i in 10:
		await process_frame
	_choose(play, "シーン再生・一時停止")
	await _settle()
	_check(not board._playing and board.time > 1.0, "一時停止はその位置で止まる %s" % board.time)
	var at := board.time
	_choose(play, "再生バッファの最大まで取得して再生")
	await _settle()
	_check(board._playing, "バッファ再生もふつうに再生")
	_choose(play, "再生バッファの最大まで取得して再生")
	await _settle()
	_check(not board._playing and is_equal_approx(board.time, at), "もう一度で停止")
	_choose(play, "再生バッファの最大まで取得してシーン再生")
	await _settle()
	_check(board._playing, "バッファのシーン再生")
	_choose(play, "シーン再生・停止")
	await _settle()
	_check(not board._playing, "停止")
	var before: Dictionary = board.shot.duplicate(true)
	board._canvas._textures["dummy.png"] = null
	_choose(edit, "キャッシュを破棄")
	await _settle()
	_check(not board._canvas._textures.has("dummy.png"), "読み込んだ画像の覚えを捨てる")
	_check(board.shot == before and is_equal_approx(board.time, at), "作品と再生位置は変えない")
	print("再生メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
