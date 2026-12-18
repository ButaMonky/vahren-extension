# シーン再生の独立した表示面。選択枠を含まない下見を別の大きさで表示する。
# 音声は編集画面の再生だけに任せ、二重に鳴らさない。
extends VBoxContainer

const Transport := preload("cutscene_transport_style.gd")
const SIZES := preload("cutscene_main_menu.gd").PREVIEW_SIZES
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
var board: Variant
var header := preload("cutscene_player_header.gd").new()
var meter := Control.new()
var title := Label.new()
var stage := preload("cutscene_preview_stage.gd").new()
var surface := Canvas.new()
var clock := Label.new()
var scrub := HSlider.new()
var controls := HBoxContainer.new()
var play: Button
var previous: Button
var next: Button
var volume := preload("cutscene_preview_volume.gd").new()
var follow := true
var _document := {}
var _clip_sources := {}
var _menu_paused_clock: RefCounted


# 実機の見出しと下部の再生操作列を組み立てる。
func setup(editor: Control) -> void:
	board = editor
	add_theme_constant_override("separation", 0)
	header.setup(title, _close)
	add_child(header)
	var picture := HBoxContainer.new()
	picture.add_theme_constant_override("separation", 0)
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(picture)
	surface.editor_backdrop = true
	surface._ordinary_layer_effects = true
	stage.custom_minimum_size = Vector2(138, 54)
	stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage.mount(surface)
	stage.grid.hide()
	picture.add_child(stage)
	picture.add_child(meter)
	board._status.attach_player_meter(meter)
	add_child(controls)
	controls.draw.connect(_draw_controls)
	controls.add_theme_constant_override("separation", 6)
	clock.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	clock.add_theme_font_size_override("font_size", 16)
	var clock_slot := MarginContainer.new()
	clock_slot.custom_minimum_size = Vector2(90, 40)
	clock_slot.add_theme_constant_override("margin_left", 4)
	controls.add_child(clock_slot)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock.clip_text = true
	clock_slot.add_child(clock)
	var slot := MarginContainer.new()
	slot.add_theme_constant_override("margin_right", 6)
	slot.size_flags_horizontal = SIZE_EXPAND_FILL
	controls.add_child(slot)
	scrub.size_flags_vertical = SIZE_SHRINK_CENTER
	scrub.custom_minimum_size = Vector2(36, 38)
	scrub.step = 0.0
	Transport.setup_scrub(scrub)
	scrub.value_changed.connect(_seek)
	slot.add_child(scrub)
	play = Transport.key_for(controls, "▶", "再生", _play)
	Transport.key_for(controls, "■", "プレビュー停止", _stop)
	previous = Transport.key_for(controls, "◀Ⅰ", "前のコマ", _step.bind(-1))
	next = Transport.key_for(controls, "Ⅰ▶", "次のコマ", _step.bind(1))
	volume.setup(board, Transport.key_for(controls, "♪", "プレビュー再生の音量を変更", Callable()), "player")
	Transport.key_for(controls, "⊕", "プレビュー表示の拡大率を変更", _open_zoom)
	Transport.key_for(controls, "☷", "シーンリスト", _scene_list)
	visibility_changed.connect(sync_frame)


# 背景と再生バーを描く。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("404040"))


# 親の描画後に配置が変わっても、操作列の現在の大きさを使う。
func _draw_controls() -> void:
	controls.draw_rect(Rect2(Vector2.ZERO, controls.size), Color("202020"))


# 同じシーンの再生位置に連動する。閉じている間は描画しない。
func sync_frame(timing := {}) -> void:
	if not is_visible_in_tree() or board.shot.is_empty():
		_menu_paused_clock = null
		if not _document.is_empty():
			surface.present({"duration": 0.0, "tracks": []})
			surface.hide()
			_document = {}
			_clip_sources.clear()
		return
	var caption: String = board._scene_title()
	title.text = caption
	board._panel_layout.set_window_title("player", caption)
	var changed := not is_same(_document, board.shot)
	if changed or board._playing:
		_menu_paused_clock = null
	# 選び直すと同じパス・同じ設定でも新しい辞書になる。通常のコマ送りは選択帯だけを見る。
	var track: Dictionary = board._current()
	var replaced := track.has("frame_clip") and not is_same(_clip_sources.get(track.id), track.frame_clip)
	if changed or replaced:
		_document = board.shot
		_clip_sources.clear()
		for member: Dictionary in board.shot.tracks:
			if member.has("frame_clip"):
				_clip_sources[member.id] = member.frame_clip
		surface.show()
		surface.present(board._canvas.shot)
	else:
		surface.shot = board._canvas.shot
	scrub.set_block_signals(true)
	scrub.max_value = board.shot.duration
	scrub.set_block_signals(false)
	if follow or changed or board._playing:
		scrub.set_value_no_signal(board.time)
	_update_frame(scrub.value, timing if follow or board._playing else {})


# 時刻は百分の一秒で表示する。
func _update_frame(at: float, timing := {}) -> void:
	var ticks := roundi(at * 100)
	clock.text = "%02d:%02d:%02d.%02d" % [floori(ticks / 360000.0), floori(ticks / 6000.0) % 60, floori(ticks / 100.0) % 60, ticks % 100]
	previous.disabled = at <= 0.0
	next.disabled = at >= scrub.max_value
	var running: bool = board._playing
	# 押すと待ちを進める間は、一時停止ではなく既存の続行案内を出す。
	var waiting := running and bool(board._preview_clock.waiting)
	play.tooltip_text = board.TEXT_RESUME_WAIT if waiting else ("一時停止" if running else "再生")
	play.text = "Ⅱ" if running and not waiting else "▶"
	var visual_timing: Dictionary = timing
	if bool(timing.get("play_loops", false)):
		visual_timing = timing.duplicate(false)
		visual_timing.erase("play_loops")
	surface.seek(at, false, visual_timing)


# 連動を外した状態では手元の下見だけを送る。
func _seek(at: float) -> void:
	_menu_paused_clock = null
	if board.shot.is_empty():
		return
	if follow:
		board.pause()
		board.seek(at)
	else:
		_update_frame(at)


# 編集側と同じ再生ボタンを使う。
func _play() -> void:
	_menu_paused_clock = null
	if not board.shot.is_empty():
		if not follow and not board._playing:
			board.seek(scrub.value)
		board._toggle()
		sync_frame()


# 停止後は先頭に戻す。
func _stop() -> void:
	_menu_paused_clock = null
	if not board.shot.is_empty():
		board.pause()
		scrub.value = 0
		_seek(0)


# 一コマ単位で送る。
func _step(direction: int) -> void:
	_menu_paused_clock = null
	if not board.shot.is_empty():
		board.pause()
		# シーク直後は秒の端数を丸めず、今表示しているコマから隣へ移る。
		var line: Control = board._timeline
		var target: int = line.frame_range._frame(line, scrub.value) + direction
		if scrub.value > 0.0 and scrub.value < scrub.max_value and target >= 0 \
				and target <= line.frame_range._frame(line, scrub.max_value):
			scrub.value = target / float(board.MARKER_FPS)
		else:
			# 先頭・尺そのものと、隣のコマがない側は従来の端の扱いを保つ。
			scrub.value = (roundf(scrub.value * board.MARKER_FPS) + direction) / board.MARKER_FPS


# 表示メニューから再度開けるように閉じる。
func _close() -> void:
	board._panel_layout._set_open.call_deferred("player", false)


# 現在表示しているシーンを示す。
func _scene_list() -> void:
	var menu := PopupMenu.new()
	menu.add_check_item(board._scene_title())
	menu.set_item_checked(0, true)
	preload("cutscene_popup_style.gd").apply(menu)
	board._panel_layout._show_popup(menu, "player")


# 操作列と映像面で異なる右クリックメニューを表示する。
func open_context() -> void:
	var hovered := get_window().gui_get_hovered_control()
	if hovered == volume.key:
		volume.open_menu()
		return
	var menu := PopupMenu.new()
	menu.name = &"StoryPanelMenu"
	var transport := hovered == controls or (hovered != null and controls.is_ancestor_of(hovered))
	if transport:
		menu.add_item("再生", 0)
		menu.add_item("一時停止", 1)
		menu.add_item("停止", 2)
		menu.set_item_disabled(0, board._playing)
		menu.set_item_disabled(1, not board._playing)
		menu.set_item_disabled(2, not board._playing and scrub.value == 0)
		_disabled(menu, ["繰り返し", "再生バッファの最大まで取得して再生"])
		_speeds(menu)
		menu.add_item("指定時間に移動", 6)
		menu.set_item_disabled(6, board.shot.is_empty())
		preload("cutscene_popup_style.gd").apply(menu)
	else:
		menu.add_check_item("同じシーンのフレーム移動に連動", 10)
		menu.set_item_checked(0, follow)
		_disabled(menu, ["参照シーンのフレーム移動に連動"])
		menu.add_check_item("音量レベルメーターの表示(シーン再生)", 11)
		menu.set_item_checked(2, meter.visible)
		_disabled(menu, ["フレーム移動時に音声を再生(シーン再生)"])
		_speeds(menu)
		menu.add_submenu_node_item("拡大表示", _zoom_menu())
		board._panel_layout.append_menu(menu, "player")
	menu.id_pressed.connect(_action)
	board._panel_layout._show_popup(menu, "player")


# 編集プレビューとは独立した表示倍率を選ぶ。
func _zoom_menu() -> PopupMenu:
	var menu := PopupMenu.new()
	menu.name = &"StoryPlayerZoom"
	for label: String in SIZES:
		menu.add_radio_check_item(label, SIZES[label])
		menu.set_item_checked(menu.item_count - 1, surface.editor_percent == SIZES[label])
	menu.id_pressed.connect(_set_zoom)
	return menu


func _open_zoom() -> void:
	var menu := _zoom_menu()
	preload("cutscene_popup_style.gd").apply(menu)
	board._panel_layout._show_popup(menu, "player")


func _set_zoom(percent: int) -> void:
	surface.editor_percent = percent
	stage.sync_clip()
	surface._on_resize()


# 再生位置の連動を切っているときは下見だけを移動する。
func seek_frame(at: float) -> void:
	_menu_paused_clock = null
	if follow:
		board.seek_display(at, true)
		board._timeline.reveal_time(board.time)
		board._timeline.queue_redraw()
	else:
		scrub.set_value_no_signal(at)
		_update_frame(scrub.value)


# 倍速の候補を実機の順番にする。
func _speeds(menu: PopupMenu) -> void:
	var speeds := PopupMenu.new()
	_disabled(speeds, ["×1.0", "×1.2", "×1.5", "×2.0", "×3.0", "×5.0", "×8.0"])
	menu.add_submenu_node_item("再生速度", speeds)


# 後続の実装対象も表示に残す。
func _disabled(menu: PopupMenu, labels: Array) -> void:
	for label: String in labels:
		menu.add_item(label)
		menu.set_item_disabled(menu.item_count - 1, true)


# 連動しない再生面でも、実際に同じシーンの待ち位置を表示しているかを確かめる。
func _menu_wait_at_playhead() -> bool:
	return not follow and not board.shot.is_empty() and is_same(_document, board.shot) \
		and scrub.value == board.time and board.time < float(board.shot.duration) and board._preview_clock.waiting


# 右メニューの一時停止から時刻を変えずに再開するときだけ、待ち時計を作り直さない。
func _resume_menu_wait() -> bool:
	var paused_clock := _menu_paused_clock
	_menu_paused_clock = null
	if paused_clock == null or board._playing or not _menu_wait_at_playhead() \
		or not is_same(paused_clock, board._preview_clock):
		return false
	board._toggle()
	return true


# 表示面と時間軸の位置連動を切り替える。
func _action(id: int) -> void:
	match id:
		0:
			# 再開時に編集面から届いた時計で描いた後、引数なしで描き直さない。
			if _resume_menu_wait():
				return
			_play()
		1:
			_menu_paused_clock = board._preview_clock if board._playing and _menu_wait_at_playhead() else null
			board.pause()
		2: _stop()
		6: preload("cutscene_seek_dialog.gd").open(board, self)
		10:
			_menu_paused_clock = null
			follow = not follow
		11: meter.visible = not meter.visible
	sync_frame()
