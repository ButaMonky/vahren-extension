# シーン再生の独立した表示面。選択枠を含まない下見を別の大きさで表示する。
# 音声は編集画面の再生だけに任せ、二重に鳴らさない。
# 表示するシーンはシーンリストのボタンで選べる（AviUtl2 と同じ）。レイヤー編集と別のシーンのときは、
# この面だけの時計で再生し、参照シーンの連動が有効なら、編集中のシーンのシーンの物の時刻に合わせる。
# 画面：押して離すと再生・一時停止、左ドラッグで表示フレーム、Ctrl＋ホイールで拡大率、右ドラッグでスクロール、
# Alt＋ダブルクリックでレイヤー編集をこのシーンへ移す。
extends VBoxContainer

const Transport := preload("cutscene_transport_style.gd")
const SIZES := preload("cutscene_main_menu.gd").PREVIEW_SIZES
const Canvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")
# 再生速度の候補（AviUtl2 の PreviewSpeed と同じ並び）。
const SPEEDS := ["×1.0", "×1.2", "×1.5", "×2.0", "×3.0", "×5.0", "×8.0"]
# 左ドラッグで表示フレームを動かし始める距離（画素）と、1コマ分の距離。
const DRAG_START := 4.0
const DRAG_PER_FRAME := 1.0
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
# 参照シーン（編集中のシーンにあるシーンの物が参照するシーン）のフレーム移動に連動する。
var follow_reference := true
# 表示するシーン {"shot", "title"}。空なら編集中のシーン。
var target := {}
# 別のシーンを表示しているときの、この面だけの再生。
var own_playing := false
var own_speed := 1.0
var own_repeat := false
var _document := {}
var _clip_sources := {}
var _menu_paused_clock: RefCounted
var _left_from := Vector2.INF
var _left_value := 0.0
var _left_dragged := false
var _right_from := Vector2.INF
var _right_pan := Vector2.ZERO
var _right_moved := false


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
	stage.custom_minimum_size = Vector2(138, 54)
	stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage.mount(surface)
	stage.grid.hide()
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.gui_input.connect(_stage_input)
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
	set_process(false)


# 背景と再生バーを描く。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("404040"))


# 親の描画後に配置が変わっても、操作列の現在の大きさを使う。
func _draw_controls() -> void:
	controls.draw_rect(Rect2(Vector2.ZERO, controls.size), Color("202020"))


# 同じシーンの再生位置に連動する。閉じている間は描画しない。
func sync_frame(timing := {}) -> void:
	if is_separate() and is_visible_in_tree():
		_sync_target()
		return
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
	var running: bool = own_playing if is_separate() else board._playing
	# 押すと待ちを進める間は、一時停止ではなく既存の続行案内を出す。
	var waiting := running and not is_separate() and bool(board._preview_clock.waiting)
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
	if is_separate():
		_update_frame(at)
		return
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
	if is_separate():
		_set_own_playing(not own_playing)
		return
	if not board.shot.is_empty():
		if not follow and not board._playing:
			board.seek(scrub.value)
		board._toggle()
		sync_frame()


# 停止後は先頭に戻す。
func _stop() -> void:
	_menu_paused_clock = null
	if is_separate():
		_set_own_playing(false)
		scrub.value = 0
		return
	if not board.shot.is_empty():
		board.pause()
		scrub.value = 0
		_seek(0)


# 一コマ単位で送る。
func _step(direction: int) -> void:
	_menu_paused_clock = null
	if is_separate():
		_set_own_playing(false)
		var fps := Moves.scene_fps(target.shot)
		scrub.value = clampf((roundf(scrub.value * fps) + direction) / fps, 0.0, scrub.max_value)
		return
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


# 表示するシーンを選ぶ。今表示しているシーンに印を付ける。
func _scene_list() -> void:
	var menu := PopupMenu.new()
	menu.name = &"StoryPlayerScenes"
	var scenes := scene_choices()
	var shown: Dictionary = target.shot if is_separate() else board.shot
	for i in scenes.size():
		menu.add_radio_check_item(scenes[i].title, i)
		menu.set_item_checked(i, is_same(scenes[i].shot, shown))
	menu.id_pressed.connect(func(index: int):
		if index < scenes.size():
			show_scene(scenes[index].shot, scenes[index].title))
	preload("cutscene_popup_style.gd").apply(menu)
	board._panel_layout._show_popup(menu, "player")


# 選べるシーン {"shot", "title", "open"（レイヤー編集をそのシーンへ移す）}。シーンリストと同じ範囲：
# Root と親、独立したシーン、編集中のシーン、編集中のシーンにあるシーンの物の中身。同じシーンは1つにまとめる。
func scene_choices() -> Array:
	var result := []
	var navigation: RefCounted = board._navigation
	var add := func(shot: Variant, title: String, open: Callable) -> void:
		if shot is Dictionary and not result.any(func(item: Dictionary) -> bool: return is_same(item.shot, shot)):
			result.append({"shot": shot, "title": title, "open": open})
	for depth in navigation.parents.size():
		var parent: Dictionary = navigation.parents[depth]
		add.call(parent.model, String(parent.title), navigation.back_to.bind(board, depth))
	if not board.shot.is_empty():
		add.call(board.shot, board._scene_title(), Callable())
	var root: Dictionary = navigation.document(board.shot)
	for entry: Dictionary in root.get("editor_scenes", []):
		add.call(entry.get("shot"), board._scene_title(entry), navigation.switch_scene.bind(board, entry))
	for track: Dictionary in board.shot.get("tracks", []):
		if track.get("shot") is Dictionary and not track.has("shot_ref"):
			add.call(track.shot, board._scene_title(track),
				Callable() if track.get("locked", false) else navigation.enter.bind(board, track))
	return result


# 表示するシーンを変える。編集中のシーンなら今までどおり編集の再生位置に連動する。
func show_scene(shot: Dictionary, title: String) -> void:
	_set_own_playing(false)
	target = {} if is_same(shot, board.shot) else {"shot": shot, "title": title}
	_document = {}
	_clip_sources.clear()
	if is_separate():
		scrub.set_value_no_signal(0.0)
	sync_frame()


# レイヤー編集と別のシーンを表示しているか。
func is_separate() -> bool:
	return not target.is_empty() and not is_same(target.get("shot"), board.shot)


# 別のシーンを表示するときの描き直し。参照シーンの連動が有効なら、編集中の時刻に合わせる。
func _sync_target() -> void:
	var shown: Dictionary = target.shot
	title.text = String(target.title)
	board._panel_layout.set_window_title("player", title.text)
	if not is_same(_document, shown):
		_document = shown
		_clip_sources.clear()
		surface.show()
		surface.present(shown)
	scrub.set_block_signals(true)
	scrub.max_value = float(shown.get("duration", 0.0))
	scrub.set_block_signals(false)
	if follow_reference and not own_playing:
		var at := reference_time()
		if at >= 0.0:
			scrub.set_value_no_signal(at)
	_update_frame(scrub.value)


# 編集中のシーンの今の時刻に見えている、表示中のシーンを参照するシーンの物の、子の時刻。無ければ −1。
# 複数あるときは今の表示位置に近い方（AviUtl2 と同じ）。時間制御や速さを変えた物は考えない。
func reference_time() -> float:
	var best := -1.0
	for track: Dictionary in board.shot.get("tracks", []):
		if not is_same(track.get("shot"), target.get("shot")) or track.get("hidden", false):
			continue
		if board.time < float(track.start) or board.time >= float(track.end):
			continue
		var length := float(track.shot.get("duration", 0.0))
		var local := Cuts._media_time(track, board.time)
		if track.get("loop", false) and Cuts._valid_composition_loop(track, length):
			var begin := Cuts.composition_loop_start(track)
			local = begin + fposmod(local - begin, float(track.get("loop_end", length)) - begin)
		if local < 0.0 or local >= length:
			continue
		if best < 0.0 or absf(local - scrub.value) < absf(best - scrub.value):
			best = local
	return best


# 別のシーンの再生（この面だけの時計）。
func _set_own_playing(playing: bool) -> void:
	own_playing = playing and is_separate() and scrub.max_value > 0.0
	if own_playing and scrub.value >= scrub.max_value:
		scrub.set_value_no_signal(0.0)
	set_process(own_playing)
	_update_frame(scrub.value)


func _process(delta: float) -> void:
	if not own_playing or not is_separate() or not is_visible_in_tree():
		own_playing = false
		set_process(false)
		return
	var at := scrub.value + delta * own_speed
	if at >= scrub.max_value:
		if own_repeat and scrub.max_value > 0.0:
			at = fposmod(at, scrub.max_value)
		else:
			at = scrub.max_value
			own_playing = false
			set_process(false)
	scrub.set_value_no_signal(at)
	_update_frame(at)


# レイヤー編集を表示中のシーンへ移す（Alt＋ダブルクリック）。
func open_in_editor() -> void:
	if not is_separate():
		return
	for scene: Dictionary in scene_choices():
		if is_same(scene.shot, target.shot) and scene.open.is_valid():
			_set_own_playing(false)
			scene.open.call()
			return


# 画面のマウス操作。
func _stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed and event.double_click and event.alt_pressed:
					_left_from = Vector2.INF
					open_in_editor()
				elif event.pressed:
					_left_from = event.position
					_left_value = scrub.value
					_left_dragged = false
				elif _left_from != Vector2.INF:
					var clicked := not _left_dragged
					_left_from = Vector2.INF
					if clicked:
						_play()
				stage.accept_event()
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_right_from = event.position
					_right_pan = surface.current_pan()
					_right_moved = false
				elif _right_from != Vector2.INF:
					var clicked := not _right_moved
					_right_from = Vector2.INF
					if clicked:
						open_context()
				stage.accept_event()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed and event.ctrl_pressed:
					_zoom_step(event.button_index == MOUSE_BUTTON_WHEEL_UP)
					stage.accept_event()
	elif event is InputEventMouseMotion:
		if _left_from != Vector2.INF:
			if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
				_left_from = Vector2.INF
				return
			var moved: float = event.position.x - _left_from.x
			if not _left_dragged and absf(moved) < DRAG_START:
				return
			if not _left_dragged:
				_left_dragged = true
				if is_separate():
					_set_own_playing(false)
				elif board._playing:
					board.pause()
			# 右へ動かすと先のコマへ。1コマは DRAG_PER_FRAME 画素。
			var fps := Moves.scene_fps(target.shot) if is_separate() else float(board.MARKER_FPS)
			scrub.value = clampf(_left_value + roundf(moved / DRAG_PER_FRAME) / fps, 0.0, scrub.max_value)
			stage.accept_event()
		elif _right_from != Vector2.INF:
			if not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
				_right_from = Vector2.INF
				return
			var delta: Vector2 = event.position - _right_from
			if not _right_moved and delta.length() < DRAG_START:
				return
			_right_moved = true
			_set_view(surface.editor_percent if surface.editor_percent > 0 else roundi(_actual_percent()), _right_pan + delta)
			stage.accept_event()


# 右クリックの押下は面に任せる（右ドラッグのスクロールと区別する）。
func handles_right(hovered: Control) -> bool:
	return hovered == stage or (hovered != null and stage.is_ancestor_of(hovered))


func _actual_percent() -> float:
	return surface._stage_view().x.x * surface.get_viewport().get_stretch_transform().x.length() * 100.0


# Ctrl＋ホイール：マウスの位置を中心に 1.1 倍ずつ。
func _zoom_step(up: bool) -> void:
	var current := _actual_percent()
	if current <= 0.0:
		return
	var percent := clampi(roundi(current * (1.1 if up else 0.9)), 10, 4000)
	var anchor := surface.get_local_mouse_position() - surface.size * 0.5
	_set_view(percent, anchor + (surface.current_pan() - anchor) * percent / current)


func _set_view(percent: int, offset: Vector2) -> void:
	surface.editor_percent = percent
	surface.pan = offset
	stage.sync_clip()
	surface._on_resize()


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
		var running: bool = own_playing if is_separate() else board._playing
		menu.add_item("再生", 0)
		menu.add_item("一時停止", 1)
		menu.add_item("停止", 2)
		menu.set_item_disabled(0, running)
		menu.set_item_disabled(1, not running)
		menu.set_item_disabled(2, not running and scrub.value == 0)
		menu.add_check_item("繰り返し", 12)
		menu.set_item_checked(menu.item_count - 1, own_repeat if is_separate() else board.preview_repeat)
		_disabled(menu, ["再生バッファの最大まで取得して再生"])
		_speeds(menu)
		menu.add_item("指定時間に移動", 6)
		menu.set_item_disabled(6, board.shot.is_empty())
		preload("cutscene_popup_style.gd").apply(menu)
	else:
		menu.add_check_item("同じシーンのフレーム移動に連動", 10)
		menu.set_item_checked(0, follow)
		menu.add_check_item("参照シーンのフレーム移動に連動", 13)
		menu.set_item_checked(1, follow_reference)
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
	_set_view(percent, Vector2.ZERO)


# 再生位置の連動を切っているときは下見だけを移動する。
func seek_frame(at: float) -> void:
	_menu_paused_clock = null
	if is_separate():
		_set_own_playing(false)
		scrub.value = clampf(at, 0.0, scrub.max_value)
		return
	if follow:
		board.seek_display(at, true)
		board._timeline.reveal_time(board.time)
		board._timeline.queue_redraw()
	else:
		scrub.set_value_no_signal(at)
		_update_frame(scrub.value)


# 倍速の候補を実機の順番にする。編集中のシーンを表示しているときは編集の下見と同じ速さを変える。
func _speeds(menu: PopupMenu) -> void:
	var speeds := PopupMenu.new()
	speeds.name = &"StoryPlayerSpeeds"
	var current: float = own_speed if is_separate() else board.preview_speed
	for label: String in SPEEDS:
		speeds.add_radio_check_item(label)
		speeds.set_item_checked(speeds.item_count - 1, is_equal_approx(label.substr(1).to_float(), current))
	speeds.index_pressed.connect(func(index: int): set_speed(SPEEDS[index].substr(1).to_float()))
	menu.add_submenu_node_item("再生速度", speeds)


func set_speed(value: float) -> void:
	if is_separate():
		own_speed = value
	else:
		board.set_preview_speed(value)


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
			if is_separate():
				_set_own_playing(false)
				return
			_menu_paused_clock = board._preview_clock if board._playing and _menu_wait_at_playhead() else null
			board.pause()
		2: _stop()
		6: preload("cutscene_seek_dialog.gd").open(board, self)
		10:
			_menu_paused_clock = null
			follow = not follow
		11: meter.visible = not meter.visible
		12:
			if is_separate():
				own_repeat = not own_repeat
			else:
				board.preview_repeat = not board.preview_repeat
		13: follow_reference = not follow_reference
	sync_frame()
