# 空白の「フィルタ効果を追加」から、通常・音声の独立した帯を調べる。
# 実機2278の順と先頭の数値。空の分類名は直下の項目、null は数値欄なし。
extends "res://tests/editor_issue_1645_filter_objects.gd"

const EFFECTS := {
	"色調整": {
		"色調補正": 100, "グラデーション": 100, "グラデーションマップ": 100, "単色化": 100,
		"拡張色調補正": 0, "特定色域変換": 16, "拡張色設定": 255},
	"クリッピング": {
		"クリッピング": 0, "斜めクリッピング": 0, "扇クリッピング": 0, "マスク": 0},
	"ぼかし": {
		"ぼかし": 5, "レンズブラー": 5, "放射ブラー": 20, "方向ブラー": 20,
		"モーションブラー": 1, "境界ぼかし": 5},
	"光効果": {
		"グロー": 40, "発光": 100, "閃光": 100, "拡散光": 50,
		"ライト": 100, "色ずれ": 5},
	"装飾": {
		"縁取り": 5, "枠線": 0, "ドロップシャドウ": -40, "凸エッジ": 4},
	"抽出": {
		"クロマキー": 16, "ルミナンスキー": 2048, "カラーキー": 400, "エッジ抽出": 100},
	"変形": {
		"波紋": 0, "ラスター": 100, "極座標変換": 0, "ディスプレイスメントマップ": 0,
		"リサイズ": 100, "立方体(カメラ制御)": 200, "球体(カメラ制御)": 200, "簡易変形": 0,
		"簡易変形(カメラ制御)": 0, "万華鏡": 0, "メッシュ変形": 100, "揺らぎ": 8},
	"加工": {
		"画像合成": 0, "シャープ": 50, "ノイズ除去": 100, "インターレース解除": null,
		"ノイズ": 100, "モザイク": 12},
	"": {
		"オフスクリーン描画": null},
	"配置": {
		"画像ループ": 1, "オブジェクト分割": 10, "座標の拡大縮小(個別オブジェクト)": 100, "座標の回転(個別オブジェクト)": 0,
		"円形配置": 100, "ランダム配置": 50, "ミラー": 0},
	"切り替え効果": {
		"フェード": 0.5, "ワイプ": 0.5, "画面外から登場": 0.5, "ランダム方向から登場": 1.5,
		"拡大縮小して登場": 0.3, "ランダム間隔で落ちながら登場": 0.5, "弾んで登場": 2, "広がって登場": 0.3,
		"起き上がって登場": 0.6, "何処からともなく登場": 0.3, "点滅して登場": 1},
	"アニメーション効果": {
		"振動": 10, "スクリプト制御": null, "震える": 5, "振り子": 2,
		"弾む": 20, "反復移動": 20, "砕け散る": 0, "点滅": 1,
		"リール回転": 0, "粒子化": 0, "マウスに合わせて動く": 100},
	"仮想バッファ": {
		"ノイズ(仮想バッファ)": 100},
	"カメラ制御": {
		"平行光源(カメラ制御)": 0, "スポット光源(カメラ制御)": 0, "点光源(カメラ制御)": 0, "環境光(カメラ制御)": 50,
		"ライトブルーム(カメラ制御)": 100, "材質設定(カメラ制御)": 70, "カメラ制御オプション": null},
	"基本効果": {
		"座標": 0, "拡大率": 100, "透明度": 0, "回転": 0,
		"領域拡張": 0, "ローテーション": 0, "反転": null},
	"音声効果": {
		"音量フェード": 0.5, "モノラル化": 0, "音量調整": 100,
		# 実機に無い自前の音の効果（#1389、作者の決定）。
		"エコー": 0.3, "残響": 50, "音の高さ": 0},
	"カメラ効果": {
		"手ぶれ": 10, "目標中心回転": 0, "目標サイズ固定視野角": 0},
}


# 全103項目（自前の音の効果3つを含む、#1389）を二つの解像度で開く。大画面では編集前の状態を記録する。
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
		for group: String in EFFECTS:
			for title: String in EFFECTS[group]:
				await _effect(group, title, index if extent.x == 1920 else -1)
				index += 1
		_check(index == 103, "効果103種")
	_filter_list()
	board.free()
	print("フィルタ効果帯 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 同名のフィルタオブジェクトと区別し、再生用の画像や音声を増やさず帯だけを作る。
func _effect(group: String, title: String, index: int) -> void:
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
	var effects := _sub(menu, "フィルタ効果を追加")
	var branch := effects if group.is_empty() else _sub(effects, group)
	_check(effects.item_count == 17 and (group.is_empty() or branch.item_count == EFFECTS[group].size()), "分類 " + group)
	_choose(branch, title)
	menu.hide()
	await _settle()
	var track := board._current()
	var kind := "audio_effect_band" if group == "音声効果" else "effect_band"
	_check(track.get("kind") == kind and track.get("filter_name") == title and board.shot.tracks.size() == 1, "追加と選択 " + title)
	if track.get("kind") != kind:
		return
	_check(line._band_color(kind) == Color("30b0c0") and line._selection_color(kind) == Color("50c0d0"), "効果帯の色 " + title)
	_check(line.object_category(kind) == 1, "一覧でフィルタに分類 " + title)
	_check(track.layer == 2 and track.start == 1.0 and track.end == 4.0, "位置と長さ " + title)
	_check(board._band_caption(track) == title and board._object_label(track) == title, "帯と一覧 " + title)
	var point := Vector2(line.pixel(1.25), line.HEADER + line.row_height * 1.5)
	_check(line._get_tooltip(point).begins_with(title + "\n"), "案内 " + title)
	_check(board._inspector.master.text == title and not board._inspector.groups.has("drawing"), "見出し " + title)
	if board._inspector.groups.has("object"):
		_check(not board._inspector.groups.object.button.visible, "見出しは一行 " + title)
	_check(not board._inspector.switches.values().any(func(icon): return icon.visible), "効果の見出しボタン " + title)
	_check(Board.Cuts.validate(board.shot).is_empty(), "帯の検査 " + title)
	if index >= 0:
		var path := OS.get_environment("TEMP").path_join("effect1645-%d.png" % index)
		_check(root.get_texture().get_image().save_png(path) == OK, "撮影 " + title)
	var added := board.shot.duplicate(true)
	for key: String in track.filter_options:
		var field := board._fields.find_child("StoryFilter_" + key, true, false)
		_check(field != null and field.is_visible_in_tree(), title + " 設定 " + key)
	if title == "色調補正":
		var toggle := board._fields.find_child("StoryFilter_飽和する", true, false) as BaseButton
		if toggle != null:
			toggle.button_pressed = false
			_check(not board._current().filter_options["飽和する"], "チェック変更")
			_check(board.undo_edit() and board.shot == added, "チェック取消")
	if title == "ミラー":
		var picker := board._fields.find_child("StoryFilter_ミラーの方向", true, false) as OptionButton
		_check(picker != null and picker.selected == 1, "ミラーの初期方向")
		if picker != null:
			picker.item_selected.emit(2)
			_check(board._current().filter_options["ミラーの方向"] == "左側", "ミラーの方向変更")
			_check(board.undo_edit() and board.shot == added, "ミラーの方向を戻す")
	if title == "スクリプト制御":
		var body := board._fields.find_child("StoryFilter_スクリプト", true, false) as TextEdit
		_check(body != null, "複数行の入力欄")
		if body != null:
			body.insert_text_at_caret("一行目\n二行目")
			await _settle()
			_check(board._current().filter_options["スクリプト"] == "一行目\n二行目", "文字列だけ保存")
			_check(board.undo_edit() and board.shot == added, "文字列編集取消")
	_numbers(board._current(), title, EFFECTS[group][title])
	_check(board.undo_edit() and board.shot == empty, "追加取消 " + title)
	_check(board.redo_edit() and board.shot == added, "再追加 " + title)

# オブジェクト一覧の種別と映像・音声の絞り込みを独立に確認。
func _filter_list() -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board._add_at_layer("色調補正", 1, 0.0, true)
	board._add_at_layer("音量調整", 2, 0.0, true)
	board.seek(0.0)
	var objects := board._objects
	for index in [1, 2, 3, 4]:
		objects.filters[index] = false
		objects._sync_objects(false)
		_check(objects.rows == {1: [], 2: [0, 1], 3: [1], 4: [0]}[index], "一覧の表示条件 " + str(index))
		objects.filters[index] = true
