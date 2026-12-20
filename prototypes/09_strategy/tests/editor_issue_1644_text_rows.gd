extends "res://tests/editor_issue_1642_inspector_time.gd"


# 表示速度だけの案内を、実際の設定欄とそのキー編集状態から確かめる。
func _check_text_reveal_speed_tip() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":6.0, "layer_order":"free", "tracks":[
		{"id":"plain", "kind":"text", "layer":1, "start":1.0, "end":4.0,
			"properties":{"text":"ABCD", "reveal_speed":0.0}},
		{"id":"keyed", "kind":"text", "layer":2, "start":1.0, "end":4.0,
			"properties":{"text":"ABCD", "reveal_speed":8.0},
			"keys":{"reveal_speed":[[1.0, 12.0, "step"]]}},
		{"id":"compare", "kind":"portrait", "layer":3, "start":1.0, "end":4.0,
			"properties":{}}]})
	board._settings_open = true
	board._object_auto_key = false
	board.select_track(0)
	board.seek(1.5)
	await process_frame
	await process_frame
	var original: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history()
	var help := "1秒間に表示する文字数です。\n未指定（---）なら文字送りはありません。"
	var ordinary := "ドラッグで調整、数値をクリックして入力。今の値を編集します。"
	var suspended := "帯の中に移動して、キーを選ぶか自動キーを有効にしてください。"
	var speed: Control = board._property_rows.reveal_speed.input
	var clock: Button = board._property_rows.reveal_speed.key
	var neighbor: Control = board._property_rows.text_size.input
	_check(speed.is_visible_in_tree() and speed.bar.size.x > 0.0 and speed.editable
		and speed.value == 0.0 and speed._display_number() == "---",
		"表示速度の未指定は従来の数値欄")
	_check(speed.bar.get_tooltip(speed.bar.size / 2.0) == help + "\n" + ordinary,
		"表示速度の未指定でも専用案内と既存操作を表示")
	_check(neighbor.bar.get_tooltip(neighbor.bar.size / 2.0) == ordinary,
		"表示速度の隣のサイズには既存案内だけ")
	board.seek(0.5)
	_check(speed.editable and clock.disabled, "キーなしの表示速度は帯の外でも従来の編集可否")
	_check(speed.bar.get_tooltip(speed.bar.size / 2.0) == help + "\n" + ordinary,
		"帯の外でも編集可能な表示速度は専用案内")
	board.select_track(1)
	board.seek(2.0)
	await process_frame
	speed = board._property_rows.reveal_speed.input
	clock = board._property_rows.reveal_speed.key
	_check(speed.editable and speed.value == 12.0 and not clock.disabled,
		"キーの時刻にある表示速度は従来の値と編集状態")
	_check(speed.bar.get_tooltip(speed.bar.size / 2.0) == help + "\n" + ordinary,
		"正の表示速度のキーでも専用案内")
	board.seek(1.5)
	_check(not speed.editable and not clock.disabled
		and speed.bar.get_tooltip(speed.bar.size / 2.0) == suspended,
		"キーの間で編集不可なら従来の理由を優先")
	board._object_auto_key = true
	board.seek(1.6)
	_check(speed.editable and speed.bar.get_tooltip(speed.bar.size / 2.0) == help + "\n" + ordinary,
		"自動キーで編集可能になれば表示速度の案内に戻る")
	board.seek(0.5)
	_check(not speed.editable and clock.disabled
		and speed.bar.get_tooltip(speed.bar.size / 2.0) == suspended,
		"自動キーが有効でも帯の外では従来の理由")
	board.seek(2.0)
	board._inspector._toggle("object")
	await process_frame
	_check(not speed.bar.is_visible_in_tree(), "テキスト設定を閉じると表示速度のホバー対象は不在")
	board._inspector._toggle("object")
	board.select_track(2)
	await process_frame
	_check(not board._property_rows.has("reveal_speed"), "テキスト以外に表示速度の案内を追加しない")
	_check(board.shot == original and board.get_edit_history() == history and not board.is_edit_dirty(),
		"表示速度の確認や開閉は作品と履歴を変えない")
	board.free()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
		var original := board.shot.duplicate(true)
		var rows := board._property_rows
		var heading := board.find_child("StoryInspectorFold_object", true, false) as Button
		var master := board.find_child("StoryInspectorFold_all", true, false) as Button
		var drawing := board.find_child("StoryInspectorFold_drawing", true, false) as Button
		var hint := "テキストを表示します\nテキストには各種制御文字が利用出来ます"
		_check(heading == board._inspector.groups.object.button and heading.text == "テキスト", "本文の設定グループ見出し")
		_check(heading.tooltip_text == hint and heading.get_tooltip(heading.size / 2.0) == hint, "見出しだけに実機の二行案内")
		_check(master.get_tooltip(master.size / 2.0) == board.track_title(board._current()) and drawing.tooltip_text == "描画", "全体の帯名と描画の案内を保つ")
		var history_before: int = board._history.size()
		heading.pressed.emit()
		await _settle()
		_check(not rows.reveal_speed.input.is_visible_in_tree() and rows.x.input.is_visible_in_tree(), "見出しは本文設定だけを閉じる")
		_check(heading.is_visible_in_tree() and heading.get_tooltip(heading.size / 2.0) == hint, "閉じていても同じ案内")
		heading.pressed.emit()
		await _settle()
		_check(rows.reveal_speed.input.is_visible_in_tree() and board.shot == original and board._history.size() == history_before, "再展開は作品と履歴に影響しない")
		var names := []
		for prop: String in rows:
			if rows[prop].caption.is_visible_in_tree():
				names.append(rows[prop].caption.text)
		_check(names == ["X", "Y", "Z", "中心X", "中心Y", "中心Z", "X軸回転", "Y軸回転", "Z軸回転", "拡大率", "縦横比", "透明度", "サイズ", "字間", "行間", "表示速度", "文字色", "影・縁色"], str(names))
		var speaker := board.find_child("TextSpeaker", true, false)
		_check(not speaker.is_visible_in_tree() and board.find_child("TextBody", true, false).is_visible_in_tree(), "通常は本文だけ")
		_check(not board._property_details.visible and not board.find_child("StoryTrackRemove", true, false).visible, "通常表示に内部の詳細を混ぜない")
		_check(not board.find_child("StoryAudioMix", true, false).visible, "音量は補助欄へ")
		var picker := board.find_child("StoryTextFont", true, false) as OptionButton
		_check(picker.is_visible_in_tree() and picker.text == "Yu Gothic UI" and picker.item_count > 1, "書体一覧")
		_check(picker.size.y == 22 and rows.text_size.input.value == 40.0, "書体欄22px、サイズ40 %s" % picker.size)
		_check(picker.global_position.y > rows.reveal_speed.input.global_position.y and picker.global_position.y < rows.color.input.global_position.y, "表示速度と文字色の間")
		_check_font_picker_arrow(picker)
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		board._show_aux_bars(true)
		await _settle()
		_check(board.find_child("StoryAudioMix", true, false).visible, "補助表示で音量に戻れる")
		_check(board._property_details.visible, "補助表示でキー設定に戻れる")
		_check(speaker.is_visible_in_tree() and rows.outline_size.input.is_visible_in_tree(), "従来欄に戻せる")
		board._inspector._toggle("object")
		board._show_aux_bars(false)
		board._inspector._toggle("object")
		await _settle()
		_check(not rows.outline_size.input.is_visible_in_tree() and rows.outline_color.input.is_visible_in_tree(), "開閉でも混在しない")
		_check(board.shot == original, "切替前後で値を保つ")
		await _check_text_reveal_speed_tip()
		var body := board.find_child("TextBody", true, false) as TextEdit
		body.text = "テスト\nABC"
		body.text_changed.emit()
		await _settle()
		var geometry := preload("res://scripts/strategy/cutscene_object_geometry.gd")
		var canvas := board._canvas
		var first: Rect2 = geometry._text_bounds(canvas, canvas._pose.texts[0])
		rows.text_size.input.value = 68.0
		await _settle()
		var big: Rect2 = geometry._text_bounds(canvas, canvas._pose.texts[0])
		_check(big.size.x > first.size.x and big.size.y > first.size.y, "サイズ変更と選択枠")
		rows.letter_spacing.input.value = 12.0
		rows.line_spacing.input.value = 21.0
		await _settle()
		var spaced: Rect2 = geometry._text_bounds(canvas, canvas._pose.texts[0])
		_check(spaced.size.x > big.size.x and is_equal_approx(spaced.size.y - big.size.y, 21.0), "字間・行間 %s %s" % [big,spaced])
		rows.text_size.input.value = 68.25
		rows.letter_spacing.input.value = 12.4
		await _settle()
		var fractional: Rect2 = geometry._text_bounds(canvas, canvas._pose.texts[0])
		_check(fractional.size.x > spaced.size.x + 1.0 and fractional.size.y > spaced.size.y, "字間とサイズの小数を反映")
		var font: Font = board._canvas._default_text_font()
		var sample := "あいうえお"
		var exact := roundi(font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x)
		var metrics: Dictionary = board._canvas.TextFace.metrics({"text_size":40.0, "letter_spacing":0.4})
		var wrapped: Array = board._canvas.wrap_text_lines(sample, exact, font, metrics)
		_check(wrapped.size() == 2 and wrapped[0].width <= exact and wrapped[1].end == sample.length(), "端数で収まらない末尾を折り返す")
		if picker.item_count > 1:
			var family := picker.get_item_text(1)
			picker.select(1)
			picker.item_selected.emit(1)
			await _settle()
			_check(canvas._frame_layout(canvas._pose.texts[0]).family == family and board.Cuts.validate(board.shot).is_empty(), "書体を反映")
			_check(board.undo_edit() and not board._current().has("font_family"), "書体を取り消し")
			_check(board.redo_edit() and board._current().get("font_family") == family, "書体を再適用")
		var text_index: int = board.selected
		board.add_track("audio")
		await _settle()
		var audio_heading := board.find_child("StoryInspectorFold_object", true, false) as Button
		_check(audio_heading != null and audio_heading.get_tooltip(audio_heading.size / 2.0) == audio_heading.text and audio_heading.text != "テキスト", "別の効果にテキストの案内を出さない")
		board.add_track("portrait")
		var base_id: String = board._current().id
		board.add_track("portrait")
		board._current().clip_base = base_id
		board.select_track(board.selected)
		await _settle()
		var clip_heading := board.find_child("StoryInspectorFold_all", true, false) as Button
		_check(clip_heading.tooltip_text == "クリッピングで使う帯は通常合成です。マスク・輪郭・残像は使えません。", "全体見出しのクリッピング注意を保つ")
		board.select_track(text_index)
		await _settle()
		var text_again := board.find_child("StoryInspectorFold_object", true, false) as Button
		_check(text_again != heading and text_again.get_tooltip(text_again.size / 2.0) == hint, "再選択したテキストの見出しも同じ案内")
		board.free()
	print("文字設定表示 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 実際のフォント欄だけを検査し、字間・書体・履歴の既存判定も残す。
func _check_font_picker_arrow(picker: OptionButton) -> void:
	var arrow := picker.get_theme_icon("arrow")
	_check(arrow != null and arrow.get_size() == Vector2(12, 12)
		and picker.get_theme_constant("arrow_margin") == 4, "矢印の予約幅と右余白を維持")
	if arrow == null:
		return
	var mask := arrow.get_image()
	_check(mask != null and not mask.is_empty(), "フォント欄の矢印の画像")
	if mask == null or mask.is_empty() or mask.get_size() != Vector2i(12, 12):
		return
	var opaque_white := 0
	var partial := 0
	var rows := PackedInt32Array()
	rows.resize(12)
	for y in range(12):
		for x in range(12):
			var pixel := mask.get_pixel(x, y)
			if pixel.a8 >= 32:
				rows[y] += 1
			if pixel.a8 >= 250 and mini(pixel.r8, mini(pixel.g8, pixel.b8)) >= 250:
				opaque_white += 1
			if pixel.a8 > 0 and pixel.a8 < 250:
				partial += 1
	_check(opaque_white >= 18 and partial >= 6 and rows[3] >= 8
		and rows[7] > 0 and rows[7] <= 6 and rows[9] > 0
		and rows[0] == 0 and rows[1] == 0 and rows[10] == 0 and rows[11] == 0,
		"開いた灰色Vではなく白い塗りつぶしの下三角")
