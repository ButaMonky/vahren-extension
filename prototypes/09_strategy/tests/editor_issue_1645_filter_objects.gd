# 実機2274の保存結果から各フィルタの最初の数値を照合する。null は数値欄なし。
# 同名の「フィルタ効果」を通らず、空白のメニューから独立した帯を作る。
extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const FIRST := {
	"色調整": {
		"色調補正": 100, "グラデーション": 100, "グラデーションマップ": 100, "単色化": 100,
		"拡張色調補正": 0, "特定色域変換": 16, "拡張色設定": 255},
	"クリッピング": {
		"クリッピング": 0, "斜めクリッピング": 0, "扇クリッピング": 0, "マスク": 0},
	"ぼかし": {
		"ぼかし": 5, "レンズブラー": 5, "放射ブラー": 20, "方向ブラー": 20,
		"モーションブラー": 1},
	"光効果": {
		"グロー": 40, "発光": 100, "閃光": 100, "拡散光": 50,
		"色ずれ": 5},
	"抽出": {
		"エッジ抽出": 100},
	"変形": {
		"波紋": 0, "ラスター": 100, "ディスプレイスメントマップ": 0, "メッシュ変形": 100},
	"加工": {
		"画像合成": 0, "シャープ": 50, "ノイズ除去": 100, "インターレース解除": null,
		"ノイズ": 100, "モザイク": 12},
	"シーンチェンジ": {
		"シーンチェンジ": 0, "発光(シーンチェンジ)": 33, "レンズブラー(シーンチェンジ)": null, "ドア(シーンチェンジ)": null,
		"起き上がる(シーンチェンジ)": 2, "リール回転(シーンチェンジ)": 0, "図形ワイプ(シーンチェンジ)": 40, "図形で隠す(シーンチェンジ)": 240,
		"図形で隠す(放射)(シーンチェンジ)": 100, "砕け散る(シーンチェンジ)": 50, "ページめくり(シーンチェンジ)": 50,
		# 実機に無い自前の項目（#2673 段階6f、作者の決定）。数の欄が無いので数は確かめない。
		"スクリプト(シーンチェンジ)": null},
	"基本効果": {
		"ローテーション": 0, "反転": null},
	"音声効果": {
		"音量フェード": 0.5, "モノラル化": 0, "音量調整": 100,
		# 実機に無い自前の音の効果（#1389、作者の決定）。
		"エコー": 0.3, "残響": 50, "音の高さ": 0},
	"アニメーション効果": {
		"リール回転": 0, "粒子化": 0},
}
var board: Board


# メニュー順に全項目を追加し、大画面のみ選択直後を保存する。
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
		var index := 0
		for group: String in FIRST:
			for title: String in FIRST[group]:
				await _exercise(group, title, index if extent.x == 1920 else -1)
				index += 1
		_check(index == 54, "全54項目（実機の50と自前の4）")
	board.free()
	print("フィルタオブジェクト 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 各数値欄の初期値を確認し、先頭の欄を一目盛り動かして元に戻す。
func _numbers(track: Dictionary, title: String, initial: Variant) -> void:
	var first := ""
	for prop: String in track.properties:
		var value: Variant = track.properties[prop]
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var field := board._property_rows.get(prop, {}).get("input") as Range
		_check(field != null and field.is_visible_in_tree() and is_equal_approx(field.value, value), title + " 数値 " + prop)
		if first.is_empty() and field != null:
			first = prop
	if initial == null or first.is_empty():
		_check(initial == null and first.is_empty(), title + " 数値欄の有無")
		return
	var slider := board._property_rows[first].input as Range
	_check(is_equal_approx(slider.value, initial), title + " 先頭の初期値")
	var before := board.shot.duplicate(true)
	var next := slider.value + (slider.step if slider.value < slider.max_value else -slider.step)
	slider.value = next
	_check(board.shot != before and is_equal_approx(board._current().properties[first], next), title + " 数値変更")
	_check(board.undo_edit() and board.shot == before, title + " 設定取消")


# 既存の空白メニューを展開し、帯の種類・色・案内と追加履歴を調べる。
func _exercise(group: String, title: String, index: int) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0.0)
	var empty := board.shot.duplicate(true)
	board._open_add_menu(2, 1.0)
	var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	if menu == null:
		_check(false, "空白メニュー " + title)
		return
	var filters := _sub(menu, "フィルタオブジェクトを追加")
	var branch := _sub(filters, group)
	_check(filters.item_count == 11 and branch.item_count == FIRST[group].size(), "分類 " + group)
	_choose(branch, title)
	menu.hide()
	await _settle()
	var track := board._current()
	_check(track.get("filter_name") == title and board.shot.tracks.size() == 1, "追加と選択 " + title)
	if track.get("filter_name") != title:
		return
	var kind := "filter_object"
	var ink := Color("30b030")
	if group == "音声効果":
		kind = "audio_filter_object"
		ink = Color("b8b030")
	elif group == "シーンチェンジ":
		kind = "transition_object"
		ink = Color("30b0c0")
	_check(track.kind == kind and line._band_color(kind) == ink, "帯色 " + title)
	_check(board.track_title(track) == title, "案内名 " + title)
	if group == "音声効果":
		board._set_track_preview_mute(true)
		_check(board._preview_state(track) == "消音", "音声フィルタの切り替え")
		board._set_track_preview_mute(false)
	_check(track.layer == 2 and track.start == 1.0 and track.end == 4.0, "位置と長さ " + title)
	_check(board._band_caption(track) == title and board._object_label(track) == title, "帯と一覧 " + title)
	var point := Vector2(line.pixel(1.25), line.HEADER + line.row_height * 1.5)
	_check(line._get_tooltip(point).begins_with(title + "\n"), "案内 " + title)
	_check(board._inspector.master.text == title and not board._inspector.groups.has("drawing"), "見出し " + title)
	_check(Board.Cuts.validate(board.shot).is_empty() and track.filter_options is Dictionary, "帯の検査 " + title)
	if index >= 0:
		var path := OS.get_environment("TEMP").path_join("filter1645-%d.png" % index)
		_check(root.get_texture().get_image().save_png(path) == OK, "撮影 " + title)
	var added := board.shot.duplicate(true)
	var aux: Array = board._inspector.aux_fields
	_check(not aux.is_empty() and not aux.any(func(item): return item.visible), title + " 補助欄非表示")
	for key: String in track.filter_options:
		var field := board._fields.find_child("StoryFilter_" + key, true, false)
		_check(field != null and field.is_visible_in_tree(), title + " 設定 " + key)
	if title in ["画像合成", "グラデーションマップ"]:
		await _check_image_picker("画像" if title == "画像合成" else "パターン画像")
	if title == "色調補正":
		var toggle := board._fields.find_child("StoryFilter_飽和する", true, false) as BaseButton
		toggle.button_pressed = false
		_check(not board._current().filter_options["飽和する"], "チェック変更")
		_check(board.undo_edit() and board.shot == added, "チェック取消")
		var picker := board._fields.find_child("StoryFilter_色空間", true, false) as OptionButton
		picker.item_selected.emit(1)
		_check(board._current().filter_options["色空間"] == "OKLAB", "色空間変更")
		_check(board.undo_edit() and board.shot == added, "色空間取消")
	if title == "グラデーションマップ":
		_check(is_equal_approx(board._property_rows["filter_02_02"].input.step, 0.001), "位相の刻み")
	if title == "図形で隠す(シーンチェンジ)":
		board._property_rows["filter_39_08"].input.value = 0.9
		_check(is_equal_approx(board._current().properties.filter_39_08, 0.3), "エッジ高さの上限")
		_check(board.undo_edit() and board.shot == added, "エッジ高さ取消")
	_numbers(board._current(), title, FIRST[group][title])
	_check(board.undo_edit() and board.shot == empty, "追加取消 " + title)
	_check(board.redo_edit() and board.shot == added, "再追加 " + title)


# 独立したフィルタ帯から開く画像選択窓を確認する。
func _check_image_picker(field_name: String) -> void:
	var button := board._fields.find_child("StoryFilter_" + field_name, true, false) as Button
	_check(button != null, field_name + " の画像選択ボタン")
	if button == null:
		return
	button.pressed.emit()
	await _settle()
	var visible_files := board.find_children("*", "FileDialog", true, false).filter(func(node: Node) -> bool: return node.visible)
	_check(visible_files.size() == 1, field_name + " のファイル選択窓")
	if visible_files.size() != 1:
		return
	var dialog := visible_files[0] as FileDialog
	_check(dialog.title == field_name, field_name + " の見出し")
	_check(dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE and dialog.filters == PackedStringArray(["*.png,*.jpg,*.jpeg,*.bmp,*.webp ; 画像ファイル", "*.* ; すべてのファイル"]), field_name + " の単一選択とフィルター")
	dialog.get_cancel_button().pressed.emit()
	await _settle()
	_check(not is_instance_valid(dialog), field_name + " の取消")
