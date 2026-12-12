# 編集対象の変更をまたいで本文、色、曲線の各パネルを確認する。
# 画面を分離したときも現在の帯だけを編集する。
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


# 表示メニューからの開閉と一覧の行を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.add_short_text()
	var text_panel := board._text_panel
	var color_panel := board._color_panel
	var curve_panel := board._curve_panel
	var menu := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i) in ["テキスト編集", "色設定", "時間制御編集"]:
			menu.id_pressed.emit(menu.get_item_id(i))
	await _settle()
	var panels := [text_panel, color_panel, curve_panel]
	for panel: Control in panels:
		_check(panel.is_visible_in_tree() and panel.get_global_rect().end.x <= root.size.x and panel.get_global_rect().end.y <= root.size.y, "表示 " + str(panel.name))
	var first: Dictionary = board.shot.tracks[0]
	var second: Dictionary = board.shot.tracks[1]
	board.select_track(0)
	await _settle()
	_check(text_panel.text_box.editable and text_panel.text_box.text == first.properties.text, "選択した本文")
	text_panel.auto_open = true
	board._panel_layout._set_open("text", false)
	text_panel.source.grab_focus()
	await _settle()
	_check(text_panel.is_visible_in_tree() and text_panel.source.has_focus(), "自動表示後に本文欄のフォーカスを維持")
	text_panel.text_box.grab_focus()
	text_panel.text_box.select_all()
	text_panel.text_box.insert_text_at_caret("霧の渡し場")
	await _settle()
	_check(first.properties.text == "霧の渡し場" and text_panel.source.text == first.properties.text, "別欄から本文を変更")
	text_panel.source.text = "夜明け"
	text_panel.source.text_changed.emit()
	await _settle()
	_check(text_panel.text_box.text == "夜明け", "設定から本文に反映")
	var plate := board.find_child("TextNamePlate", true, false) as ColorPickerButton
	plate.focus_entered.emit()
	_check(color_panel.source == plate, "選択中の色欄を接続")
	var count: int = board.get_edit_history().position
	var hover := InputEventMouseMotion.new()
	hover.position = color_panel.picker.global_position + Vector2(70, 70)
	root.push_input(hover, true)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	color_panel._input(click)
	color_panel.picker.color = Color.BLUE
	color_panel.picker.color_changed.emit(Color.BLUE)
	color_panel.picker.color = Color.CORAL
	color_panel.picker.color_changed.emit(Color.CORAL)
	click.pressed = false
	color_panel._input(click)
	await _settle()
	_check(board.get_edit_history().position == count + 1, "色の連続変更を一操作にする")
	_check(first.properties.name_plate_color == "#" + Color.CORAL.to_html() and plate.color == Color.CORAL, "色変更")
	board._open_property_details("color")
	await _settle()
	_check(color_panel.title.text.contains("文字の色"), "項目を選ぶと文字の色が対象になる")
	color_panel.picker.color = Color.YELLOW
	color_panel.picker.color_changed.emit(Color.YELLOW)
	_check(first.properties.get("color", "") == "#ffff00ff" and first.properties.name_plate_color == "#" + Color.CORAL.to_html(), "文字色だけを変更")
	first.keys = {"x": [[0.0, 420.0, "curve", [0.1, 0.5, 0.9, 0.55]], [1.0, 710.0, "linear"]]}
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	await _settle()
	_check(curve_panel.graph.visible and curve_panel.graph._kind == "curve", "時間制御対象を表示")
	if curve_panel.graph.visible:
		curve_panel.graph.drag_to(0, Vector2(0.25, 0.75))
		curve_panel.graph.finish_drag()
		_check(is_equal_approx(first.keys.x[0][3][1], 0.75), "制御点を反映")
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	board._panel_layout._detach("text")
	board.select_track(1)
	await _settle()
	_check(text_panel.get_window() != root and text_panel.text_box.text == second.properties.text and not curve_panel.graph.visible, "別窓で選択を変更")
	text_panel.text_box.select_all()
	text_panel.text_box.insert_text_at_caret("次の場面")
	await _settle()
	_check(second.properties.text == "次の場面" and first.properties.text == "夜明け", "前の帯を変更しない")
	board.select_track(-1)
	await _settle()
	_check(not text_panel.text_box.editable and not color_panel.picker.visible, "選択解除で無効化")
	board._panel_layout._integrate("text")
	board.free()
	print("設定パネル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
