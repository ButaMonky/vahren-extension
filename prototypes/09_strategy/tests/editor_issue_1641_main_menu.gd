# 上部メニュー5組と編集操作の接続を確かめる。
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
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var labels := ["ファイル", "編集", "表示", "設定", "その他"]
	_check(bar.get_child_count() == labels.size(), "上部5組")
	for i in labels.size():
		var button := bar.get_child(i) as MenuButton
		_check(button.text == labels[i] and button.get_popup().item_count > 0, labels[i])
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var move := edit.get_node(edit.get_item_submenu(0)) as PopupMenu
	_check(move.item_count == 23 and move.get_item_text(0) == "次のフレームに移動", "移動メニュー")
	_check(view.get_item_text(0) == "レイアウト" and view.get_item_text(view.item_count - 1) == "プレビュー再生", "表示の順序")
	_choose(move, "次のフレームに移動")
	_check(is_equal_approx(board.time, 1.0 / 60), "一コマ")
	_choose(move, "先頭のフレームに移動")
	_check(is_zero_approx(board.time), "先頭")
	edit.about_to_popup.emit()
	_check(edit.is_item_disabled(_index(edit, "オブジェクトを貼り付け")), "コピー前の貼り付け")
	_choose(edit, "オブジェクトをコピー")
	edit.about_to_popup.emit()
	_check(not edit.is_item_disabled(_index(edit, "オブジェクトを貼り付け")), "コピー後の貼り付け")
	board.seek(3.0)
	_choose(edit, "オブジェクトを貼り付け")
	_check(board.shot.tracks.size() == 2, "コピーと貼り付け")
	_choose(edit, "元に戻す")
	_check(board.shot.tracks.size() == 1, "元に戻す")
	_choose(edit, "やり直し")
	_check(board.shot.tracks.size() == 2, "やり直し")
	_choose(view, "音声波形の表示")
	view.about_to_popup.emit()
	_check(not board._timeline.show_waveform and not view.is_item_checked(_index(view, "音声波形の表示")), "波形表示")
	_choose(view, "音声波形の表示")
	var zoom: PopupMenu
	for i in view.item_count:
		if view.get_item_text(i) == "レイヤー編集の拡大表示":
			zoom = view.get_node(view.get_item_submenu(i)) as PopupMenu
	_choose(zoom, "ズームイン(レイヤー)")
	_check(board._timeline._zoom > 1, "レイヤー編集拡大")
	_choose(zoom, "ズームアウト(レイヤー)")
	_check(is_equal_approx(board._timeline._zoom, 1.0), "レイヤー編集縮小")
	var scenes := board._panel_layout.VIEW_IDS.find("scenes")
	view.id_pressed.emit(scenes)
	await _settle()
	_check(board._scenes.is_visible_in_tree(), "シーンリスト表示")
	board.seek(3.75)
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	board.free()
	print("上部メニュー 成功 %d 失敗 %d" % [passed, failed])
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
