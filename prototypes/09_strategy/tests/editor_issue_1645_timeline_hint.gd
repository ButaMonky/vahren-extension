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
		# レイヤー設定の値は作品に入る。案内を見るだけでは作品を変えないことを、ここから確かめる。
		before = board.shot.duplicate(true)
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
		# レイヤー設定の無い別の場面では、前の場面の値を引き継がない。
		var other: Dictionary = before.duplicate(true)
		other.erase("layer_settings")
		board.edit_shot(other)
		_check(panel.correction_hint(1).begins_with("X: 0　Y: 0　音量: 100.0"), "別の場面")
		await _particle_hover(board, path.replace(".png", "-particle-%d.png" % extent.y))
		board.free()
	print("段と帯 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 実際の追加メニューから作る。帯に出る既定名と、作者が付けた同じ文字列を区別する。
func _particle_hover(board: Control, path: String) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	await _settle()
	board._open_add_menu(2, 0.5)
	await _settle()
	var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	var media := _sub(menu, "メディアオブジェクトを追加")
	_choose(_sub(media, "パーティクル"), "パーティクル出力")
	menu.hide()
	await _settle()
	_check(board.shot.tracks.size() == 1, "パーティクル出力の追加")
	if board.shot.tracks.size() != 1:
		return
	var track: Dictionary = board.shot.tracks[0]
	var line: Control = board._timeline
	var point := Vector2(line.pixel(1.25), line.HEADER + line.row_height * 1.5)
	var before: Dictionary = board.shot.duplicate(true)
	_check(track.kind == "particle" and not track.has("name") and board._band_caption(track) == "粒子", "帯の自動名はそのまま")
	_check(line._get_tooltip(point).begins_with("パーティクル出力\n00:00:00.50 (00:03.00)\n"), "粒子の自動名は重ねない")
	await _hover(line, point, path)
	_check(board.shot == before, "パーティクルのホバーでは作品を変更しない")
	for pair in [
		[{"name": "粒子"}, "パーティクル出力 : 粒子"],
		[{"title": "粒子"}, "パーティクル出力 : 粒子"],
		[{"name": "", "title": "煙"}, "パーティクル出力 : 煙"],
		[{"name": "火花", "title": "煙"}, "パーティクル出力 : 火花"],
		[{"title": "パーティクル出力"}, "パーティクル出力"],
	]:
		_check(Hint.band(board, track.merged(pair[0], true)).get_slice("\n", 0) == pair[1], pair[1])
	board._apply_object_name("パーティクル出力", board.shot, track)
	board.seek(2.0)
	board._split_current_track()
	await _settle()
	_check(board.shot.tracks.size() == 2, "改名したパーティクルを分割")
	_check(line._get_tooltip(point).begins_with("パーティクル出力\n00:00:00.50 (00:01.50)\n"), "同名の左片")
	point.x = line.pixel(2.75)
	_check(line._get_tooltip(point).begins_with("パーティクル出力\n00:00:02.00 (00:01.50)\n"), "同名の右片")
	_check(board.undo_edit() and board.undo_edit() and board.shot == before, "分割と改名だけを取り消す")
