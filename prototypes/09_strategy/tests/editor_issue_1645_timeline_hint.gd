extends "res://tests/editor_issue_1645_layer_names.gd"

const Hint := preload("res://scripts/strategy/cutscene_timeline_hint.gd")


func _hover(line: Control, point: Vector2, path: String) -> void:
	var move := InputEventMouseMotion.new()
	move.position = line.get_global_transform_with_canvas() * point
	move.global_position = move.position
	move.relative = Vector2.RIGHT
	root.push_input(move, true)
	await create_timer(0.95).timeout
	await _settle()
	var shown := false
	for popup in line.get_children(true):
		if popup is PopupPanel and popup.visible and popup.theme_type_variation == &"TooltipPanel":
			print(path, popup.position, popup.size)
			for label in popup.get_children(true):
				if label is Label and label.text == line._get_tooltip(point):
					shown = true
					_check(Rect2i(Vector2i.ZERO, root.size).encloses(Rect2i(popup.position, popup.size)), "吹き出しが窓内")
	_check(shown, "実際のホバー " + path)
	if OS.get_environment("VAHREN_BAND_CAPTURE") != "":
		root.get_texture().get_image().save_png(path)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "name": "朝", "layer": 1, "start": 0.0, "end": 3.0, "properties": {"text": "霧の渡し場"}},
			{"id": "b", "kind": "text", "name": "夕", "layer": 1, "start": 4.0, "end": 7.0, "properties": {"text": "どこへ行く？"}}]})
		board.select_track(0)
		board._panel_layout._set_open("layer", true)
		await _settle()
		var line := board._timeline
		var panel := board._layer_panel
		var before: Dictionary = board.shot.duplicate(true)
		panel.show_layer(1)
		panel._fields["X"].value_changed.emit(42.0)
		panel._fields["音量"].value_changed.emit(78.5)
		panel.show_layer(3)
		panel._fields["Y"].value_changed.emit(-21.0)
		panel._fields["左右"].value_changed.emit(-12.3)
		board._panel_layout._set_open("layer", false)
		await _settle()
		var row := Vector2(35, line.HEADER + line.row_height * 0.5)
		var empty := row + Vector2(0, line.row_height * 2)
		var tip: String = line._get_tooltip(row)
		_check(tip.contains("X: 42　Y: 0　音量: 78.5　左右: 0.0") and tip.contains("並べ替え"), tip)
		tip = line._get_tooltip(empty)
		_check(tip.contains("空き") and tip.contains("X: 0　Y: -21　音量: 100.0　左右: -12.3"), tip)
		_check(line._get_tooltip(Vector2(line.pixel(1.5), row.y)).begins_with("テキスト : 朝\n00:00:00.00 (00:03.00)"), "先の帯")
		var band := Vector2(line.pixel(5.0), row.y)
		tip = line._get_tooltip(band)
		_check(tip.begins_with("テキスト : 夕\n00:00:04.00 (00:03.00)") and tip.contains("キーを移動"), tip)
		_check(line._get_tooltip(Vector2(line.pixel(7.0), row.y)).contains("帯の端"), "端の案内")
		_check(Hint.band(board, {"kind":"text", "name":"テキスト", "start":1.0/60, "end":2.0/60}) == "テキスト\n00:00:00.01 (00:00.01)", "1コマと同名")
		_check(Hint._time(3661.29,true) == "01:01:01.29" and Hint._time(3661.29,false) == "61:01.29", "1時間以上")
		if extent.y == 1080:
			for pair in [
				[{"kind":"text", "properties":{"text":""}}, "テキスト"],
				[{"kind":"text", "properties":{"text":"一行目\n二行目"}}, "テキスト : 一行目"],
				[{"kind":"text", "name":"あ".repeat(50)}, "テキスト : " + "あ".repeat(47) + "…"],
				[{"kind":"portrait", "source":"res://素材/門.png"}, "画像ファイル : 門.png"],
				[{"kind":"audio", "source":"res://素材/風.ogg"}, "音声ファイル : 風.ogg"],
				[{"kind":"composition", "shot":{"scene_name":"港"}}, "シーン : 港"],
				[{"kind":"composition", "shot_ref":{"event":"a","node":"b"}}, "シーン : 見つからない場面（a ／ b）"],
			]:
				var sample: Dictionary = pair[0].merged({"start":2.0,"end":3.0})
				_check(Hint.band(board, sample) == pair[1] + "\n00:00:02.00 (00:01.00)", pair[1])
		await _hover(line, row, path.replace(".png","-row-%d.png" % extent.y))
		await _hover(line, band, path.replace(".png","-band-%d.png" % extent.y))
		_check(board.shot == before and panel.target == 3, "作品と設定対象が不変")
		board.edit_shot(before.duplicate(true))
		_check(panel.correction_hint(1).begins_with("X: 0　Y: 0　音量: 100.0"), "別の場面")
		board.free()
	print("段と帯 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
