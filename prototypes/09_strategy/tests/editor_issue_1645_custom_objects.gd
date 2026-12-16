# レイヤーの空き段から実メニューでカスタムオブジェクトを追加する。
# 実機2269の保存値を項目名で照合し、色・数値・選択肢・チェックの編集を確認する。
extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const DEFAULTS := {
	"音声波形表示": {
		"ファイル": "", "波形のプリセット": "",
		"横幅": 800, "高さ": 400, "再生位置": 0, "再生速度": 100, "音量": 100,
		"波形の色": "#ffffff", "スペクトラム表示": false, "ミラー表示": false, "横解像度": 0, "縦解像度": 0,
		"横スペース": 0, "縦スペース": 0},
	"集中線": {
		"濃さ": 40, "速さ": 25, "中心幅": 300, "色": "#ffffff"},
	"カウンター": {
		"初期値": 0, "速度": 1, "サイズ": 34, "表示形式": "標準", "フォント名": "MS UI Gothic",
		"装飾タイプ": "標準文字", "文字色": "#ffffff", "影・縁色": "#000000"},
	"レンズフレア": {
		"方向X": 350, "方向Y": 300, "サイズ": 230, "光芒強さ": 0.5, "光芒長さ": 1.3,
		"光芒数": 30, "光芒拡大率": 1.1, "光芒変化速度": 1.1, "虹輪強さ": 0.6, "虹輪拡大率": 1.2,
		"虹輪開閉率": 1.1, "虹輪数": 1, "光輪強さ": 0.15, "光輪拡大率": 1, "点滅": 0.2,
		"形状角度": 20, "形状": "円", "光芒色": "#ffffff", "光輪ｽｸﾘｰﾝ合成": false},
	"雲": {
		"速度": 8, "方向": 0, "濃さ": 50, "傾き": 0, "空気遠近": 100,
		"形状": 4, "変化速度": 4, "解像度": 30, "位置補正": 25, "色": "#ffffff"},
	"星": {
		"個数": 1500, "速度": 6, "広がり": 12, "奥行き": 20, "サイズ": 30,
		"色": "#ddddff", "形状": "円", "フェードイン時間": 0.15, "フェードアウト時間": 0.15},
	"雪": {
		"個数": 1500, "速度": 8, "方向": 0, "ゆらぎ幅": 2, "ゆらぎ速度": 2,
		"奥行き": 15, "サイズ": 15, "色": "#ffffff", "形状": "円", "単一オブジェクト化": false},
	"雨": {
		"個数": 1200, "速度": 4, "方向": 40, "拡散": 20, "奥行き": 10,
		"長さ": 4, "色": "#ffffff", "単一オブジェクト化": false},
	"ランダム小物配置(カメラ制御)": {
		"数": 1000, "範囲": 4000, "サイズ": 20, "回転速度": 50, "色": "#ffffff",
		"形状": "球形", "ランダム色": false},
	"ライン(移動軌跡)": {
		"ライン幅": 16, "先端": 48, "先端角度": 0, "先端位置補正": 70, "先端図形": "三角形",
		"固定速度": 0, "描画間隔": 10, "最小間隔": 2, "主線描画(%)": 100, "補助描画(%)": 0,
		"色": "#ffffff"},
	"扇型": {
		"中心角": 270, "サイズ": 100, "ライン幅": 2000, "色": "#ffffff"},
	"多角形": {
		"座標": "0,-150,130,75,-130,75",
		"色": "#ffffff", "ライン幅": 20, "頂点数": 3, "固定ｻｲｽﾞ": 0, "縦横比": 0, "繰り返し描画数": 1,
		"繰り返し分周": 1, "簡易塗り潰し": false},
	"フレア": {
		"サイズ": 300, "光芒長さ": 85, "光芒数": 35, "光芒強さ": 0.5, "光芒変化速度": 0.2,
		"水平光芒": 800, "水平光芒高さ": 0.1, "水平光芒数": 1, "点滅": 0, "光芒色": "#9999ff"},
	"水面": {
		"速度": 5, "方向": -120, "波紋": 30, "傾き": 0, "波紋幅": 5,
		"波紋位置": 300, "波紋速度": 20, "水平境界ぼかし": 5, "解像度": 50, "位置補正": 25,
		"色": "#005ab4"},
}
var board: Board


# 表示サイズを変えて同じ14種類を操作する。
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
		for index in DEFAULTS.size():
			await _exercise(extent, index, DEFAULTS.keys()[index])
	await _preset_keys()
	board.free()
	print("カスタムオブジェクト 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# メニューが構築されたら項目の決定を通知する。子メニューの自動展開は待たない。
func _add_custom(index: int, title: String) -> void:
	board._open_add_menu(2, 1.0)
	var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	_check(menu != null, "空白のメニュー " + title)
	if menu == null:
		return
	var media := _sub(menu, "メディアオブジェクトを追加")
	var custom := _sub(media, "カスタムオブジェクト")
	_check(_index(custom, title) == index, "メニュー順 " + title)
	_choose(custom, title)
	menu.hide()
	await _settle()


# 「縦横比」などの同名欄があるため標準描画を候補から外す。
func _property(label: String) -> String:
	for prop: String in board._property_rows:
		if prop not in Board.Cuts.STANDARD_DRAW_ORDER and board._property_rows[prop].caption.text == label:
			return prop
	return ""


# 画面に出ている設定と実機で保存した値を比較する。
func _defaults(title: String) -> void:
	for label: String in DEFAULTS[title]:
		var expected: Variant = DEFAULTS[title][label]
		var message := title + " " + label + "の初期値"
		if expected is bool or (expected is String and not expected.begins_with("#")):
			var field := board._fields.find_child("StoryCustom_" + label, true, false)
			if label in ["ファイル", "座標"]:
				_check(field is Button and field.text == expected, message)
			elif expected is bool:
				_check(field is BaseButton and field.button_pressed == expected, message)
			else:
				_check(field is OptionButton and field.text == expected, message)
			continue
		var prop := _property(label)
		if prop.is_empty():
			_check(false, "項目が見つからない " + title + " " + label)
			continue
		var input: Control = board._property_rows[prop].input
		if expected is String:
			_check(input is Board.ColorRow and input.code == expected, message)
		else:
			_check(input is Range and is_equal_approx(input.value, float(expected)), message)


# 色設定で集中線を赤に変え、次の撮影までに色設定を閉じる。
func _change_color() -> void:
	var prop := _property("色")
	if prop.is_empty():
		return
	board._open_row_color(prop)
	await _settle()
	var source: ColorPickerButton = board._color_panel.source
	_check(source != null, "集中線の色設定")
	if source != null:
		source.color = Color.RED
		source.color_changed.emit(Color.RED)
		await _settle()
		_check(board._property_rows[prop].input.sample == Color.RED, "集中線を赤に変更")
	board._panel_layout._set_open("color", false)
	await _settle()


# 各種類で一つ設定を操作する。手入力以外の種類も通常の変更通知を通す。
func _edit(title: String) -> void:
	if title == "集中線":
		await _change_color()
	elif title == "カウンター":
		var picker := board._fields.find_child("StoryCustom_表示形式", true, false) as OptionButton
		_check(picker != null and picker.item_count > 1, "カウンターの表示形式")
		if picker == null or picker.item_count < 2:
			return
		var index := (picker.selected + 1) % picker.item_count
		var next := picker.get_item_text(index)
		picker.select(index)
		picker.item_selected.emit(index)
		_check(board._current().frame_source.options.get("表示形式") == next, "表示形式を変更")
	elif title == "雪":
		var check := board._fields.find_child("StoryCustom_単一オブジェクト化", true, false) as BaseButton
		if check != null:
			check.button_pressed = true
		_check(board._current().frame_source.options.get("単一オブジェクト化") == true, "雪を単一オブジェクト化")
	else:
		var first := ""
		for label: String in DEFAULTS[title]:
			if typeof(DEFAULTS[title][label]) in [TYPE_INT, TYPE_FLOAT]:
				first = label
				break
		var prop := _property(first)
		if prop.is_empty():
			return
		var field := board._property_rows[prop].input as Range
		if field == null:
			_check(false, title + "の数値欄 " + first)
			return
		var next := field.value + (1.0 if field.value < field.max_value else -1.0)
		field.value = next
		_check(is_equal_approx(board._current().properties.get(prop, -INF), next), title + "の変更 " + first)


# 帯名・案内・見出しを調べ、初期表示を保存してから編集し、履歴を往復する。
func _dialog(title: String) -> void:
	var file := title == "音声波形表示"
	var key := "ファイル" if file else "座標"
	var expected := "C:/sample.wav" if file else "10,20,30,40,50,60"
	var original := board.shot.duplicate(true)
	for accept in [false, true]:
		var button := board._fields.find_child("StoryCustom_" + key, true, false) as Button
		button.pressed.emit()
		await _settle()
		var dialog := board.find_child("StoryWaveFile" if file else "StoryPolygonCoordinates", true, false) as AcceptDialog
		_check(dialog != null and dialog.visible, "入力窓 " + key)
		if not dialog:
			return
		if file:
			_check(dialog.title == "音声ファイル", "音声波形表示のファイル選択の表題")
			if accept:
				(dialog as FileDialog).file_selected.emit(expected)
			else:
				dialog.canceled.emit()
		else:
			dialog.find_child("StoryPolygonPoints", true, false).text = expected
			if accept:
				dialog.confirmed.emit()
			else:
				dialog.canceled.emit()
			dialog.hide()
		await _settle()
		if accept:
			_check(board._current().frame_source.options[key] == expected and button.tooltip_text == expected, "入力の確定と案内 " + key)
			_check(board.undo_edit() and board.shot == original, "入力を取り消す " + key)
		else:
			_check(board.shot == original, "入力をキャンセル " + key)
		await _settle()


func _exercise(extent: Vector2i, index: int, title: String) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0.0)
	await _settle()
	var empty := board.shot.duplicate(true)
	await _add_custom(index, title)
	var track := board._current()
	_check(track.has("frame_source") and board.shot.tracks.size() == 1, "追加と選択 " + title)
	if not track.has("frame_source"):
		return
	_check(track.layer == 2 and track.start == 1.0 and track.end == 4.0, "位置と長さ " + title)
	_check(board._band_caption(track) == title and board._object_label(track) == title, "帯と一覧 " + title)
	var point := Vector2(line.pixel(1.25), line.HEADER + line.row_height * 1.5)
	_check(line._get_tooltip(point).begins_with(title + "\n00:00:01.00 (00:03.00)\n"), "帯の案内 " + title)
	_check(board._inspector.master.text == title + " [標準描画]" and board._inspector.groups.has("drawing"), "見出し " + title)
	_defaults(title)
	if title == "音声波形表示":
		var initial := board.shot.duplicate(true)
		var preset := board._fields.find_child("StoryCustom_波形のプリセット", true, false) as OptionButton
		_check(preset != null and preset.item_count == 5, "波形のプリセット5種")
		if preset != null and preset.item_count == 5:
			preset.select(4)
			preset.item_selected.emit(4)
			await _settle()
			var wave := board._current()
			_check(wave.properties.custom_wave_res_x == 40 and wave.properties.custom_wave_res_y == 40 and wave.properties.custom_wave_gap_x == 80 and wave.properties.custom_wave_gap_y == 0, "Type5の解像度と間隔")
			_check(wave.frame_source.options["スペクトラム表示"] and wave.frame_source.options["ミラー表示"], "Type5の表示")
			_check(board.undo_edit() and board.shot == initial, "波形の6項目を一度で戻す")
			await _settle()
	var added := board.shot.duplicate(true)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if extent.x == 1920 and not path.is_empty():
		_check(root.get_texture().get_image().save_png(path.get_basename() + "-%d.png" % index) == OK, "撮影 " + title)
	if title in ["音声波形表示", "多角形"]:
		await _dialog(title)
	await _edit(title)
	var saved := board.shot.duplicate(true)
	_check(saved != added and Board.Cuts.validate(saved).is_empty(), "変更後の検査 " + title)
	_check(board.undo_edit() and board.shot == added, "編集の取消 " + title)
	_check(board.undo_edit() and board.shot == empty, "追加の取消 " + title)
	_check(board.redo_edit() and board.redo_edit() and board.shot == saved, "変更後へ復元 " + title)


# 最後の数値だけにキーを置く。書けない場合は先頭の解像度もチェックも変えない。
func _preset_keys() -> void:
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	await _add_custom(0, "音声波形表示")
	var shot := board.shot.duplicate(true)
	shot.tracks[0].keys["custom_wave_gap_y"] = [[0.0, 5.0, "linear"], [2.0, 25.0]]
	board.edit_shot(shot)
	board.select_track(0)
	var auto := board._object_auto_key
	for position: float in [0.0, 2.0, 1.0]:
		board._object_auto_key = position == 0.0
		board.seek(position)
		await _settle()
		var before := board.shot.duplicate(true)
		var preset := board._fields.find_child("StoryCustom_波形のプリセット", true, false) as OptionButton
		preset.select(4)
		preset.item_selected.emit(4)
		await _settle()
		if position != 1.0:
			_check(board.shot == before, "帯外か自動キーオフで一括変更しない " + str(position))
		else:
			_check(board._current().keys.custom_wave_gap_y[0][1] == 0.0 and board._current().properties.custom_wave_res_x == 40.0, "既存キーと基準値を一括変更")
			_check(board.undo_edit() and board.shot == before, "波形のキーと基準値を戻す")
	board._object_auto_key = auto
