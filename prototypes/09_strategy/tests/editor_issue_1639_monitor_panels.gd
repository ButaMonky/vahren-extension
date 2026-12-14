# 実画面から色と環境情報を読み取る。
# 編集ログが作品に影響しないことを確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


# 表示メニューからの開閉と一覧の行を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	var layout := board._panel_layout
	var panels: Dictionary = layout._panels
	var menu := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	_check(panels.size() == 18 and layout.VIEW_ORDER.size() == 14, "14種類と素材4枠の配置")
	for id: String in panels:
		_check(layout._area_of(id) >= 0 and layout.VIEW_IDS.has(id) and layout.TITLES.has(id), "表示と配置 " + id)
	for i in menu.item_count:
		if menu.get_item_text(i) in ["ヒストグラム", "ログ表示", "システム情報"]:
			menu.id_pressed.emit(menu.get_item_id(i))
	await _settle()
	var graph: Control = panels.histogram
	var messages: Control = panels.log
	var info: Control = panels.system
	for item: Control in [graph, messages, info]:
		_check(item.is_visible_in_tree() and item.get_global_rect().end.x <= root.size.x, "画面内 " + str(item.name))
	_check(info.output.text.contains("[CPU]") and info.output.text.contains("[GPU]"), "環境を表示")
	board.add_short_text()
	await _settle()
	_check(not messages.lines.is_empty() and messages.output.text.contains(board.get_edit_history().labels.back()), "実際の操作を記録")
	var original := board.shot.duplicate(true)
	var count: int = board.get_edit_history().position
	messages._action(1)
	_check(messages.output.text.is_empty() and board.shot == original and board.get_edit_history().position == count, "台本を変えずログだけクリア")
	board.add_short_text()
	await create_timer(0.35).timeout
	await _settle()
	_check(graph.channels.size() == 4, "下見を集計")
	for bins: PackedInt32Array in graph.channels:
		var sum := 0
		for frequency in bins:
			sum += frequency
		_check(sum == 14400 and bins.count(0) < 255, "実画面の分布")
	var before: Array = graph.channels.duplicate(true)
	board._object_guide_mode.button_pressed = false
	await create_timer(0.4).timeout
	await _settle()
	_check(before == graph.channels, "選択ガイドの影響を受けない")
	layout._set_open("system", false)
	await _settle()
	_check(not info.is_processing(), "環境の更新停止")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	_check_histogram_guides(graph)
	layout._detach("histogram")
	await create_timer(0.35).timeout
	await _settle()
	_check(graph.get_window() != root and graph.channels.size() == 4, "別窓にも集計を表示")
	layout._set_open("preview", false)
	await create_timer(0.35).timeout
	await _settle()
	_check(graph.channels.is_empty(), "非表示の下見を集計しない")
	layout._integrate("histogram")
	layout._set_open("histogram", false)
	_check(not graph.is_processing(), "描画の更新停止")
	board.free()
	await _check_log_reopen()
	print("情報パネル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 線は描画環境により境界の左右（上下）1pxのどちらかに載る。
func _line_matches(image: Image, point: Vector2i, step: Vector2i, expected: String) -> bool:
	for offset: int in [-1, 0, 1]:
		var pixel: Vector2i = point + step * offset
		if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel) and image.get_pixelv(pixel).to_html(false) == expected:
			return true
	return false


# 4段とも実画面で左・中央・右の補助線、地色、横枠を独立に照合する。
func _check_histogram_guides(graph: Control) -> void:
	var image := root.get_texture().get_image()
	var area: Rect2 = graph.plot.get_global_rect()
	print("ヒストグラム描画範囲 ", area)
	var step_y := area.size.y / 4.0
	var background_x := roundi(area.position.x + area.size.x / 8.0)
	for row in 4:
		var y := roundi(area.position.y + (row + 0.5) * step_y)
		for quarter: int in [1, 2, 3]:
			var x := roundi(area.position.x + (area.size.x - 1.0) * quarter / 4.0)
			var expected := "505050" if quarter == 2 else "404040"
			_check(_line_matches(image, Vector2i(x, y), Vector2i.RIGHT, expected),
				"段%d 補助線%d #%s" % [row + 1, quarter, expected])
		var edge := roundi(area.position.y + (row + 1) * step_y)
		_check(_line_matches(image, Vector2i(background_x, edge), Vector2i.DOWN, "909090"),
			"段%d 枠 #909090" % [row + 1])
		_check(image.get_pixel(background_x, y).to_html(false) == "303030", "段%d 地色" % [row + 1])



# ログの表示内容を数え、保持している行数とは区別する。
func _check_log_output(messages: Control, expected: Array[String], absent: Array[String], label: String) -> void:
	var output_text: String = messages.output.text
	var last := -1
	for tag in expected:
		var at := output_text.find(tag)
		_check(output_text.count(tag) == 1 and at > last, label + " " + tag)
		last = at
	for tag in absent:
		_check(not output_text.contains(tag), label + " " + tag)


# 再表示時は停止前の行だけを出し、ログ以外の作品・履歴は触らない。
func _check_log_reopen() -> void:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		for mode in range(5):
			var board := Board.new()
			root.add_child(board)
			board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			board.edit_shot({"duration": 90.0, "layer_order": "free", "tracks": []})
			var layout: Control = board._panel_layout
			var messages: Control = board._edit_log
			layout._set_open("histogram", false)
			layout._set_open("system", false)
			layout._set_open("log", mode in [0, 3])
			messages._action(1)
			await _settle()
			var before := board.shot.duplicate(true)
			var history: Dictionary = board.get_edit_history().duplicate(true)
			var a := "XQ_1639_A"
			var b := "XQ_1639_B"
			var c := "XQ_1639_C"
			var d := "XQ_1639_D"
			var expired := "XQ_1639_EXPIRED"
			var note := "%s / %d" % [extent, mode]
			if mode == 4:
				var settings: Dictionary = messages.get_log_settings().duplicate(true)
				settings.MaxViewLine = 3
				messages.apply_log_settings(settings)
				messages.append_message(expired)
			messages.append_message(a)
			await _settle()
			_check(messages.output.text.count(a) == (1 if mode in [0, 3] else 0), "再生前表示 " + note)
			board._play_stop()
			await _settle()
			_check(board._playing, "再生を開始 " + note)
			messages.append_message(b, "warn")
			messages.append_message(c, "error")
			await _settle()
			_check_log_output(messages, [], [b, c], "再表示前 " + note)
			_check(messages.log_text().count(b) == 1 and messages.log_text().count(c) == 1,
				"コピー用の全記録には残る " + note)
			if mode in [0, 3]:
				layout._set_open("log", false)
				await _settle()
			var approved: Array[String] = [a]
			var queued: Array[String] = [b, c]
			var removed: Array[String] = []
			if mode == 2:
				board.pause()
				await _settle()
				_check(not messages.is_visible_in_tree() and not messages.is_processing(),
					"閉じたまま停止後は待機を終える " + note)
				board._play_stop()
				await _settle()
				messages.append_message(d)
				approved = [a, b, c]
				queued = [d]
			elif mode == 3:
				messages._action(1)
				_check(messages.output.text.is_empty() and messages.log_text().is_empty(), "消去が即時 " + note)
				messages.append_message(d)
				approved = []
				queued = [d]
				removed = [a, b, c]
			elif mode == 4:
				removed = [expired]
				_check(messages.lines.size() == 3 and not messages.log_text().contains(expired),
					"上限で古い行だけ消える " + note)
			layout._set_open("log", true)
			await _settle()
			_check(board._playing and messages.is_visible_in_tree(), "再生中に表示を再開 " + note)
			_check_log_output(messages, approved, queued + removed, "再表示で再生中の行を出さない " + note)
			# 上限で表示できる古い行がゼロになっても、新行だけを止めたままにする。
			if mode == 4:
				messages.append_message(d)
				layout._set_open("log", false)
				await _settle()
				layout._set_open("log", true)
				await _settle()
				removed.append(a)
				approved = []
				queued = [b, c, d]
				_check_log_output(messages, [], queued + removed, "上限が全て保留中 " + note)
			board.pause()
			await _settle()
			_check_log_output(messages, approved + queued, removed, "停止後1回だけ表示 " + note)
			var final: String = messages.output.text
			await _settle()
			_check(messages.output.text == final and not messages.is_processing(), "停止後に重複・再描画なし " + note)
			_check(board.shot == before and board.get_edit_history() == history, "作品と取り消し履歴を維持 " + note)
			board.free()
