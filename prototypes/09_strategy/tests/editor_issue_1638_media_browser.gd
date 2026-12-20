extends "res://tests/editor_issue_1638_explorer_player.gd"


func _click(panel: Control, button: Button) -> void:
	var win := panel.get_window()
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	win.push_input(motion,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		win.push_input(click,true)
	await _settle()


# ホバー文だけを照合し、ボタンの読み上げ名と移動先の表示は維持する。
func _check_navigation_hints(panel: Control, phase: String) -> void:
	var buttons: Array[Button] = [panel.back,panel.forward,panel.up,panel.back.get_parent().get_child(4) as Button]
	var names: Array[String] = ["戻る","進む","上へ","ブックマーク"]
	var hints: Array[String] = ["前に戻る","次に移動","親のフォルダに移動","ブックマークを表示"]
	for index in buttons.size():
		var button := buttons[index]
		_check(button != null and button.tooltip_text == hints[index] and button.get_tooltip(Vector2.ONE) == hints[index], "%s %sのツールチップ" % [phase,names[index]])
		_check(button != null and button.accessibility_name == names[index], "%s %sの読み上げ名" % [phase,names[index]])
	_check(panel.path.tooltip_text == panel.history[panel.cursor] and panel.path.get_tooltip(Vector2.ONE) == panel.history[panel.cursor], phase + " パス欄は表示先のまま")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	if "--missing-history-only" in OS.get_cmdline_user_args():
		root.gui_embed_subwindows = true
		await _history_gap_cases()
		print("素材履歴 成功 %d 件、失敗 %d 件" % [passed,failed])
		quit(int(failed > 0))
		return
	if "--case-history-only" in OS.get_cmdline_user_args():
		root.gui_embed_subwindows = true
		root.size = Vector2i(1920, 1080)
		root.content_scale_size = root.size
		await _case_history()
		print("素材履歴 成功 ", passed, " 失敗 ", failed)
		quit(int(failed > 0))
		return

	var base := ProjectSettings.globalize_path("user://素材-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	var folder := base.path_join("一覧")
	for sub in ["Feedback","Lenovo","カメラ ロール","スクリーンショット"]:
		DirAccess.make_dir_recursive_absolute(folder.path_join(sub))
	var picture := Image.create(60,40,false,Image.FORMAT_RGBA8)
	picture.fill(Color.CORAL)
	_check(picture.save_png(folder.path_join("夕暮れ.png"))==OK,"素材")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
		var layout := board._panel_layout
		for i in 4:
			var id := "media%d" % (i+1)
			layout._set_open(id,true)
			var panel: Control = layout._panels[id]
			panel.navigate(folder)
			await _settle()
			if i==0:
				var split := layout.find_child("StoryColumnSplit",true,false) as SplitContainer
				split.split_offset += 179-int(panel.size.x)
				await _settle()
				print(panel.size,panel.back.size,panel.path.size,panel.files.position,panel.files.get_item_rect(0),panel.files.get_item_rect(1))
				var path := OS.get_environment("VAHREN_BAND_CAPTURE")
				if extent.x==1920 and not path.is_empty():
					root.get_texture().get_image().get_region(Rect2i(panel.global_position,Vector2(179,295))).save_png(path)
			_check(panel.back.size==Vector2(28,28) and panel.path.position.x==84,"操作列")
			_check(panel.forward.disabled,"最新位置では進めない")
			_check_navigation_hints(panel,id + " 進むが無効")
			_check(panel.files.get_item_text(0)=="Feedback" and panel.files.get_item_text(4)=="夕暮れ.png","表示名")
			_check(panel.files.get_item_icon(0)!=panel.files.get_item_icon(4),"フォルダと画像")
			var pitch: float = panel.files.get_item_rect(1).position.y-panel.files.get_item_rect(0).position.y
			_check(pitch==43,"行の間隔 "+str(pitch))
			panel.files.grab_focus()
			var key := InputEventKey.new()
			key.keycode = KEY_L
			key.unicode = 108
			key.pressed = true
			root.push_input(key,true)
			key = key.duplicate()
			key.pressed = false
			root.push_input(key,true)
			await _settle()
			_check(panel.files.is_selected(1),"先頭文字でLenovoを選択")
			panel.navigate("Feedback")
			await _settle()
			await _click(panel,panel.back)
			_check(panel.files.item_count==5,"戻る")
			_check(not panel.forward.disabled,"履歴移動後は進める")
			_check_navigation_hints(panel,id + " 進むが有効")
			await _click(panel,panel.forward)
			_check(panel.files.item_count==0,"進む")
			await _click(panel,panel.up)
			_check(panel.files.item_count==5,"上へ")
			var subfolder := str(i+1)
			var own := base.path_join("取込").path_join(subfolder)
			DirAccess.make_dir_recursive_absolute(own)
			picture.save_png(own.path_join("素材"+subfolder+".png"))
			panel.navigate(own)
			await _settle()
			var start: Vector2 = panel.files.global_position + Vector2(50,24)
			var end: Vector2 = board._timeline.global_position + Vector2(277,61)
			await _drag(start,end)
			_check(board.shot.tracks.size()==i+1,"枠%dからPNGを配置" % (i+1))
			await _click(panel,panel.back)
			if i==3:
				layout._detach(id)
				await _settle()
				await _click(panel,panel.back)
				_check(panel.get_window()!=root and panel.files.item_count==0,"分離した枠で戻る")
				layout._integrate(id)
				await _settle()
			_check(layout._panels.media1.files.item_count==5,"履歴は枠別")
		board.free()
	await _case_history()
	await _history_gap_cases()
	print("素材参照 成功 %d 件、失敗 %d 件" % [passed,failed])
	quit(int(failed>0))


# 画素を読まない履歴試験なので、ヘッドレスでも入力が届くまで待つ。
func _case_settle() -> void:
	for i in 4:
		await process_frame


# 本物のパス欄に値を入れ、Enterの確定から移動を通す。
func _submit_address(panel: Control, address: String) -> void:
	panel.path.grab_focus()
	panel.path.edit()
	panel.path.text = address
	await process_frame
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.physical_keycode = KEY_ENTER
		key.pressed = down
		panel.get_window().push_input(key, true)
	await _case_settle()


# 同じ実フォルダの別表記で、戻った先より後ろの履歴を消さない。
func _case_history() -> void:
	var folder := "user://素材履歴-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var middle := folder.path_join("CamelStage")
	var alias := folder.path_join("CAMELSTAGE")
	var tail := folder.path_join("Tail")
	var other := folder.path_join("Next")
	var ready := true
	for entry: String in [middle, tail, other]:
		var picture := Image.create(7, 4, false, Image.FORMAT_RGBA8)
		picture.fill(Color.CORAL)
		ready = DirAccess.make_dir_recursive_absolute(entry) == OK and picture.save_png(entry.path_join("fixture.png")) == OK and ready
	_check(ready, "同一内容を持つ試験用素材フォルダだけを用意")
	if not ready:
		return
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
	board._panel_layout._set_open("media1", true)
	board._panel_layout._set_open("media3", true)
	await _case_settle()
	var reference_panel: Control = board._panel_layout._panels.media1
	reference_panel.navigate(tail)
	reference_panel.files.select(0)
	var reference_history: Array[String] = reference_panel.history.duplicate()
	var reference_cursor: int = reference_panel.cursor
	var reference_path: String = reference_panel.files.get_item_metadata(0).path
	var panel: Control = board._panel_layout._panels.media3
	await _submit_address(panel, middle)
	var visit: String = panel.history[panel.cursor]
	var media_path: String = panel.files.get_item_metadata(0).path if panel.files.item_count == 1 else ""
	await _submit_address(panel, tail)
	var forward_dir: String = panel.history[panel.cursor]
	panel.back.pressed.emit()
	await _case_settle()
	var before: Array[String] = panel.history.duplicate()
	var cursor: int = panel.cursor
	var ready_history: bool = panel.path.text == middle and not media_path.is_empty() and not panel.forward.disabled
	_check(ready_history, "パス欄のEnterで移動し、戻る先と進む先を用意")
	if not ready_history:
		board.free()
		return
	var case_alias := OS.get_name() == "Windows" and DirAccess.dir_exists_absolute(alias)
	if not case_alias:
		print("同一フォルダへ開ける大小文字違いはこの環境では未確認。")
		_check(OS.get_name() != "Windows" or not "--case-history-only" in OS.get_cmdline_user_args(),
			"Windows専用の実パス試験には大小文字の別表記で開ける実フォルダが必要")
	else:
		await _submit_address(panel, alias)
		_check(panel.history == before and panel.cursor == cursor and not panel.forward.disabled,
			"同じフォルダの大小文字違いで進む履歴を消さない")
		_check(panel.path.text == middle and panel.history[panel.cursor] == visit and panel.files.item_count == 1
			and panel.files.get_item_metadata(0).path == media_path, "表示と素材参照の元の表記を保つ")
		if not panel.forward.disabled:
			panel.forward.pressed.emit()
			await _case_settle()
			_check(panel.history[panel.cursor] == forward_dir, "進むで元の行き先に戻れる")
			panel.back.pressed.emit()
			await _case_settle()
	await _submit_address(panel, other)
	_check(panel.path.text == other and panel.forward.disabled and not panel.history.has(forward_dir),
		"同一内容の本当に別のフォルダへ移動した場合だけ履歴を分岐")
	_check(reference_panel.history == reference_history and reference_panel.cursor == reference_cursor
		and reference_panel.files.is_selected(0) and reference_panel.files.get_item_metadata(0).path == reference_path,
		"他の素材枠の選択と履歴を保つ")
	_check(board.shot.tracks.is_empty() and board.get_edit_history().position == 0 and not board.is_edit_dirty(),
		"フォルダの履歴と編集中の作品を分離")
	board.free()


func _history_gap_click(control: Control, point: Vector2) -> void:
	var window := control.get_window()
	# ヘッドレスの実OS別窓には座標を届けられない。ボタンの実結線だけを別対照。
	if window != root and DisplayServer.get_name() == "headless":
		(control as Button).pressed.emit()
		await _case_settle()
		return
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	window.push_input(motion, true)
	for held: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		click.pressed = held
		window.push_input(click, true)
		await process_frame


func _history_gap_visible(panel: Control, expected: bool) -> bool:
	var notice := panel.files.get_node_or_null("HistoryUnavailable") as Control
	if not expected:
		return notice == null or not notice.is_visible_in_tree()
	if notice == null or not notice.is_visible_in_tree() or notice.get_window() != panel.get_window() \
			or notice.mouse_filter != Control.MOUSE_FILTER_IGNORE or notice.focus_mode != Control.FOCUS_NONE:
		return false
	var message := notice.get_node_or_null("HistoryMessage") as Label
	return message != null and message.text == "履歴先を開けません" and message.mouse_filter == Control.MOUSE_FILTER_IGNORE


func _history_gap_cases() -> void:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		for detached: bool in [false, true]:
			await _history_gap_case(extent.x, detached)


func _history_gap_case(width: int, detached: bool) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
	var layout := board._panel_layout
	layout._set_open("media1", true)
	layout._set_open("media3", true)
	if detached:
		layout._detach("media3")
	await _case_settle()
	var panel: Control = layout._panels.media3
	var peer: Control = layout._panels.media1
	var label := "%d %s" % [width,"分離" if detached else "統合"]
	if detached and DisplayServer.get_name() == "headless":
		print(label + "：別窓の押下信号のみ。OS座標は採点外。")
	_check((panel.get_window() != root) == detached and peer.get_window() == root, label + " 入力先の窓")
	var base := ProjectSettings.globalize_path("user://履歴欠落-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var dirs: Array[String] = []
	var prepared := true
	for part in ["A","B","C","D"]:
		var directory := base.path_join(part)
		dirs.append(directory)
		prepared = DirAccess.make_dir_recursive_absolute(directory) == OK and prepared
		var file := FileAccess.open(directory.path_join(part + ".txt"), FileAccess.WRITE)
		if file == null:
			prepared = false
		else:
			file.store_string(part)
			file.close()
	_check(prepared, label + " 私有フォルダー")
	if not prepared:
		board.free()
		return
	var moved := base.path_join("B-退避")
	peer.navigate(dirs[3])
	for i in 3:
		panel.navigate(dirs[i])
	await _case_settle()
	var hist: Array[String] = panel.history.duplicate()
	var peer_hist: Array[String] = peer.history.duplicate()
	var shot: Dictionary = board.shot.duplicate(true)
	var edit_pos: int = board.get_edit_history().position
	var calls := [0, 0, 0]
	panel.back.pressed.connect(func(): calls[0] += 1)
	panel.forward.pressed.connect(func(): calls[1] += 1)
	panel.folder_changed.connect(func(): calls[2] += 1)
	_check(panel.history[panel.cursor] == dirs[2] and not panel.back.disabled and _history_gap_visible(panel,false), label + " C表示・案内なし")

	var renamed := DirAccess.rename_absolute(dirs[1], moved) == OK
	_check(renamed, label + " Bだけ退避")
	if not renamed:
		board.free()
		return
	var before: int = panel.cursor
	var address: String = panel.path.text
	await _history_gap_click(panel.back, panel.back.get_global_rect().get_center())
	_check(calls == [1,0,0] and panel.history == hist and panel.cursor == before and panel.path.text == address \
		and panel.files.get_item_text(0) == "C.txt" and not panel.back.disabled, label + " 戻る実押下で元の履歴と一覧を維持")
	_check(_history_gap_visible(panel,true) and _history_gap_visible(peer,false), label + " 戻るを失敗した枠だけに案内")
	var notice := panel.files.get_node_or_null("HistoryUnavailable") as Control
	var timer := notice.get_node_or_null("HistoryTimer") as Timer if notice != null else null
	_check(timer != null and is_equal_approx(timer.wait_time,2.5) and timer.one_shot and timer.time_left > 1.5,
		label + " 非モーダルの案内を2.5秒")
	await _history_gap_click(panel.back, panel.back.get_global_rect().get_center())
	_check(panel.files.get_node_or_null("HistoryUnavailable") == notice and calls == [2,0,0], label + " 連打で案内を複製しない")
	if width == 1920 and not detached:
		await create_timer(2.6).timeout
		_check(_history_gap_visible(panel,false), label + " 実際の待機で案内が自動で消える")
		# 再失敗と通常の切替で消えることも同じ実ボタンで対照する。
		await _history_gap_click(panel.back, panel.back.get_global_rect().get_center())
		_check(_history_gap_visible(panel,true), label + " 次の失敗でまた案内")
	var restored := DirAccess.rename_absolute(moved, dirs[1]) == OK
	_check(restored, label + " Bを元パスへ復元")
	if not restored:
		board.free()
		return
	await _history_gap_click(panel.back, panel.back.get_global_rect().get_center())
	_check(panel.history[panel.cursor] == dirs[1] and _history_gap_visible(panel,false), label + " 正常移動で案内を消し元のBへ")
	await _history_gap_click(panel.back, panel.back.get_global_rect().get_center())
	_check(panel.history[panel.cursor] == dirs[0] and not panel.forward.disabled, label + " 元のAへ")
	renamed = DirAccess.rename_absolute(dirs[1], moved) == OK
	_check(renamed, label + " 進む対照でBだけ退避")
	if not renamed:
		board.free()
		return
	before = panel.cursor
	address = panel.path.text
	var signal_start := calls.duplicate()
	await _history_gap_click(panel.forward, panel.forward.get_global_rect().get_center())
	_check(calls[1]-signal_start[1] == 1 and calls[2] == signal_start[2] and panel.history == hist \
		and panel.cursor == before and panel.path.text == address and panel.files.get_item_text(0) == "A.txt",
		label + " 進む実押下で元の履歴と一覧を維持")
	_check(_history_gap_visible(panel,true) and _history_gap_visible(peer,false), label + " 進むを失敗した枠だけに案内")
	if detached:
		layout._set_open("media3", false)
		await _case_settle()
		_check(_history_gap_visible(panel,false), label + " 非表示で案内を消去")
	_check(DirAccess.rename_absolute(moved, dirs[1]) == OK, label + " 私有Bだけ復元")
	_check(peer.history == peer_hist and peer.history[peer.cursor] == dirs[3] and board.shot == shot \
		and board.get_edit_history().position == edit_pos, label + " 別枠・作品・履歴は不変")
	board.free()
	await _case_settle()
