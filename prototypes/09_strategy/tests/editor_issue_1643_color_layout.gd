extends "res://tests/editor_issue_1642_inspector_time.gd"


func _hover_at(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1200),Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":5.0,
			"properties":{"text":"テスト","color":"#efef00ff","outline_color":"#000000ff"}}]})
		board.select_track(0)
		await _settle()
		var scroll: ScrollContainer = board._inspector.contents
		scroll.ensure_control_visible(board._property_rows.outline_color.input)
		await _settle()
		var row := board._property_rows.color.input as Button
		var other := board._property_rows.outline_color.input as Button
		_check(scroll.get_global_rect().encloses(row.get_global_rect()) and scroll.get_global_rect().encloses(other.get_global_rect()), "色行を画面内で操作")
		var origin := row.global_position
		var label: Control = board._property_rows.color.caption
		var before: Dictionary = board.shot.duplicate(true)
		await _hover_at(Vector2(300,300))
		_check(row.size.y == 22 and row.dropper.position.x == 98 and row.dropper.size == Vector2(22,22), "96+2+22 %s" % row.size)
		_check(row.global_position.x - label.global_position.x == 102 and other.global_position.y - origin.y == 24, "見出しと行間")
		_check(row.rgb == "239,239,0" and not row._show_arrow(), "通常時はコードを中央に表示")
		var path := capture.get_basename()+"-%d.png" % extent.y
		if capture:
			var image := root.get_texture().get_image()
			image.save_png(path)
			var yellow := Vector2i(origin) + Vector2i(126,0)
			_check(image.get_pixelv(yellow).to_html(false) == "333333" and image.get_pixelv(yellow+Vector2i(2,2)).to_html(false) == "efef00", "明色の見本")
			_check(image.get_pixelv(yellow+Vector2i(0,24)).to_html(false) == "a8a8a8", "暗色の見本")
		await _hover_at(origin + Vector2(40,11))
		_check(row._show_arrow(), "コードの上でプリセットの矢印")
		await _click(origin + Vector2(89,11))
		row = board._property_rows.color.input
		_check(row.presets.get_popup().visible, "登録色リスト")
		row.presets.get_popup().hide()
		await _settle()
		await _click(row.global_position + Vector2(48,11))
		await _settle()
		row = board._property_rows.color.input
		_check(row.field != null and row.field.has_focus() and row.field.size.x == 96, "入力幅はコードと一致")
		if row.field:
			row.field.release_focus()
			await _settle()
		row = board._property_rows.color.input
		await _click(row.global_position + Vector2(136,11))
		_check(board._color_panel.is_visible_in_tree() and board.channel == "color", "見本で色設定")
		_check(scroll.get_global_rect().encloses(board._property_rows.outline_color.input.get_global_rect()), "色設定を開いても影・縁色を切り替えられる")
		_check(board.shot == before, "開くだけでは色が変わらない")
		var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
		split.split_offset += int(board._inspector.size.x) - 316
		await _settle()
		row = board._property_rows.color.input
		await _hover_at(row.code_button.get_global_rect().get_center())
		var width: float = row.code_button.size.x
		var font: Font = preload("res://scripts/strategy/cutscene_color_row.gd")._edit_font
		_check(width < 82 and font.get_string_size(row.code, HORIZONTAL_ALIGNMENT_LEFT, -1, row._code_size(width)).x <= width, "狭い欄で7文字を表示 %s" % width)
		_check(row.dropper.get_rect().end.x <= row.size.x / 2, "行中央で採色に入らない")
		board.free()
	await _check_color_edit_tooltip()
	print("色の行配置 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))


# 色相環の案内だけを合わせ、色の入力・値表示・採色の案内は残す。
func _check_color_edit_tooltip() -> void:
	for extent: Vector2i in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":5.0,
				"properties":{"text":"甲","color":"#efef00ff","outline_color":"#102030ff"}},
			{"id":"b","kind":"text","layer":2,"start":0.0,"end":5.0,
				"properties":{"text":"乙","color":"#405060ff","outline_color":"#708090ff"}}]})
		var original: Dictionary = board.shot.duplicate(true)
		var history: Dictionary = board.get_edit_history().duplicate(true)
		board._select_band(0, false)
		for selection_size: int in [1, 2]:
			if selection_size == 2:
				board._select_band(1, true)
			await _settle()
			_check(board._band_selection.size() == selection_size, "単独・同種の複数を選択 %s/%d" % [extent, selection_size])
			for prop: String in ["color", "outline_color"]:
				var where: String = "%s/%d/%s" % [extent, selection_size, prop]
				var caption: Button = board._property_rows[prop].caption
				var icon: Button = caption.color_icon
				_check(icon.is_visible_in_tree() and icon.name == &"StoryColorSettings" and icon.accessibility_name == "色設定", "色相環と読み上げ名 " + where)
				var tip: String = icon.get_tooltip(icon.size / 2)
				_check(tip.split("\n")[0] == "色を編集", "色相環の1行目は色を編集 " + where)
				_check(tip.contains("複数選択時は同じ種類の色をまとめて変更"), "一括編集の説明を維持 " + where)
				var row: Button = board._property_rows[prop].input
				var code_button: Button = row.code_button
				_check(code_button.get_tooltip(code_button.size / 2) == "カラーコードを入力（RRGGBB）" and code_button.accessibility_name == "カラーコードを入力", "コード欄の案内と読み上げを維持 " + where)
				var values: Dictionary = [{"color":"#efef00  RGB 239,239,0", "outline_color":"#102030  RGB 16,32,48"},
					{"color":"#405060  RGB 64,80,96", "outline_color":"#708090  RGB 112,128,144"}][selection_size - 1]
				_check(row.get_tooltip(row.size / 2) == values[prop], "見本のコードとRGB値を維持 " + where)
				var dropper: Button = row.dropper
				_check(dropper.get_tooltip(dropper.size / 2) == "スポイト　画面内の色を選択（Esc・右クリックで中止）" and dropper.accessibility_name == "スポイト", "スポイトの範囲・中止・読み上げを維持 " + where)
			var targets: MenuButton = board._color_panel.targets
			_check(targets.get_tooltip(targets.size / 2) == "編集する色を選択", "色設定見出しの別案内を維持")
		_check(board.shot == original and board.get_edit_history() == history, "案内参照だけで作品や履歴を変更しない")
		board.free()
		await _settle()
