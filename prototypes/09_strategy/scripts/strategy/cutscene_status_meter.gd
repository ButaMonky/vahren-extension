# 下見の時計と再生出力を表示する。出力経路や音量設定には触れない。
extends Control

var board: Variant
var meter := Control.new()
var _player_meter: Control
var left := ""
var right := ""
var peaks := Vector2.ZERO
var _meter_clock := 0.0


# メーターはプレビューと一緒に分離し、情報欄は本体に残す。
func setup(editor: Control, preview: Control) -> void:
	board = editor
	name = &"StoryStatus"
	custom_minimum_size.y = 23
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


# 左から再生位置・全長・コマ、右から場面・大きさ・時計・サンプルレート。
func sync_time() -> void:
	left = ""
	right = ""
	tooltip_text = ""
	if not board.shot.is_empty():
		var fps: float = board.MARKER_FPS
		var duration: float = board.shot.duration
		var total := maxi(1, ceili(duration * fps - 0.00001))
		var at := mini(total, 1 + floori(board.time * fps + 0.00001))
		left = "%s / %s  |  %d / %d" % [board.Timeline._stamp(board.time), board.Timeline._stamp(duration), at, total]
		var stage: Vector2 = board._canvas.FRAME
		right = "%s   |   %d×%d   |   %dfps   |   %skHz" % [board._scene_title(), int(stage.x), int(stage.y), roundi(fps), String.num(AudioServer.get_mix_rate() / 1000.0, 2)]
		var track: Dictionary = board._current()
		if not track.is_empty():
			tooltip_text = board.track_title(track)
	queue_redraw()


# 時刻を優先し、狭い窓では右側が重ならないようにする。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("304080"))
	var font := preload("cutscene_ui_font.gd").regular()
	var left_width := font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, Vector2(8, 16), left, HORIZONTAL_ALIGNMENT_LEFT, maxf(0, size.x - 16), 14)
	if size.x > left_width + font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 32:
		draw_string(font, Vector2(8, 16), right, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 16, 14)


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
