# プレビューを別窓へ出すときも映像と一緒に移動する再生操作列。
extends HFlowContainer

const Transport := preload("cutscene_transport_style.gd")
const Points := preload("cutscene_band_points.gd")
const BACK := "前のセクションに移動"
const FORWARD := "次のセクションに移動"

var board: Variant
var scrub := HSlider.new()
var clock := Label.new()
var play: Button
var stop: Button
var previous: Button
var next: Button
var back: Button
var forward: Button
var range_start: Button
var range_end: Button
var volume := preload("cutscene_preview_volume.gd").new()
var lens := preload("cutscene_preview_lens.gd").new()
var mouse: Control
var parent_overlay := preload("cutscene_parent_overlay.gd").new()
var speed_key := Button.new()
var _transparency := CheckButton.new()
var _transparency_scene: Dictionary = {}
var _transparency_owned := false


# 時刻とシークの右に、実機の順でボタンを配置する。
func setup(editor: Control) -> void:
	board = editor
	name = &"StoryPreviewTransport"
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 1)
	clock.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	clock.add_theme_font_size_override("font_size", 16)
	clock.custom_minimum_size = Vector2(96, 40)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(clock)
	scrub.name = &"StoryPreviewScrub"
	scrub.step = 0.0
	scrub.custom_minimum_size = Vector2(90, 38)
	scrub.size_flags_vertical = SIZE_SHRINK_CENTER
	Transport.setup_scrub(scrub)
	scrub.item_rect_changed.connect(queue_redraw)
	scrub.size_flags_horizontal = SIZE_EXPAND_FILL
	scrub.value_changed.connect(_seek)
	add_child(scrub)
	play = _key("▶", "再生", board._toggle)
	stop = _key("■", "プレビュー停止\n停止して再生開始位置へ", _stop)
	stop.name = &"StoryPreviewStop"
	stop.disabled = true
	speed_key.name = &"StoryPreviewSpeed"
	speed_key.tooltip_text = "下見の速度を変えています。音は出ません。押すと通常（×1.0）へ戻ります。"
	speed_key.size_flags_vertical = SIZE_SHRINK_CENTER
	speed_key.focus_mode = FOCUS_NONE
	speed_key.pressed.connect(func() -> void: board.set_preview_speed(1.0))
	speed_key.hide()
	add_child(speed_key)
	previous = _key("◀Ⅰ", "前のコマ", board._step_timeline_frame.bind(-1))
	previous.name = &"StoryFramePrevious"
	next = _key("Ⅰ▶", "次のコマ", board._step_timeline_frame.bind(1))
	next.name = &"StoryFrameNext"
	back = _key("≪", BACK, _section.bind(BACK))
	forward = _key("≫", FORWARD, _section.bind(FORWARD))
	range_start = _key("Ⅰ◀", "範囲選択の開始フレームに設定", _endpoint.bind(true))
	range_start.name = &"StoryRangeStart"
	range_end = _key("▶Ⅰ", "範囲選択の終了フレームに設定", _endpoint.bind(false))
	range_end.name = &"StoryRangeEnd"
	volume.setup(editor, _key("♪", "プレビュー再生の音量を変更", Callable()))
	lens.setup(editor, _key("⊕", "拡大表示", Callable()))
	var placement := CheckButton.new()
	placement.name = &"StoryPreviewPlacementGuideToggle"
	placement.text = "配置の目安"
	placement.tooltip_text = "作品面と、各辺から5％内側に線を表示します。配置の目安で、実際の表示範囲を保証するものではありません。"
	placement.size_flags_vertical = SIZE_SHRINK_CENTER
	placement.toggled.connect(func(active: bool) -> void:
		board._preview_stage.set_placement_guide_visible(active))
	add_child(placement)
	parent_overlay.setup(editor, self)
	mouse = preload("cutscene_preview_mouse.gd").new()
	mouse.setup(editor, self)
	_transparency.name = &"StoryPreviewTransparencyToggle"
	_transparency.text = "透明部分を確認"
	_transparency.tooltip_text = "単独のシーンの普通のPNGで、透明部分だけを市松模様で確認します。作品には反映されません。"
	_transparency.size_flags_vertical = SIZE_SHRINK_CENTER
	_transparency.hide()
	_transparency.toggled.connect(_set_transparency_preview)
	add_child(_transparency)
	board.history_changed.connect(_refresh_transparency_scope.bind(true))
	tree_entered.connect(_refresh_transparency_after_reparent)
	tree_exiting.connect(_suspend_transparency_for_reparent)
	back.disabled = true
	forward.disabled = true
	range_start.disabled = true
	range_end.disabled = true
	sort_children.connect(_space_before_play)


# 整列後、同じ行で右に再生が続くときだけ、シークの余った幅を右の余白へ回す。
func _space_before_play() -> void:
	if is_layout_rtl() or not scrub.is_visible_in_tree() or not play.is_visible_in_tree():
		return
	var bar := scrub.get_rect()
	if play.position.x <= bar.end.x or play.get_rect().get_center().y != bar.get_center().y:
		return
	scrub.size.x = clampf(play.position.x - bar.position.x - 12, scrub.get_combined_minimum_size().x, bar.size.x)


func sync_speed(value: float) -> void:
	speed_key.text = "×%s 無音" % str(value)
	speed_key.visible = not is_equal_approx(value, 1.0)


func _key(symbol: String, hint: String, action: Callable) -> Button:
	return Transport.key_for(self, symbol, hint, action)


# 操作列とシーク範囲を区別する。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	draw_rect(scrub.get_rect(), Color("282828"))


# シーク中に再生時計が位置を戻さないようにする。
func _seek(at: float) -> void:
	if not board.shot.is_empty():
		board.pause()
		board.seek_display(at)


func _stop() -> void:
	board._stop_preview()


func _endpoint(start: bool) -> void:
	if board.shot.is_empty():
		return
	var line: Control = board._timeline
	line.frame_range.set_endpoint(line, start)


func _section(command: String) -> void:
	if not board.shot.is_empty() and Points.available(board, command):
		Points.activate(board, command)


# 一覧から開いた独立シーンだけ。親、埋め込み編集窓、分離した下見には渡さない。
func _refresh_transparency_scope(force := false) -> void:
	var stage: Control = board._preview_stage
	if not is_instance_valid(stage) or not is_inside_tree():
		return
	var owned: bool = board.name != &"StoryCompositionWorkbench" and stage.get_window() == board.get_window() \
		and get_window() == board.get_window()
	var same_scene := is_same(_transparency_scene, board.shot)
	if not force and same_scene and owned == _transparency_owned:
		if _transparency.button_pressed and not bool(stage.call(&"author_transparency_active")):
			_transparency.set_pressed_no_signal(false)
		return
	_transparency_scene = board.shot
	_transparency_owned = owned
	var current: Dictionary = board._navigation.current_scene(board) if owned else {}
	_transparency.visible = not current.is_empty()
	_transparency.disabled = current.is_empty() or not _is_simple_png_scene(board.shot)
	if not same_scene or _transparency.disabled:
		_retire_transparency_preview()


func _is_simple_png_scene(shot: Dictionary) -> bool:
	var tracks: Array = shot.get("tracks", [])
	# 背景色や解像度を決めたシーンは、黒い下地を省くと背景色や枠の覆いまで消えるので対象外。
	var settings: Dictionary = shot.get("scene_settings", {})
	if tracks.is_empty() or settings.has("background") or settings.has("width") or settings.has("height"):
		return false
	for band: Dictionary in tracks:
		var heading: Dictionary = band.get("heading", {})
		if band.get("kind") not in ["background", "portrait"] or String(band.get("source", "")).get_extension().to_lower() != "png" \
				or band.get("blend", "normal") != "normal" or not band.get("attached_effects", []).is_empty() \
				or not band.get("mask", {}).is_empty() or not band.get("trail", {}).is_empty() \
				or heading.get("light", false) or heading.get("upper", false):
			return false
	return true


func _set_transparency_preview(active: bool) -> void:
	_refresh_transparency_scope(true)
	if _transparency.disabled or not _transparency.visible:
		return
	var stage: Control = board._preview_stage
	if not bool(stage.call(&"set_author_transparency_preview", active)):
		_transparency.set_pressed_no_signal(false)


func _refresh_transparency_after_reparent() -> void:
	_refresh_transparency_scope.call_deferred(true)


func _suspend_transparency_for_reparent() -> void:
	# 停止中のパネル分離でも、再生・履歴の次の通知を待たない。
	_transparency.hide()
	_transparency_owned = false
	_retire_transparency_preview()


func _retire_transparency_preview() -> void:
	_transparency.set_pressed_no_signal(false)
	var stage: Control = board._preview_stage
	if is_instance_valid(stage):
		stage.call(&"set_author_transparency_preview", false)


# 中間点は帯の内側に限られるため、移動可否は両端だけで判定できる。
func sync_sections(at: float) -> void:
	_refresh_transparency_scope()
	range_start.disabled = board.shot.is_empty()
	range_end.disabled = range_start.disabled
	var track: Dictionary = {} if range_start.disabled else board._current()
	var fps: float = board._timeline.FPS
	var frame := Points._frame(at, fps)
	back.disabled = track.is_empty() or frame <= Points._frame(track.start, fps)
	forward.disabled = track.is_empty() or frame >= ceili(float(track.end) * fps - Points.EPS) - 1


# 再生による位置変更はユーザー入力として扱わない。
func sync_time(at: float, duration: float) -> void:
	sync_sections(at)
	stop.disabled = board._play_start < 0.0
	var ticks := floori(at * 100.0 + 0.00001)
	clock.text = "%02d:%02d:%02d.%02d" % [floori(ticks / 360000.0), floori(ticks / 6000.0) % 60, floori(ticks / 100.0) % 60, ticks % 100]
	scrub.set_block_signals(true)
	scrub.max_value = duration
	scrub.set_value_no_signal(at)
	scrub.set_block_signals(false)
