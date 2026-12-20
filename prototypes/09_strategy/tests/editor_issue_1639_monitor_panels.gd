# 実画面から色と環境情報を読み取る。
# 編集ログが作品に影響しないことを確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const HistogramChoice := preload("res://scripts/strategy/cutscene_choice.gd")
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
	if "--log-context-owner-only" in OS.get_cmdline_user_args():
		await _check_log_context_owner()
		print("ログメニュー 成功 %d 件、失敗 %d 件" % [passed, failed])
		quit(int(failed > 0))
		return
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
	await _check_log_restart_same_frame()
	root.gui_embed_subwindows = true
	await _choice_hist_scenario(Vector2i(1920, 1080))
	await _choice_hist_scenario(Vector2i(1366, 768))
	await _check_log_context_owner()
	print("情報パネル 成功 %d 件、失敗 %d 件" % [passed, failed])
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


# 停止と再開の間に処理フレームがなくても、前回のログだけを確定する。
func _check_log_restart_same_frame() -> void:
	for extent: Vector2i in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":90.0,"layer_order":"free","tracks":[]})
		var layout: Control = board._panel_layout
		var log_panel: Control = board._edit_log
		var player: Control = board._scene_player
		layout._set_open("histogram",false)
		layout._set_open("system",false)
		layout._set_open("player",true)
		for spanning in [false,true]:
			for visible_at_stop in [false,true]:
				if board._playing:
					board.pause()
				layout._set_open("log",true)
				log_panel._action(1)
				await _settle()
				var state := board.shot.duplicate(true)
				var history := board.get_edit_history().duplicate(true)
				var label := "%s フレーム待ち=%s ログ表示=%s" % [extent, spanning, visible_at_stop]
				if player.follow != visible_at_stop:
					player._action(10)
				log_panel.append_message("DOT6_LOG_A")
				board._play_stop()
				await _settle()
				log_panel.append_message("DOT6_LOG_B","warn")
				_check(board._playing and log_panel.output.text.count("DOT6_LOG_A")==1
					and not log_panel.output.text.contains("DOT6_LOG_B"),label+" 前回の再生中はBを保留")
				if not visible_at_stop:
					layout._set_open("log",false)
				var last_visible: String = log_panel.output.text
				if visible_at_stop:
					board._play_stop()
				else:
					board.pause()
				_check(not board._playing, label + " 既存の停止または一時停止")
				if not visible_at_stop:
					_check(log_panel.output.text == last_visible, label + " 閉じている間は本文を再描画しない")
				if spanning:
					await _settle()
				board._play_stop()
				log_panel.append_message("DOT6_LOG_C","error")
				if not visible_at_stop:
					layout._set_open("log",true)
				await _settle()
				var shown: String = log_panel.output.text
				var all_lines: String = log_panel.log_text()
				_check(board._playing and log_panel.is_visible_in_tree() and shown.count("DOT6_LOG_A")==1
					and not shown.contains("DOT6_LOG_C"),label+" 再開後のCは保留されたまま")
				_check(shown.count("DOT6_LOG_B")==1 and shown.find("DOT6_LOG_B") > shown.find("DOT6_LOG_A"),
					label+" 再開前のBは次の停止を待たず表示")
				_check(all_lines.count("DOT6_LOG_A")==1 and all_lines.count("DOT6_LOG_B")==1
					and all_lines.count("DOT6_LOG_C")==1,label+" コピー用の全文は3行とも保持")
				board.pause()
				await _settle()
				var final: String = log_panel.output.text
				_check(final.count("DOT6_LOG_A")==1 and final.count("DOT6_LOG_B")==1 and final.count("DOT6_LOG_C")==1
					and final.find("DOT6_LOG_A")<final.find("DOT6_LOG_B") and final.find("DOT6_LOG_B")<final.find("DOT6_LOG_C"),
					label+" 終了で重複なく順番どおり表示")
				var editor_at: float = board.time
				player.seek_frame(12.0)
				_check(player.is_visible_in_tree() and player.follow == visible_at_stop
					and is_equal_approx(player.surface.seconds, 12.0)
					and is_equal_approx(board.time, 12.0 if visible_at_stop else editor_at), label + " 連動／独立のシーン再生操作を維持")
				_check(board.shot==state and board.get_edit_history()==history and not log_panel.is_processing(),
					label+" 作品・編集履歴は不変")
		board.free()
		await process_frame


# 選択待ち／決定補間の画素だけを既存の情報パネル試験に追加する。
func _choice_hist_expect(ok: bool, desc: String, actual := "") -> bool:
	_check(ok, desc + (" " + actual if not actual.is_empty() else ""))
	return ok


func _choice_hist_sample() -> void:
	await create_timer(0.31).timeout
	await _settle()


# editor_cutscene_choice_play の2.5秒待機、決定後1000ms、4秒の目印を再利用。
func _choice_hist_test_shot() -> Dictionary:
	var entry := HistogramChoice.default_item(0, 1, "north", "A")
	entry.goto = "branch"
	entry.plate = {"width":360.0, "height":170.0, "radius":0.0, "color":"#ffffffff"}
	var colors := {"normal":"#ff0000ff", "hover":"#00ff00ff", "selected":"#0000ffff"}
	for mode: String in ["normal", "hover", "selected"]:
		var look: Dictionary = entry.looks[mode]
		look.x = 960.0
		look.y = 540.0
		look.rotation = 0.0
		look.scale = 1.0
		look.opacity = 1.0
		look.color = colors[mode]
		look.easing = "linear"
		look.duration = 1.0 if mode == "selected" else 0.0
	return {"duration":6.0, "layer_order":"free",
		"tracks":[{"id":"choice-probe", "kind":"choice", "layer":1,
			"start":2.0,"end":2.5,"properties":{"preview_pick":0,"default_index":0,"preview_wait":0.5},
			"keys":{},"items":[entry]}],
		"markers":[{"name":"branch","time":4.0,"kind":"label"}]}

func _choice_hist_probe(owner: Control, stage: Vector2) -> Color:
	var view := owner.get_viewport()
	var viewport_size := view.get_visible_rect().size
	var img := view.get_texture().get_image()
	if img == null or img.is_empty() or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Color.TRANSPARENT
	var local_to_surface: Transform2D = owner.get_global_transform_with_canvas() * owner._stage_view()
	var p := Vector2i((local_to_surface * stage) * Vector2(img.get_size()) / viewport_size)
	if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
		return Color.TRANSPARENT
	return img.get_pixelv(p)

func _choice_hist_same_rgb(a: Color,b: Color) -> bool:
	return a.a > 0.99 and maxi(absi(a.r8 - b.r8), maxi(absi(a.g8 - b.g8),absi(a.b8 - b.b8))) <= 2

func _choice_hist_total_channels(graph: Control) -> bool:
	if graph.channels.size() != 4:
		return false
	for bins: PackedInt32Array in graph.channels:
		if bins.size() != 256:
			return false
		var total := 0
		for count: int in bins:
			total += count
		if total != 14400:
			return false
	return true

func _choice_hist_assert_graph(board: Board, graph: Control, desc: String, expected: Color, target := false) -> void:
	await _choice_hist_sample()
	if not _choice_hist_expect(graph.is_visible_in_tree() and graph._surface != null, desc + " 表示と描画面"):
		return
	var sample_at := Vector2(1060, 540)
	var source: Color = _choice_hist_probe(board._canvas, sample_at)
	var observed := _choice_hist_probe(graph._surface, sample_at)
	if not _choice_hist_expect(_choice_hist_same_rgb(source, expected), desc + " 編集下見の画素", source.to_html()):
		return
	_choice_hist_expect(_choice_hist_total_channels(graph), desc + " 4段各14,400画素")
	var in_bins := false
	if graph.channels.size() == 4 and _choice_hist_same_rgb(observed, expected):
		in_bins = graph.channels[1][observed.r8] > 0 and graph.channels[2][observed.g8] > 0 and graph.channels[3][observed.b8] > 0
	_choice_hist_expect(_choice_hist_same_rgb(observed, source) and in_bins, ("選択状態 " if target else "対照 ") + desc,
		"preview=" + source.to_html() + " histogram=" + observed.to_html())

func _choice_hist_scenario(bounds: Vector2i) -> void:
	root.size = bounds
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(_choice_hist_test_shot())
	board._set_playing(false)
	board._panel_layout._set_open("histogram", true)
	board._object_guide_mode.button_pressed = false
	await _settle()
	var graph: Control = board._panel_layout._panels.histogram
	var state := [board.shot.duplicate(true),board.get_edit_history().duplicate(true),board.selected,board.is_edit_dirty()]
	board.seek(2.10)
	board._canvas.set_process(false)
	await _choice_hist_assert_graph(board,graph,"通常 " + str(bounds),Color.RED)

	board.seek(0.0)
	board._process(2.60)
	board._canvas.set_process(false)
	if _choice_hist_expect(board._preview_clock.waiting and board._preview_hold.is_empty(), "編集下見が選択待機"):
		var held_at: float = board.time
		await _choice_hist_assert_graph(board,graph,"カーソル " + str(bounds),Color(0,1,0),true)
		board._process(0.51)
		board._canvas.set_process(false)
		var frame: Dictionary = board._canvas.choice_frame("choice-probe")
		if _choice_hist_expect(board._preview_clock.waiting and not board._preview_hold.is_empty()
				and is_equal_approx(board.time, held_at) and not frame.is_empty(), "同じ時刻で決定補間に切り替え"):
			board._canvas.advance_choice(0.5)
			var expected := Color(String(board._canvas.choice_look(frame.track,0).color))
			if _choice_hist_expect(expected.g8 >= 125 and expected.g8 <= 130 and expected.b8 >= 125 and expected.b8 <= 130,
					"決定補間の中央", expected.to_html()):
				await _choice_hist_assert_graph(board, graph, "決定補間 " + str(bounds), expected, true)
				if graph._surface != null:
					var primary: Dictionary = board._canvas.choice_look(frame.track, 0)
					var sampled: Dictionary = graph._surface.choice_look(frame.track, 0)
					_choice_hist_expect(graph._surface._choice_motion == null and sampled == primary
						and not is_same(sampled, primary), "動きを共有せず同じ途中値をコピー")
				_choice_hist_expect(is_equal_approx(board.time,held_at) and Color(String(board._canvas.choice_look(frame.track,0).color)) == expected,
					"採取で下見時刻／途中色を二重に進めない")
		board._process(1.1)
		board._canvas.set_process(false)
		await _choice_hist_sample()
		_choice_hist_expect(not board._preview_clock.waiting and is_equal_approx(board.time,4.0)
			and board._canvas._choice_state.is_empty() and _choice_hist_total_channels(graph), "待機解除と目印移動で初期化")
	board.seek(2.10)
	board._canvas.set_process(false)
	await _choice_hist_assert_graph(board,graph,"解除後の通常 " + str(bounds),Color.RED)
	if bounds.x == 1920:
		await _choice_hist_independent_player(board, graph)
	_choice_hist_expect([board.shot,board.get_edit_history(),board.selected,board.is_edit_dirty()] == state,
		"作品、選択、状態、履歴が不変")
	board.queue_free()
	await _settle()


# 編集下見の選択待ちと異なる時刻で、もう片方の下見を表示しておく。
func _choice_hist_independent_player(board: Board, graph: Control) -> void:
	var layout: Variant = board._panel_layout
	layout._set_open("player", true)
	await _settle()
	layout._detach("player")
	await _settle()
	var player: Variant = board._scene_player
	if not _choice_hist_expect(player.is_visible_in_tree() and player.get_window() != root,
			"非連動のシーン再生を別窓に表示"):
		return
	player.follow = false
	var edit_before := board.time
	player.scrub.value = 2.20
	var edit_unchanged := is_equal_approx(board.time, edit_before)
	await _settle()
	var player_window: Window = player.get_window()
	var address := Vector2(1060, 540)
	if not _choice_hist_expect(is_equal_approx(player.scrub.value, 2.20)
			and is_equal_approx(player.surface.seconds, 2.20)
			and edit_unchanged and is_equal_approx(board.time, edit_before)
			and _choice_hist_same_rgb(_choice_hist_probe(player.surface, address), Color.RED),
			"別窓の2.20秒は通常色で、シークは編集時刻を動かさない"):
		return
	var shown := String(player.clock.text)
	var current_state := [board.shot.duplicate(true), board.get_edit_history().duplicate(true), board.selected, board.is_edit_dirty()]
	board.seek(0.0)
	board._process(2.60)
	board._canvas.set_process(false)
	if _choice_hist_expect(board._preview_clock.waiting and is_equal_approx(board.time, 2.50),
			"編集下見だけが2.50秒で待機"):
		await _choice_hist_assert_graph(board, graph, "編集2.50秒を集計、別再生は2.20秒", Color(0, 1, 0), true)
		_choice_hist_expect(is_equal_approx(player.scrub.value, 2.20)
			and is_equal_approx(player.surface.seconds, 2.20) and player.clock.text == shown
			and player.get_window() == player_window and is_equal_approx(board.time, 2.50)
			and _choice_hist_same_rgb(_choice_hist_probe(player.surface, address), Color.RED),
			"別の下見の時刻・窓・画素を変えない")
	_choice_hist_expect([board.shot, board.get_edit_history(), board.selected, board.is_edit_dirty()] == current_state,
		"別の下見と集計の操作で作品・選択・履歴を変えない")
	layout._integrate("player")
	layout._set_open("player", false)
	await _settle()


# These cases use a real layout and menu; only the final selection signal is synthesized.
func _log_popup_for(layout: Control, messages: Control) -> PopupMenu:
	var owner: Node = layout if messages.get_window() == root else messages.get_window()
	for node: Node in owner.get_children():
		if node is PopupMenu and node.visible and node.item_count >= 2 and node.get_item_text(1) == "ログをクリア":
			return node
	return null


func _log_context_button(layout: Control, messages: Control) -> PopupMenu:
	var host := messages.get_window()
	if host != root and DisplayServer.get_name() == "headless":
		# No derived desktop coordinate is claimed for the isolated headless Window.
		messages.open_context()
	else:
		var point := messages.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		host.push_input(motion, true)
		await process_frame
		for held: bool in [true, false]:
			var button := InputEventMouseButton.new()
			button.button_index = MOUSE_BUTTON_RIGHT
			button.button_mask = MOUSE_BUTTON_MASK_RIGHT if held else 0
			button.pressed = held
			button.position = point
			button.global_position = point
			host.push_input(button, true)
	await process_frame
	return _log_popup_for(layout, messages)


func _check_log_context_owner() -> void:
	var old_embed := root.gui_embed_subwindows
	var old_size := root.size
	var old_scale := root.content_scale_size
	root.gui_embed_subwindows = true
	# 処置前にそれぞれ実メニューを出し、同じハンドラの通る／通らないを両方採点。
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await process_frame
		for move: String in ["close", "detach", "close_detached", "integrate"]:
			var board := Board.new()
			root.add_child(board)
			board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
			var layout: Control = board._panel_layout
			var messages: Control = layout._panels.log
			var info: Control = layout._panels.system
			layout._set_open("log", true)
			layout._set_open("system", true)
			if move in ["close_detached", "integrate"]:
				layout._detach("log")
			for i in 4:
				await process_frame
			var label := "%d %s" % [extent.x,move]
			_check(messages.is_visible_in_tree() and info.is_visible_in_tree()
				and (messages.get_window() != root) == (move in ["close_detached", "integrate"]), label + " 元枠と別枠")
			var shot := board.shot.duplicate(true)
			var pos: int = board.get_edit_history().position
			messages.append_message("DOT6_CONTEXT_%s" % move)
			var original: String = messages.log_text()
			var popup := await _log_context_button(layout,messages)
			_check(is_instance_valid(popup) and popup.visible and not popup.is_item_disabled(1), label + " 開いたメニューの実クリア入口")
			if not is_instance_valid(popup):
				board.free()
				await process_frame
				continue
			match move:
				"close","close_detached":
					layout._set_open("log",false)
				"detach":
					layout._detach("log")
				"integrate":
					layout._integrate("log")
			_check(not popup.visible,label + " 元所属を離れた実メニューを即非表示")
			# hideでqueue_freeされた直後にも、古いシグナルは操作を実行しない。
			popup.id_pressed.emit(1)
			_check(messages.log_text() == original,label + " 送り遅れた元クリアを拒否")
			if popup.visible:
				popup.hide()
			if move in ["close","close_detached"]:
				layout._set_open("log",true)
			for i in 4:
				await process_frame
			var live := await _log_context_button(layout,messages)
			_check(is_instance_valid(live) and live.visible,label + " 現在の所属で開き直せる")
			if is_instance_valid(live):
				if messages.log_text().is_empty():
					# RED後も、今のメニューの肯定対照を独立に測る。
					live.hide()
					await process_frame
					messages.append_message("DOT6_FRESH_%s" % move)
					live = await _log_context_button(layout,messages)
				if is_instance_valid(live):
					live.id_pressed.emit(1)
					_check(messages.log_text().is_empty(),label + " 元枠が現役のクリアは維持")
					live.hide()
			var system_parent := info.get_window()
			info.open_context()
			await process_frame
			var other: PopupMenu
			for node: Node in layout.get_children():
				if node is PopupMenu and node.visible and node.item_count > 0 and node.get_item_text(0) != "ログをコピー":
					other = node
			_check(is_instance_valid(other) and info.get_window() == system_parent and info.is_visible_in_tree(),label + " システム情報の配置メニューは従来どおり")
			if is_instance_valid(other):
				other.hide()
			_check(board.shot == shot and board.get_edit_history().position == pos,label + " 作品・Undo位置は無変更")
			board.free()
			await process_frame
	root.size = old_size
	root.content_scale_size = old_scale
	root.gui_embed_subwindows = old_embed
