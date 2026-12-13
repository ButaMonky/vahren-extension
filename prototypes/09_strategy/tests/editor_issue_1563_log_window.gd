# #1563 ログ表示の窓を AviUtl2 のログ表示に合わせたことを確認する。
# 行の形・6色・行数の上限・設定画面の保存と読み込み・右クリックの操作・再生中の表示止め。
# 保存先は試験専用の user:// の名前に切り替え、最後に消す。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const LogSettings := preload("res://scripts/strategy/cutscene_log_settings.gd")
const MonitorPanel := preload("res://scripts/strategy/cutscene_monitor_panel.gd")
var failed := 0
var passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _run() -> void:
	var original_path := LogSettings.path
	LogSettings.path = "user://test_log_window_%d.cfg" % Time.get_ticks_usec()
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()

	# 1. 行の形「[月/日 時:分:秒] [レベル] [出どころ] 本文」。
	var stamp := {"month": 3, "day": 7, "hour": 9, "minute": 5, "second": 2}
	_check(MonitorPanel.format_line(stamp, "warn", "スクリプト", "本文") == "[03/07 09:05:02] [WARN] [スクリプト] 本文", "行の形")
	_check(MonitorPanel.format_line(stamp, "info", "エディタ", "a\nb").ends_with("] a b"), "改行は1行にまとめる")

	# 2. 既定の設定値と、レベルの絞り込み。
	var defaults := LogSettings.load_values()
	_check(defaults.ViewLogLevel == "INFO" and defaults.FileLogLevel == "ERROR" and defaults.DebuggerLogLevel == "NONE"
		and defaults.MaxViewLine == 200 and defaults.MaxFileNum == 5, "既定値")
	_check(not LogSettings.passes("verbose", "INFO") and LogSettings.passes("info", "INFO") and LogSettings.passes("error", "WARN")
		and not LogSettings.passes("info", "WARN") and not LogSettings.passes("error", "NONE") and LogSettings.passes("verbose", "VERBOSE"), "表示するレベルの絞り込み")

	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	var layout: Variant = board._panel_layout
	var log_panel: Variant = layout._panels.log
	layout._set_open("log", true)
	await _settle()
	_check(log_panel.is_visible_in_tree(), "ログ表示を開く")
	_check(log_panel.output is RichTextLabel and log_panel.output.autowrap_mode == TextServer.AUTOWRAP_OFF, "折り返さない")
	var font: Font = log_panel.output.get_theme_font("normal_font")
	_check(font is SystemFont and (font as SystemFont).font_names[0] == "Consolas", "等幅の書体")
	var title: Label = log_panel.get_child(0).get_child(0)
	_check(title.text.ends_with("ログ"), "題名はログ")

	# 3. 既存の呼び出し（本文だけ）はエディタの情報。6種類の色。
	board.add_short_text()
	await _settle()
	var last: String = log_panel.lines.back()
	_check(last.contains("] [INFO] [エディタ] ") and last.ends_with(board.get_edit_history().labels.back()), "既存の呼び出しはエディタの情報")
	log_panel.lines.clear()
	log_panel.line_kinds.clear()
	log_panel.apply_log_settings(LogSettings.DEFAULTS.merged({"ViewLogLevel": "VERBOSE"}, true))
	for kind: String in ["verbose", "info", "script", "plugin", "warn", "error"]:
		log_panel.append_message("色 " + kind, kind, "試験")
	await _settle()
	var expected := {"verbose": "cccccc", "info": "ffffff", "script": "7fff7f", "plugin": "7fff7f", "warn": "ffff7f", "error": "ff7f7f"}
	var shown: String = log_panel.output.text
	for kind: String in expected:
		_check(shown.contains("[color=#%s][lb]" % expected[kind]) and shown.contains("色 " + kind + "[/color]"), "色 " + kind)
	_check(log_panel.line_kinds == ["verbose", "info", "script", "plugin", "warn", "error"], "種類の記録")
	_check((log_panel.output as RichTextLabel).get_parsed_text().split("\n").size() == 6, "表示は6行")
	log_panel.append_message("未知の種類", "unknown")
	_check(log_panel.line_kinds.back() == "info", "未知の種類は情報")

	# 4. 表示するレベルより低い行は出さない。
	log_panel.apply_log_settings(LogSettings.DEFAULTS.merged({"ViewLogLevel": "WARN"}, true))
	var before: int = log_panel.lines.size()
	log_panel.append_message("出さない", "info")
	log_panel.append_message("出す", "warn")
	_check(log_panel.lines.size() == before + 1 and log_panel.lines.back().ends_with("出す"), "WARN 未満を出さない")
	log_panel.apply_log_settings(LogSettings.DEFAULTS.merged({"ViewLogLevel": "NONE"}, true))
	log_panel.append_message("何も出さない", "error")
	_check(log_panel.lines.size() == before + 1, "NONE は何も出さない")

	# 5. 行数の上限。古い行から消す。設定で下げたらすぐ反映。
	log_panel.apply_log_settings(LogSettings.DEFAULTS.duplicate())
	for i in 205:
		log_panel.append_message("行 %d" % i)
	_check(log_panel.lines.size() == 200 and log_panel.lines[0].ends_with("行 5") and log_panel.line_kinds.size() == 200, "既定200行")
	log_panel.apply_log_settings(LogSettings.DEFAULTS.merged({"MaxViewLine": 3}, true))
	_check(log_panel.lines.size() == 3 and log_panel.lines.back().ends_with("行 204"), "上限を下げたら古い行を消す")
	log_panel.append_message("行 205")
	_check(log_panel.lines.size() == 3 and log_panel.lines[0].ends_with("行 203"), "上限3行")
	log_panel.append_message("とても長い行 " + "あ".repeat(300))
	await _settle()
	_check(log_panel.output.get_combined_minimum_size().x > log_panel.scroll.size.x, "長い行は横にはみ出す（横スクロール）")

	# 6. 右クリックの並び：コピー・クリア・区切り線・オプション▶ログの設定・ウィンドウ配置。
	log_panel.open_context()
	await _settle()
	var menu: PopupMenu = null
	for child in layout.get_children():
		if child is PopupMenu and child.visible:
			menu = child
	_check(menu != null, "右クリックメニュー")
	if menu:
		_check(menu.get_item_text(0) == "ログをコピー" and menu.get_item_text(1) == "ログをクリア" and menu.is_item_separator(2)
			and menu.get_item_text(3) == "オプション" and menu.get_item_text(menu.item_count - 1) == "ウィンドウ配置", "項目の並び")
		var options := menu.get_item_submenu_node(3)
		_check(options != null and options.get_item_text(0) == "ログの設定" and not options.is_item_disabled(0), "ログの設定が使える")
		menu.hide()
	await _settle()

	# 7. コピーは全行を文字だけで、クリアは作品と履歴を変えない。
	DisplayServer.clipboard_set("")
	log_panel._action(0)
	var copied := DisplayServer.clipboard_get()
	if copied.is_empty() and log_panel.lines.size() > 0:
		print("クリップボードが使えない環境のため、コピーの中身は確認しない")
	else:
		_check(copied == "\n".join(log_panel.lines) and not copied.contains("[color"), "全行をコピー")
	var original: Dictionary = board.shot.duplicate(true)
	var count: int = board.get_edit_history().position
	log_panel._action(1)
	_check(log_panel.lines.is_empty() and log_panel.line_kinds.is_empty() and log_panel.output.text.is_empty(), "クリアで空")
	_check(board.shot == original and board.get_edit_history().position == count, "クリアは作品と履歴を変えない")

	# 8. 設定画面の保存と読み込み（右クリックとメインメニューの両方から同じ画面）。
	log_panel._action(2)
	await _settle()
	var dialog := board.get_node_or_null("StoryLogSettings") as ConfirmationDialog
	_check(dialog != null and dialog.visible and dialog.title == "ログの設定", "設定画面を開く")
	if dialog:
		_check(dialog.current_values() == LogSettings.DEFAULTS, "保存前は既定値")
		_check(dialog.fields.size() == 5 and (dialog.fields.MaxViewLine as SpinBox).min_value == 1
			and (dialog.fields.MaxViewLine as SpinBox).max_value == 10000 and (dialog.fields.MaxFileNum as SpinBox).max_value == 100, "欄と範囲")
		(dialog.fields.ViewLogLevel as OptionButton).select(LogSettings.LEVELS.find("VERBOSE"))
		(dialog.fields.DebuggerLogLevel as OptionButton).select(LogSettings.LEVELS.find("WARN"))
		(dialog.fields.MaxViewLine as SpinBox).value = 2
		(dialog.fields.MaxFileNum as SpinBox).value = 9
		dialog.get_ok_button().pressed.emit()
		await _settle()
		var stored := LogSettings.load_values()
		_check(stored.ViewLogLevel == "VERBOSE" and stored.DebuggerLogLevel == "WARN" and stored.MaxViewLine == 2
			and stored.MaxFileNum == 9 and stored.FileLogLevel == "ERROR", "保存して読み直す")
		_check(log_panel.log_settings == stored, "決定で窓に反映")
		for i in 4:
			log_panel.append_message("詳細 %d" % i, "verbose")
		_check(log_panel.lines.size() == 2 and log_panel.lines.back().contains("[VERBOSE]"), "反映後の上限とレベル")
		# メインメニューの「設定 ▶ ログの設定」も同じ画面を保存値つきで開く。
		dialog.hide()
		var bar := board.find_child("StoryMainMenu", true, false)
		var settings_menu: PopupMenu = bar.get_child(3).get_popup()
		settings_menu.about_to_popup.emit()
		var index := -1
		for i in settings_menu.item_count:
			if settings_menu.get_item_text(i) == "ログの設定":
				index = i
		_check(index >= 0 and not settings_menu.is_item_disabled(index), "メインメニューのログの設定が使える")
		if index >= 0:
			settings_menu.index_pressed.emit(index)
			await _settle()
		_check(dialog.visible and (dialog.fields.MaxViewLine as SpinBox).value == 2 and dialog.current_values().MaxFileNum == 9, "メインメニューから同じ画面")
		dialog.hide()
	# 範囲外・壊れた値は直して読む。
	var broken := ConfigFile.new()
	broken.set_value("Logger", "MaxViewLine", 50000)
	broken.set_value("Logger", "MaxFileNum", "多い")
	broken.set_value("Logger", "ViewLogLevel", "LOUD")
	broken.save(LogSettings.path)
	var fixed := LogSettings.load_values()
	_check(fixed.MaxViewLine == 10000 and fixed.MaxFileNum == 5 and fixed.ViewLogLevel == "INFO", "範囲外を直す")

	# 9. 再生中は表示を更新せず、止まってから出す。
	log_panel.apply_log_settings(LogSettings.DEFAULTS.duplicate())
	log_panel._action(1)
	board._set_playing(true)
	log_panel.append_message("再生中の行")
	_check(log_panel.lines.size() == 1 and log_panel.output.text.is_empty(), "再生中は表示しない")
	board._set_playing(false)
	await _settle()
	_check(log_panel.output.text.contains("再生中の行") and not log_panel.is_processing(), "止まったら表示")

	board.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LogSettings.path))
	LogSettings.path = original_path
	print("ログ表示 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
