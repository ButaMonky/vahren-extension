# プレビューを別窓へ出すときも映像と一緒に移動する再生操作列。
extends HFlowContainer

var board: Variant
var scrub := HSlider.new()
var clock := Label.new()
var play: Button
var stop: Button
var previous: Button
var next: Button
var back: Button
var forward: Button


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
	_setup_scrub()
	scrub.item_rect_changed.connect(queue_redraw)
	scrub.size_flags_horizontal = SIZE_EXPAND_FILL
	scrub.value_changed.connect(_seek)
	add_child(scrub)
	play = _key("▶", "再生", board._toggle)
	stop = _key("■", "停止して再生開始位置へ", _stop)
	stop.name = &"StoryPreviewStop"
	stop.disabled = true
	previous = _key("◀Ⅰ", "前のコマ", board._step_timeline_frame.bind(-1))
	previous.name = &"StoryFramePrevious"
	next = _key("Ⅰ▶", "次のコマ", board._step_timeline_frame.bind(1))
	next.name = &"StoryFrameNext"
	back = _key("≪", "前の目印", board._jump_marker.bind(-1))
	forward = _key("≫", "次の目印", board._jump_marker.bind(1))
	_key("Ⅰ◀", "最初へ", board.seek_display.bind(0.0))
	_key("▶Ⅰ", "最後へ", _end).name = &"StoryPreviewEnd"
	_key("♪", "音量", Callable())
	_key("⊕", "拡大表示", Callable())


# 操作できないものは無効表示にする。
func _key(symbol: String, hint: String, action: Callable) -> Button:
	var key := Button.new()
	key.text = symbol
	key.tooltip_text = hint
	key.custom_minimum_size = Vector2(28, 28)
	key.size_flags_vertical = SIZE_SHRINK_CENTER
	key.clip_text = true
	key.add_theme_font_size_override("font_size", 8)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color", "font_focus_color"]:
		key.add_theme_color_override(state, Color.TRANSPARENT)
	key.draw.connect(_draw_key.bind(key))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("606060")
	box.border_color = Color("909090")
	box.set_border_width_all(2)
	if symbol in ["♪", "⊕"]:
		key.custom_minimum_size.x = 22
		key.flat = true
	for state in ["normal", "hover", "pressed", "disabled"]:
		var face := box.duplicate() as StyleBoxFlat
		if state == "hover":
			face.bg_color = Color("787878")
		elif state in ["pressed", "disabled"]:
			face.bg_color = Color("404040")
		key.add_theme_stylebox_override(state, face)
	key.disabled = not action.is_valid()
	if not key.disabled:
		key.pressed.connect(action)
	add_child(key)
	return key


# フォントに依存しないコマ移動・目印・端への移動の記号。
func _draw_key(key: Button) -> void:
	var ink := Color("808080") if key.disabled else Color.WHITE
	var center := (key.size / 2).floor()
	var sign_x := -1 if key.text in ["◀Ⅰ", "≪", "Ⅰ◀"] else 1
	var tip := Vector2(sign_x, 0)
	match key.text:
		"続ける":
			key.draw_string(key.get_theme_font("font"), Vector2(0, center.y + 3), key.text, HORIZONTAL_ALIGNMENT_CENTER, key.size.x, 8, ink)
		"■":
			key.draw_rect(Rect2(center - Vector2(7, 7), Vector2(14, 14)), ink)
		"Ⅱ":
			for x in [-6, 2]:
				key.draw_rect(Rect2(center + Vector2(x, -7), Vector2(4, 14)), ink)
		"≪", "≫":
			for x in [-4, 3]:
				var p: Vector2 = center + tip * x
				key.draw_polyline(PackedVector2Array([p - tip * 3 + Vector2.UP * 7, p + tip * 3, p - tip * 3 + Vector2.DOWN * 7]), ink, 3, true)
		"Ⅰ◀", "▶Ⅰ":
			key.draw_line(center - tip * 8, center + tip * 6, ink, 3)
			key.draw_line(center + tip * 8 + Vector2.UP * 8, center + tip * 8 + Vector2.DOWN * 8, ink, 2)
			_triangle(key, center + tip, tip, 4, ink)
		"♪":
			key.draw_rect(Rect2(center + Vector2(-7, -3), Vector2(4, 6)), ink)
			_triangle(key, center - tip, -tip, 3, ink)
			for radius in [4, 7]:
				key.draw_arc(center, radius, -0.8, 0.8, 12, ink, 1.5, true)
		"⊕":
			var p := center - Vector2(2, 2)
			key.draw_arc(p, 5, 0, TAU, 24, ink, 1.5, true)
			key.draw_line(p + Vector2(4, 4), p + Vector2(9, 9), ink, 2, true)
			key.draw_line(p - tip * 3, p + tip * 3, ink)
			key.draw_line(p + Vector2.UP * 3, p + Vector2.DOWN * 3, ink)
		"◀Ⅰ", "Ⅰ▶":
			var bar := center - tip * 7
			key.draw_line(bar + Vector2.UP * 7, bar + Vector2.DOWN * 7, ink, 2)
			_triangle(key, center + tip * 2, tip, 5, ink)
		_:
			_triangle(key, center, tip, 6, ink)


# 方向と幅を変えて三角形を共用する。
func _triangle(key: Button, center: Vector2, direction: Vector2, half: int, ink: Color) -> void:
	var base := center - direction * half
	key.draw_colored_polygon(PackedVector2Array([base + Vector2.UP * 8, center + direction * half, base + Vector2.DOWN * 8]), ink)


# つまみの中心を現在時刻に合わせ、背景の中央に6pxの溝を描く。
func _setup_scrub() -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("484848")
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	for state in ["slider", "grabber_area", "grabber_area_highlight"]:
		scrub.add_theme_stylebox_override(state, track)
	for state in ["grabber", "grabber_highlight"]:
		var thumb := GradientTexture2D.new()
		thumb.width = 12
		thumb.height = 32
		thumb.gradient = Gradient.new()
		var fill := Color("606060") if state == "grabber" else Color("909090")
		thumb.gradient.colors = PackedColorArray([fill, fill])
		scrub.add_theme_icon_override(state, thumb)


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


# 再生時間の変更を反映した末尾へ移る。
func _end() -> void:
	board.seek_display(float(board.shot.get("duration", 0.0)))


# 再生による位置変更はユーザー入力として扱わない。
func sync_time(at: float, duration: float) -> void:
	stop.disabled = board._play_start < 0.0
	var ticks := floori(at * 100.0 + 0.00001)
	clock.text = "%02d:%02d:%02d.%02d" % [floori(ticks / 360000.0), floori(ticks / 6000.0) % 60, floori(ticks / 100.0) % 60, ticks % 100]
	scrub.set_block_signals(true)
	scrub.max_value = duration
	scrub.set_value_no_signal(at)
	scrub.set_block_signals(false)
