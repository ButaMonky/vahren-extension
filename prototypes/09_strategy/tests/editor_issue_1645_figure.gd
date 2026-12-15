extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const TYPES := ["背景","円","四角形","三角形","五角形","六角形","星型","ハート"]
var board: Board


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920,1080)
	await _settle()
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		await _exercise(extent)
	board.free()
	print("図形 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _menu_key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


func _add_figure() -> void:
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0)
	board._timeline_scroll.scroll_vertical = 0
	await _settle()
	var point := Vector2(line.pixel(1.0), line.HEADER + (line.layer_slot(2) + 0.5) * line.row_height)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = line.get_global_transform_with_canvas() * point
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		root.push_input(event, true)
	await _settle()
	var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	_check(menu != null and menu.visible, "空白を右クリック")
	if menu == null:
		return
	var label := "メディアオブジェクトを追加"
	var media := _sub(menu, label)
	menu.set_focused_item(_index(menu, label))
	_menu_key(KEY_RIGHT)
	await create_timer(0.35).timeout
	await _settle()
	var index := _index(media, "図形")
	var enabled := media.visible and index >= 0 and not media.is_item_disabled(index)
	_check(enabled, "図形を選択できる")
	if not enabled:
		menu.hide()
		return
	media.set_focused_item(index)
	_menu_key(KEY_ENTER)
	await _settle()


func _exercise(extent: Vector2i) -> void:
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	var empty := board.shot.duplicate(true)
	await _add_figure()
	var item := board._current()
	_check(board.shot.tracks.size() == 1 and item.get("kind") == Board.Cuts.FRAME_CLIP and item.has("figure"), "図形を1本追加")
	if not item.has("figure"):
		return
	_check(item.layer == 2 and is_equal_approx(item.start,1.0) and item.end > item.start, "押した段と時刻")
	_check(item.figure == {"type":"円","rounded":false} and not item.has("frame_clip") and not item.has("video"), "素材を必要としない円")
	var props: Dictionary = item.properties
	_check(props.get("figure_size") == 100.0 and props.get("figure_ratio") == 0.0 and props.get("figure_line") == 4000.0 and props.get("color","#ffffffff") == "#ffffffff", "サイズ、縦横比、ライン幅、色の初期値")
	_check(Board.Cuts.validate(board.shot).is_empty(), "追加した図形を検証")
	var added := board.shot.duplicate(true)
	_check(board.undo_edit() and board.shot == empty, "追加を取り消す")
	_check(board.redo_edit() and board.shot == added, "追加をやり直す")
	board.seek(1.1)
	await _settle()
	var picker := board._fields.find_child("StoryFigureType",true,false) as OptionButton
	var rounded := board._fields.find_child("StoryFigureRounded",true,false) as BaseButton
	_check(picker != null and rounded != null, "設定欄の種類と角丸")
	if picker == null or rounded == null:
		return
	var labels := []
	for i in picker.item_count:
		labels.append(picker.get_item_text(i))
	_check(labels == TYPES and picker.selected == 1 and not rounded.button_pressed, "実機の8種類と初期選択")
	_check(Board.Cuts.sample(board.shot,1.1).portraits.size() == 1 and Board.Cuts.sample(board.shot,item.end).portraits.is_empty(), "表示期間内だけ図形を採取")
	var image := root.get_texture().get_image()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and extent.x == 1920:
		_check(image.save_png(path) == OK, "プレビューと設定欄を撮影")
	# 選択枠の中央ハンドルを避けて、円の内部と外側を比較する。
	var view: Transform2D = root.get_final_transform() * board._canvas.get_global_transform_with_canvas() * board._canvas._stage_view()
	var center := Board.Cuts.STAGE_SIZE * 0.5
	var inside := image.get_pixelv(Vector2i(view * (center + Vector2(34,0))))
	var outside := image.get_pixelv(Vector2i(view * (center + Vector2(120,90))))
	_check(inside.r > 0.9 and inside.g > 0.9 and inside.b > 0.9 and outside.get_luminance() < 0.9, "画面中央の白い図形")
	picker.select(2)
	picker.item_selected.emit(2)
	await _settle()
	_check(board._current().figure.type == "四角形", "円から四角形に変更")
	var corner := Vector2i(view * (center + Vector2(42,34)))
	_check(image.get_pixelv(corner).get_luminance() < 0.9 and root.get_texture().get_image().get_pixelv(corner).get_luminance() > 0.9, "円の外に四角形の角が現れる")
	var square := board.shot.duplicate(true)
	rounded = board._fields.find_child("StoryFigureRounded",true,false) as BaseButton
	if rounded == null:
		_check(false, "四角形の角丸欄")
		return
	rounded.button_pressed = true
	await _settle()
	_check(board._current().figure.rounded and Board.Cuts.validate(board.shot).is_empty(), "角丸を有効にして検証")
	var edited := board.shot.duplicate(true)
	_check(board.undo_edit() and board.shot == square, "角丸だけ取り消す")
	_check(board.undo_edit() and board.shot == added, "種類を取り消す")
	_check(board.redo_edit() and board.redo_edit() and board.shot == edited, "種類と角丸を復元")

	await _settle()
	board.seek(1.1)
	var id: String = board._current().id
	board._edit_property_row(240.0, id, "figure_size")
	board._edit_property_row(50.0, id, "figure_ratio")
	board._edit_property_row(20.0, id, "figure_line")
	board._open_row_color("color")
	await _settle()
	var source: ColorPickerButton = board._color_panel.source
	_check(source != null, "色設定と接続")
	if source == null:
		return
	source.color = Color.RED
	source.color_changed.emit(Color.RED)
	await _settle()
	var frame: Dictionary = Board.Cuts.sample(board.shot, 1.1).portraits[0]
	var art: Dictionary = board._canvas._frame_clip_art(frame)
	_check(art.region.size == Vector2(120,240) and art.foot == Vector2(60,120), "サイズと縦横比を変更")
	var pixels: Image = art.texture.get_image()
	_check(pixels.get_pixel(60,10) == Color.RED and pixels.get_pixel(60,120).a == 0.0, "赤い枠と透明な内側")
	_check(Board.Cuts.validate(board.shot).is_empty(), "数値と色を変更後に検証")
	for kind: String in TYPES:
		frame.figure.type = kind
		var shape: Dictionary = board._canvas._frame_clip_art(frame)
		_check(not shape.is_empty() and shape.texture.get_image().get_used_rect().has_area(), kind + "を描画")

	frame.figure = {"type":"三角形","rounded":false}
	frame.pose.figure_ratio = 0.0
	var triangle: Dictionary = board._canvas._frame_clip_art(frame)
	var edge: Image = triangle.texture.get_image()
	_check(edge.get_pixel(50,120).a == 0.0 and edge.get_pixel(75,120).a == 1.0 and edge.get_pixel(90,120).a == 0.0, "三角形の斜辺に沿って内側に線を引く")
