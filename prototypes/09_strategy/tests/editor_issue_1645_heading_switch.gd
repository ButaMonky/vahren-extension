# 実寸比較1642/出力切替2318。親試験の独立した保存先と通常ウィンドウを使う。
extends "res://tests/editor_issue_1645_object_catalog.gd"

const Switch := preload("res://scripts/strategy/cutscene_heading_switch.gd")
const INPUT := "オブジェクトの入力切替"
const OUTPUT := "オブジェクトの出力切替"
const FIGURE_IN := ["動画ファイル", "画像ファイル", "モデルファイル", "テキスト", "図形", "シーン",
	"フレームバッファ", "直前オブジェクト", "オブジェクト制御", "カスタムオブジェクト", "画面効果"]
const FIGURE_OUT := ["標準描画", "映像再生", "基本出力", "パーティクル", "仮想バッファ出力"]


func _catalog(board: Control) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id":"circle","kind":Board.Cuts.FRAME_CLIP,"layer":1,"start":0.0,"end":4.0,
			"figure":{"type":"円","rounded":false},"properties":{"x":960.0,"y":540.0,"scale":1.0,"figure_size":100.0}}]})
	board.select_track(0)
	board.seek(1.0)
	await _settle()
	var original: Dictionary = board.shot.duplicate(true)
	var panel: Control = board._inspector
	var menu: PopupMenu = panel._menu(panel.menus.title)
	_verify(_sub(menu, INPUT), FIGURE_IN, "図形")
	_verify(_sub(menu, OUTPUT), FIGURE_OUT, "標準描画")
	await _capture_output(board, menu)
	menu.free()
	_media(board, {"kind":"audio", "clear_audio_buffer":true}, "オーディオバッファ", "音声再生",
		["動画ファイル", "音声ファイル", "シーン", "オーディオバッファ"], ["音声再生", "映像再生"])
	_media(board, {"kind":"frame_clip", "video":{}}, "動画ファイル", "映像再生",
		["動画ファイル", "画像ファイル", "音声ファイル", "モデルファイル", "テキスト", "図形", "シーン",
		"フレームバッファ", "オーディオバッファ", "直前オブジェクト", "オブジェクト制御", "カスタムオブジェクト", "画面効果"],
		["標準描画", "音声再生", "映像再生", "基本出力", "パーティクル", "仮想バッファ出力"])
	for sample: Array in [[{"kind":"audio", "clear_audio_buffer":true}, "オーディオバッファ", "音声再生"],
			[{"kind":"frame_clip", "video":{}}, "動画ファイル", "映像再生"],
			[{"kind":"composition"}, "シーン", "映像再生"],
			[{"kind":"camera_control"}, "カメラ制御", ""], [{"kind":"group_control"}, "グループ制御", ""],
			[{"kind":"effect_band", "filter_name":"色調補正"}, "色調補正", ""]]:
		_check(Switch.output_name(sample[0], board._object_kind_name(sample[0])) == sample[2], sample[1] + "の出力表示")
	await _settings(board, panel)
	_check(board.shot == original, "入出力の表示と設定変更で作品を変更しない")


func _media(board: Control, track: Dictionary, input: String, output: String, inputs: Array, outputs: Array) -> void:
	for branch: String in [INPUT, OUTPUT]:
		var menu := Switch.for_track(board, track, board._inspector.menus.title[branch], branch)
		_verify(menu, inputs if branch == INPUT else outputs, input if branch == INPUT else output)
		menu.free()


func _verify(menu: PopupMenu, expected: Array, current: String) -> void:
	var labels := []
	for i in menu.item_count:
		labels.append(menu.get_item_text(i))
	_check(labels == expected, current + " の候補と順序 " + str(labels))
	var checked := []
	_inspect_items(menu, checked)
	_check(checked == [current], current + " だけにチェック " + str(checked))


func _inspect_items(menu: PopupMenu, checked: Array) -> void:
	for i in menu.item_count:
		var label := menu.get_item_text(i)
		var child := menu.get_item_submenu_node(i)
		if menu.is_item_checked(i):
			checked.append(label)
			_check(child == null and menu.is_item_checkable(i), "チェックは末端だけ " + label)
		if child:
			_check(not menu.is_item_disabled(i), "階層を開ける " + label)
			_inspect_items(child, checked)
		else:
			_check(menu.is_item_disabled(i), "未接続の候補を無効表示 " + label)


func _capture_output(board: Control, menu: PopupMenu) -> void:
	var path := OS.get_environment("HEADING_SWITCH_PNG")
	if path.is_empty():
		return
	board._panel_layout.append_menu(menu, "inspector")
	menu.remove_item(menu.item_count - 2)
	Switch.style(menu)
	board._panel_layout.add_child(menu)
	menu.position = Vector2i(1050, 150)
	menu.popup()
	await _settle()
	menu.set_focused_item(_index(menu, OUTPUT))
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	root.push_input(key, true)
	await create_timer(0.35).timeout
	await _settle()
	_check(_sub(menu, OUTPUT).visible, "図形の出力切替を開く")
	_check(menu.size == Vector2i(345, 608) and _sub(menu, OUTPUT).size == Vector2i(254, 181), "実機の親と出力候補の寸法")
	print("親 ", menu.size, " 出力 ", _sub(menu, OUTPUT).size, " 位置 ", _sub(menu, OUTPUT).position)
	_check(root.get_texture().get_image().save_png(path) == OK, "図形の出力切替を記録")
	menu.hide()


# hide.log の非表示と復帰後に、候補と同じ名前の階層を先頭に置く。
func _settings(board: Control, panel: Control) -> void:
	for step in 3:
		var dialog := Order.open(board, "object")
		await _settle()
		var found := false
		for row in dialog.rows.get_children():
			if row.get_meta(&"menu_key", "") != "output:基本出力":
				continue
			found = true
			_check(row.get_child(0).button_pressed == (step != 1), "基本出力の表示設定を復元")
			row.get_child(0).button_pressed = step != 0
			if step == 2:
				row.get_child(2).text = "標準描画\\試験"
				dialog.rows.move_child(row, 0)
			break
		_check(found, "出力用の保存名で基本出力を特定")
		dialog.confirmed.emit()
		await _settle()
		var menu: PopupMenu = panel._menu(panel.menus.title)
		var output := _sub(menu, OUTPUT)
		var expected := FIGURE_OUT.duplicate()
		if step != 1:
			expected.erase("基本出力")
		if step == 2:
			expected.push_front("標準描画")
		_verify(output, expected, "標準描画")
		_verify(_sub(menu, INPUT), FIGURE_IN, "図形")
		if step == 2:
			var folder := output.get_item_submenu_node(0)
			var inner := folder.get_item_submenu_node(0) if folder and folder.item_count else null
			_check(inner != null and folder.get_item_text(0) == "試験" and inner.item_count == 1
				and inner.get_item_text(0) == "基本出力", "同名の階層内に基本出力を移動")
			_check(output.item_count > 1 and output.is_item_checked(1), "同名の末端にチェックを残す")
		menu.free()
