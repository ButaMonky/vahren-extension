# プレビューを別窓へ出すときも映像と一緒に移動する再生操作列。
extends HFlowContainer

var board: Variant
var scrub := HSlider.new()
var clock := Label.new()
var play: Button
var previous: Button
var next: Button
var back: Button
var forward: Button


# 時刻とシークの右に、実機の順でボタンを配置する。
func setup(editor: Control) -> void:
	board = editor
	name = &"StoryPreviewTransport"
	add_theme_constant_override("h_separation", 3)
	add_theme_constant_override("v_separation", 1)
	clock.add_theme_font_size_override("font_size", 13)
	clock.custom_minimum_size.x = 88
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(clock)
	scrub.name = &"StoryPreviewScrub"
	scrub.step = 0.0
	scrub.custom_minimum_size = Vector2(90, 28)
	scrub.size_flags_horizontal = SIZE_EXPAND_FILL
	scrub.value_changed.connect(_seek)
	add_child(scrub)
	play = _key("▶", "再生", board._toggle)
	play.custom_minimum_size.x = 44
	play.add_theme_font_size_override("font_size", 12)
	_key("■", "停止して先頭へ", _stop).name = &"StoryPreviewStop"
	previous = _key("◀Ⅰ", "前のコマ", board._step_timeline_frame.bind(-1))
	previous.name = &"StoryFramePrevious"
	next = _key("Ⅰ▶", "次のコマ", board._step_timeline_frame.bind(1))
	next.name = &"StoryFrameNext"
	back = _key("≪", "前の目印", board._jump_marker.bind(-1))
	forward = _key("≫", "次の目印", board._jump_marker.bind(1))
	_key("Ⅰ◀", "最初へ", board.seek.bind(0.0))
	_key("▶Ⅰ", "最後へ", _end).name = &"StoryPreviewEnd"
	_key("♪", "音量", Callable())
	_key("⊕", "拡大表示", Callable())


# 操作できないものは無効表示にする。
func _key(symbol: String, hint: String, action: Callable) -> Button:
	var key := Button.new()
	key.text = symbol
	key.tooltip_text = hint
	key.custom_minimum_size = Vector2(28, 28)
	key.add_theme_font_size_override("font_size", 14)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("606060")
	box.border_color = Color("a0a0a0")
	box.set_border_width_all(1)
	key.add_theme_stylebox_override("normal", box)
	key.disabled = not action.is_valid()
	if not key.disabled:
		key.pressed.connect(action)
	add_child(key)
	return key


# シーク中に再生時計が位置を戻さないようにする。
func _seek(at: float) -> void:
	if not board.shot.is_empty():
		board.pause()
		board.seek(at)


# シーン再生と同じく停止では位置も戻す。
func _stop() -> void:
	if not board.shot.is_empty():
		board.pause()
		board.seek(0.0)


# 再生時間の変更を反映した末尾へ移る。
func _end() -> void:
	board.seek(float(board.shot.get("duration", 0.0)))


# 再生による位置変更はユーザー入力として扱わない。
func sync_time(at: float, duration: float) -> void:
	var ticks := floori(at * 100.0 + 0.00001)
	clock.text = " %02d:%02d:%02d.%02d" % [floori(ticks / 360000.0), floori(ticks / 6000.0) % 60, floori(ticks / 100.0) % 60, ticks % 100]
	scrub.set_block_signals(true)
	scrub.max_value = duration
	scrub.set_value_no_signal(at)
	scrub.set_block_signals(false)
