# パーティクル出力の通常版とカメラ制御版を空き段から追加する。
# 実機2242の保存値と数値欄、選択肢、チェック、取り消しを照合する。
extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const TITLE := "パーティクル出力"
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
		await _exercise(extent, false)
		await _exercise(extent, true)
	board.free()
	print("パーティクル出力 成功 ",passed," 失敗 ",failed)
	quit(int(failed > 0))


# 実際のポップアップに方向キーと決定を送る。
func _menu_key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


# 空き段を右クリックし、パーティクルの子メニューまでたどる。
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
	var branch := "パーティクル"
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


# 出力の欄を図形側の同名項目と区別する。
func _output_field(label: String) -> Node:
	return board._fields.find_child("StoryParticle_" + label, true, false)


# 保存値と画面上の初期値を個別に照合する。
func _defaults(values: Dictionary, camera: bool) -> void:
	var expected := {
		"図形の種類": "円", "サイズ": 100.0, "縦横比": 0.0, "ライン幅": 4000.0, "角を丸くする": false,
		"X": 0.0, "Y": 0.0, "Z": 0.0, "出力頻度": 40.0 if camera else 20.0,
		"出力速度": 400.0, "加速度": 0.0, "拡散角度": 45.0 if camera else 30.0,
		"透過率": 0.0, "透過速度": 0.0, "拡大率": 100.0, "拡大速度": 0.0,
		"重力": 0.0, "生存時間": 0.0, "出力終了調整": 0.0, "合成モード": "通常",
		"移動範囲の座標からランダムに出力": false, "出力方向の基準を移動方向にする": false,
	}
	if camera:
		expected.merge({
			"出力方向X": 0.0, "出力方向Y": 1000.0, "出力方向Z": 0.0,
			"X軸回転": 0.0, "Y軸回転": 0.0, "Z軸回転": 0.0,
			"X軸回転速度": 0.0, "Y軸回転速度": 0.0, "Z軸回転速度": 0.0,
			"回転角の基準": "回転角の基準を出力方向にする",
		})
	else:
		expected.merge({"出力方向": 0.0, "回転角": 0.0, "回転速度": 0.0,
			"回転角の基準を出力方向にする": false, "3Dランダム回転": false})
	for label: String in expected:
		_check(values.get(label) == expected[label], "初期値 " + label)
		var field := _output_field(label)
		if expected[label] is bool:
			_check(field is BaseButton and field.button_pressed == expected[label], "チェック " + label)
		elif expected[label] is String:
			_check(field is OptionButton and field.text == expected[label], "選択 " + label)
		else:
			_check(field is Range and field.value == expected[label], "数値 " + label)
	_check(_output_field("出力方向" if camera else "出力方向Y") == null, "別種類の方向欄を混ぜない")


# 帯と案内を確かめ、出力の数値・選択肢・チェックを一つずつ変更する。
func _exercise(extent: Vector2i, camera: bool) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	await _settle()
	var empty := board.shot.duplicate(true)
	var title := TITLE + ("(カメラ制御)" if camera else "")
	await _add_source(2, title)
	var track := board._current()
	_check(track.get("kind") == "particle" and track.has("particle_output"), title + "を選択")
	if not track.has("particle_output"):
		return
	_check(track.layer == 2 and track.start == 1.0 and track.end == 4.0, "追加位置と長さ")
	_check(track.particle_output.camera == camera, "出力の種類")
	_check(board._band_caption(track) == (title if camera else "粒子"), "帯の自動名")
	var line := board._timeline
	var point := Vector2(line.pixel(1.25), line.HEADER + line.row_height * 1.5)
	_check(line._get_tooltip(point).begins_with(title + "\n00:00:01.00 (00:03.00)\n"), "帯の案内")
	_check(board._inspector.master.text == "図形 [" + title + "]", "図形の見出し")
	var groups: Dictionary = board._inspector.groups
	_check(groups.has("output") and groups.output.button.text == title, "出力の見出し")
	if not groups.has("output"):
		return
	_defaults(track.particle_output.values, camera)
	var added := board.shot.duplicate(true)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if extent.x == 1920 and not path.is_empty():
		if not camera:
			path = path.get_basename() + "-normal.png"
		_check(root.get_texture().get_image().save_png(path) == OK, "帯と設定を撮影")
	var frequency := _output_field("出力頻度") as Range
	if frequency == null:
		return
	_check(frequency.get_parent().get_child(1).tooltip_text == "1秒間に出力するパーティクルの数を指定します", "出力頻度の案内")
	_check(frequency.max_value == 5000.0 and frequency.step == 0.1, "頻度の上限と桁数")
	_check(_output_field("拡大率")._display_number() == "100.000", "拡大率の桁数")
	_check(_output_field("出力方向Y" if camera else "出力方向").min_value == (-10000.0 if camera else -3600.0), "方向の範囲")
	if camera:
		_check(_output_field("出力方向Y").get_parent().get_child(1).tooltip_text == "出力するY軸方向を指定します", "Y方向の案内")
	groups.output.button.pressed.emit()
	await _settle()
	_check(not frequency.is_visible_in_tree(), "出力を折りたたむ")
	groups.output.button.pressed.emit()
	await _settle()
	_check(frequency.is_visible_in_tree(), "出力を再展開")
	frequency.value = 35.5
	await _settle()
	_check(board._current().particle_output.values["出力頻度"] == 35.5, "出力頻度を変更")
	var label := "回転角の基準" if camera else "合成モード"
	var picker := _output_field(label) as OptionButton
	_check(picker != null and picker.item_count > 1, "候補の切り替え")
	if picker == null or picker.item_count < 2:
		return
	if camera:
		var options := []
		for i in picker.item_count:
			options.append(picker.get_item_text(i))
		_check(options == ["標準", "回転角の基準をカメラ方向にする", "回転角の基準を出力方向にする", "3Dランダム回転"], "回転角の基準4種")
	var choice := picker.get_item_text(1)
	picker.select(1)
	picker.item_selected.emit(1)
	await _settle()
	_check(board._current().particle_output.values[label] == choice, label + "を変更")
	var flag := "移動範囲の座標からランダムに出力"
	var toggle := _output_field(flag) as BaseButton
	if toggle == null:
		return
	toggle.button_pressed = true
	await _settle()
	_check(board._current().particle_output.values[flag] and Board.Cuts.validate(board.shot).is_empty(), "ランダム出力を有効化")
	var saved := board.shot.duplicate(true)
	for i in 3:
		_check(board.undo_edit(), "設定の取消")
	_check(board.shot == added and board.undo_edit() and board.shot == empty, "設定を戻して追加を取り消す")
	for i in 4:
		_check(board.redo_edit(), "やり直し")
	_check(board.shot == saved, "全設定を復元")
