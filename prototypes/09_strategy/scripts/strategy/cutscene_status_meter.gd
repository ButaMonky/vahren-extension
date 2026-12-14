# 下見の時計と再生出力を表示する。出力経路や音量設定には触れない。
extends Control

var board: Variant
var meter := Control.new()
var message := Label.new()
var _font := preload("cutscene_ui_font.gd").regular()
var _player_meter: Control
var left := ""
var right := ""
var _draw_right := false
var peaks := Vector2.ZERO
var _meter_clock := 0.0


# メーターはプレビューと一緒に分離し、情報欄は本体に残す。
func setup(editor: Control, preview: Control) -> void:
	board = editor
	name = &"StoryStatus"
	custom_minimum_size.y = 23
	# 時間軸の上に案内行を挿入すると、マウス直下の段が変わる。
	message.name = &"StoryTrackStatus"
	message.add_theme_font_override("font", _font)
	message.add_theme_font_size_override("font_size", 14)
	message.add_theme_color_override("font_color", Color.WHITE)
	message.clip_text = true
	message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	message.max_lines_visible = 1
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.mouse_filter = MOUSE_FILTER_PASS
	message.hide()
	add_child(message)
	resized.connect(_layout_message)
	message.visibility_changed.connect(_layout_message)
	meter.name = &"StoryAudioMeter"
	meter.custom_minimum_size.x = 17
	meter.draw.connect(_draw_meter)
	meter.mouse_filter = MOUSE_FILTER_IGNORE
	preview.add_child(meter)
	meter.visibility_changed.connect(_monitor)
	meter.resized.connect(meter.queue_redraw)
	_monitor()


# シーン再生と編集プレビューのどちらかが見えている間だけ左右ピークを取得する。
func attach_player_meter(target: Control) -> void:
	_player_meter = target
	target.name = &"StoryPlayerMeter"
	target.custom_minimum_size.x = 18
	target.draw.connect(_draw_player_meter)
	target.visibility_changed.connect(_monitor)
	target.resized.connect(target.queue_redraw)


func _monitor() -> void:
	var active := meter.is_visible_in_tree() or (is_instance_valid(_player_meter) and _player_meter.is_visible_in_tree())
	set_process(active)
	if not active:
		peaks = Vector2.ZERO
	_refresh_meters()


func _refresh_meters() -> void:
	if meter.is_visible_in_tree():
		meter.queue_redraw()
	if is_instance_valid(_player_meter) and _player_meter.is_visible_in_tree():
		_player_meter.queue_redraw()


func _setting(settings: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = settings.get(key)
	if value is String and value.is_valid_float():
		value = value.to_float()
	if (value is float or value is int) and is_finite(value) and value > 0:
		return value
	return fallback


# 左から再生位置・全長・コマ、右から場面・大きさ・時計・サンプルレート。
func sync_time() -> void:
	left = ""
	right = ""
	tooltip_text = ""
	if not board.shot.is_empty():
		# コマ番号はタイムラインの時計、右側は編集中のシーンの設定値。
		var settings: Variant = board.shot.get("scene_settings",{})
		if not settings is Dictionary:
			settings = {}
		var fps: float = board.MARKER_FPS
		var duration: float = board.shot.duration
		var total := maxi(1, ceili(duration * fps - 0.00001))
		var at := mini(total, 1 + floori(board.time * fps + 0.00001))
		left = "%s / %s  |  %d / %d" % [board.Timeline._stamp(board.time), board.Timeline._stamp(duration), at, total]
		var stage: Vector2 = board._canvas.FRAME
		var audio := _setting(settings, "audio", AudioServer.get_mix_rate())
		var rate := _setting(settings, "rate", fps)
		right = "%s   |   %d×%d   |   %sfps   |   %skHz" % [board._scene_title(),
			int(_setting(settings, "width", stage.x)), int(_setting(settings, "height", stage.y)),
			String.num(rate, 3).trim_suffix(".0"), String.num(audio / 1000.0, 3).trim_suffix(".0")]
		var track: Dictionary = board._current()
		if not track.is_empty():
			tooltip_text = board.track_title(track)
	_layout_message()


# 左右の数値の間に収まる幅だけ使う。狭い窓では時刻を優先する。
func _layout_message() -> void:
	var start := ceilf(_font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x) + 16
	var end := size.x - 16 - ceilf(_font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
	var show_right := end >= start and (not message.visible or end - start >= 80)
	message.position = Vector2(start, 0)
	message.size = Vector2(maxf(0, (end if show_right else size.x - 8) - start), size.y)
	_draw_right = show_right
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("304080"))
	draw_string(_font, Vector2(8, 16), left, HORIZONTAL_ALIGNMENT_LEFT, maxf(0, size.x - 16), 14)
	if _draw_right:
		draw_string(_font, Vector2(8, 16), right, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 16, 14)


# 下見の音が出ている間にGodotの最終出力の左右ピークを読み取る。
func _process(delta: float) -> void:
	_meter_clock += delta
	if _meter_clock < 1.0 / 30:
		return
	_meter_clock = 0
	var value := Vector2.ZERO
	if board._playing and not board._canvas._playing.is_empty():
		value.x = _level(AudioServer.get_bus_peak_volume_left_db(0, 0))
		value.y = _level(AudioServer.get_bus_peak_volume_right_db(0, 0))
	if peaks != value:
		peaks = value
		_refresh_meters()


# -60dBから0dBまでの表示領域。
static func _level(db: float) -> float:
	return clampf((db + 60.0) / 60.0, 0.0, 1.0)


# 左右それぞれに緑、黄、赤の順で点灯させる。
func _draw_meter() -> void:
	var height := meter.size.y
	meter.draw_rect(Rect2(Vector2.ZERO, meter.size), Color("202020"))
	for channel in 2:
		var x := 1.0 + channel * 8.0
		var y := height * (1.0 - peaks[channel])
		for zone in [[0.0, 0.05, "510808", "f34949"], [0.05, 0.20, "534400", "f5d83f"], [0.20, 1.0, "063506", "4adb5b"]]:
			var top := height * float(zone[0])
			var bottom := height * float(zone[1])
			meter.draw_rect(Rect2(x, top, 7, bottom - top), Color(zone[2]))
			var lit := maxf(top, y)
			if lit < bottom:
				meter.draw_rect(Rect2(x, lit, 7, bottom - lit), Color(zone[3]))


# シーン再生の左右2列。上から赤、黄、緑の区間を8px刻みで描く。
func _draw_player_meter() -> void:
	var height := _player_meter.size.y
	_player_meter.draw_rect(Rect2(Vector2.ZERO, _player_meter.size), Color("202020"))
	for channel in 2:
		var x := 2 + channel * 8
		var threshold := height * (1.0 - peaks[channel])
		for top in range(0, int(height), 8):
			var bottom := minf(top + 7, height)
			var dark := Color("003800")
			var light := Color("4adb5b")
			if top == 0:
				dark = Color("480000")
				light = Color("f34949")
			elif top < height / 3.0:
				dark = Color("483800")
				light = Color("f5d83f")
			_player_meter.draw_rect(Rect2(x, top, 6, bottom - top), dark)
			var lit := maxf(top, threshold)
			if lit < bottom:
				_player_meter.draw_rect(Rect2(x, lit, 6, bottom - lit), light)
