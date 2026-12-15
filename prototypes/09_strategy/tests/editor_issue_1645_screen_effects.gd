# 画面効果3種をメディアの階層から追加して右欄を操作する。
# 実機2257で保存した既定値と上下限を大小の画面で照合する。
extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const TITLES := {"partial_filter":"部分フィルタ", "scanlines":"走査線", "vignette":"周辺ボケ光量"}
# 表示名、初期値、最小値、最大値。
const FIELDS := {
	"partial_filter": {
		"partial_x":["X",0,-5000,5000], "partial_y":["Y",0,-5000,5000],
		"partial_rotation":["回転",0,-3600,3600], "partial_size":["サイズ",100,0,4000],
		"partial_ratio":["縦横比",0,-100,100], "partial_blur":["ぼかし",0,0,1000]},
	"scanlines": {
		"scan_density":["濃さ",40,0,100], "scan_width":["ライン幅",2,1,100],
		"scan_gap":["間隔補正",0,-100,100]},
	"vignette": {
		"edge_blur":["ボケ",60,0,200], "edge_light":["光量",90,0,200],
		"edge_radius":["半径",100,0,200], "edge_border":["境界",150,0,200],
		"edge_strength":["光の強さ",8,0,200], "edge_shift":["色ずれ量",0,0,200]},
}
var board: Board


# 同じメニューを大小の編集画面から操作する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		for kind: String in TITLES:
			await _exercise(extent, kind)
	board.free()
	print("画面効果 成功 ",passed," 失敗 ",failed)
	quit(int(failed > 0))


# 実際のポップアップに方向キーと決定を送る。
func _menu_key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


# 空き段を右クリックし、画面効果の子メニューまでたどる。
func _add_source(layer: int, title: String) -> void:
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0)
	board._timeline_scroll.scroll_vertical = 0
	await _settle()
	var point := Vector2(line.pixel(1.0), line.HEADER + (line.layer_slot(layer) + 0.5) * line.row_height)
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
	var branch := "画面効果"
	media.set_focused_item(_index(media, branch))
	_menu_key(KEY_RIGHT)
	await create_timer(0.35).timeout
	await _settle()
	media = _sub(media, branch)
	var index := _index(media, title)
	var enabled := media.visible and index >= 0 and not media.is_item_disabled(index)
	_check(enabled, title + "を選択できる")
	if not enabled:
		menu.hide()
		return
	media.set_focused_item(index)
	_menu_key(KEY_ENTER)
	await _settle()


# 表示中の項目名・数値・範囲を実機の保存結果と比較する。
func _check_rows(kind: String) -> void:
	var rows: Dictionary = board._property_rows
	for prop: String in FIELDS[kind]:
		var spec: Array = FIELDS[kind][prop]
		_check(rows.has(prop) and rows[prop].caption.text == spec[0], "項目名 " + prop)
		if not rows.has(prop):
			continue
		var input: Range = rows[prop].input
		_check(input.is_visible_in_tree() and input.value == spec[1], "初期値 " + prop)
		_check(input.min_value == spec[2] and input.max_value == spec[3], "上下限 " + prop)
		var digits := 1
		if kind == "partial_filter":
			digits = 2 if prop in ["partial_rotation", "partial_ratio"] else 0
		_check(is_equal_approx(input.step, pow(10.0, -digits)) and input._display_number() == "%.*f" % [digits, float(spec[1])], "刻みと桁数 " + prop)
	if kind != "partial_filter":
		_check(rows.scale.input._display_number() == "100.000" and rows.aspect.input._display_number() == "0.000", "標準描画の桁数")
		_check(rows.x.input.value == 0.0 and rows.y.input.value == 0.0, "標準描画の原点")


# 固有のチェックを切り替え、設定値と表示の両方を確認する。
func _enable(node_name: String, field: String) -> void:
	var button := board._fields.find_child(node_name, true, false) as BaseButton
	_check(button != null and not button.button_pressed and board._current().frame_source.get(field) == false, "既定オフ " + field)
	if button == null:
		return
	button.button_pressed = true
	await _settle()
	_check(board._current().frame_source.get(field) == true, "オン " + field)


# マスクの種類を切り替えて、反転とシーン長の指定も変更する。
func _edit_mask() -> void:
	var picker := board._fields.find_child("StoryPartialMask", true, false) as OptionButton
	_check(picker != null and picker.text == "円" and board._current().frame_source.mask == "円", "マスクの初期状態")
	if picker == null:
		return
	var names := []
	for i in picker.item_count:
		names.append(picker.get_item_text(i))
	_check(names == ["背景","円","四角形","三角形","五角形","六角形","星型","ハート"], "マスクの種類と順序")
	var square := names.find("四角形")
	if square < 0:
		return
	picker.select(square)
	picker.item_selected.emit(square)
	await _settle()
	_check(board._current().frame_source.mask == "四角形", "四角形へ変更")
	await _enable("StoryPartialInvert", "invert")
	await _enable("StoryPartialFit", "fit")


# 走査線の色欄から共通の色設定を開く。
func _edit_scan_color() -> void:
	_check(board._property_rows.has("color") and board._property_rows.color.caption.text == "色", "走査線の色欄")
	if not board._property_rows.has("color"):
		return
	board._open_row_color("color")
	await _settle()
	var source: ColorPickerButton = board._color_panel.source
	_check(source != null and source.color == Color.BLACK, "黒から開始")
	if source == null:
		return
	source.color = Color.RED
	source.color_changed.emit(Color.RED)
	await _settle()
	_check(Color.from_string(board._current().properties.get("color", ""), Color.BLACK) == Color.RED, "走査線の色を変更")
	board._panel_layout._set_open("color", false)
	await _settle()
	_check(not board._color_panel.is_visible_in_tree(), "次の撮影前に色設定を閉じる")


# 1回の追加と各設定の履歴を順番に戻し、追加前から復元する。
func _exercise(extent: Vector2i, kind: String) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	await _settle()
	var empty := board.shot.duplicate(true)
	var title: String = TITLES[kind]
	await _add_source(2, title)
	var track := board._current()
	_check(track.get("frame_source", {}).get("type") == kind, title + "を選択")
	if track.get("frame_source", {}).get("type") != kind:
		return
	_check(track.layer == 2 and track.start == 1.0 and track.end == 4.0, "追加位置と長さ")
	_check(board._band_caption(track) == title and board._object_label(track) == title, "帯と一覧 " + title)
	var line := board._timeline
	var point := Vector2(line.pixel(1.25), line.HEADER + line.row_height * 1.5)
	_check(line._get_tooltip(point).begins_with(title + "\n00:00:01.00 (00:03.00)\n"), "案内 " + title)
	var drawing := kind != "partial_filter"
	_check(board._inspector.groups.has("drawing") == drawing and board._property_rows.has("x") == drawing, "標準描画の有無 " + title)
	_check(board._inspector.master.text == title + (" [標準描画]" if drawing else ""), "見出し " + title)
	_check_rows(kind)
	var added := board.shot.duplicate(true)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if extent.x == 1920 and not path.is_empty():
		_check(root.get_texture().get_image().save_png(path.get_basename() + "-" + kind + ".png") == OK, "帯と設定を撮影 " + title)
	var prop: String = FIELDS[kind].keys()[0]
	if not board._property_rows.has(prop):
		return
	board._property_rows[prop].input.value = 25.0
	await _settle()
	_check(board._current().properties.get(prop) == 25.0, "数値を変更 " + prop)
	match kind:
		"partial_filter":
			await _edit_mask()
		"scanlines":
			await _edit_scan_color()
		"vignette":
			await _enable("StoryEdgeAspect", "adjust")
	var saved := board.shot.duplicate(true)
	_check(Board.Cuts.validate(saved).is_empty(), "変更後の帯を検査 " + title)
	var edits := 4 if kind == "partial_filter" else 2
	for i in edits:
		_check(board.undo_edit(), "設定の取消 " + title)
	_check(board.shot == added and board.undo_edit() and board.shot == empty, "初期値と追加前の状態を復元 " + title)
	for i in edits + 1:
		_check(board.redo_edit(), "やり直し " + title)
	_check(board.shot == saved, "全設定を復元 " + title)
