# 原作式の技の再生の絵（#1497 段階7）。classic_skill_playback.gd の記録を、上から見た小さな戦場に描く。
# 撃ち手は青、的は赤、弾は部品ごとの色の四角（幅・高さは原作の px を 32px＝1マスで縮める）。
extends Control

const TICK_RATE := 30.0
const COLORS := [Color(1.0, 0.85, 0.3), Color(0.4, 0.9, 1.0), Color(1.0, 0.5, 0.8), Color(0.6, 1.0, 0.5),
	Color(1.0, 0.6, 0.3), Color(0.8, 0.7, 1.0)]

# 押されたときに記録を作る関数（RefCounted の classic_skill_playback を返す）。
var rebuild: Callable
var frame := 0
var playing := false
# ゆっくり再生（4分の1の速さ）。原作式の弾は速いので、動きを目で追うときに使う。
var slow := false
var play_button: Button
var seek: HSlider
var info: Label
var _playback: RefCounted
var _clock := 0.0


func _ready() -> void:
	clip_contents = true
	set_process(false)


# 再生のボタン・刻みの位置・説明を parent に足す。
func add_controls(parent: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	play_button = Button.new()
	play_button.name = "ClassicPlay"
	play_button.text = "再生"
	play_button.pressed.connect(toggle)
	row.add_child(play_button)
	seek = HSlider.new()
	seek.name = "ClassicSeek"
	seek.min_value = 0
	seek.max_value = 1
	seek.step = 1
	seek.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seek.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seek.value_changed.connect(func(value: float):
		if ensure():
			show_frame(int(value)))
	row.add_child(seek)
	var slow_box := CheckBox.new()
	slow_box.name = "ClassicSlow"
	slow_box.text = "ゆっくり"
	slow_box.tooltip_text = "4分の1の速さで再生します"
	slow_box.toggled.connect(func(on: bool): slow = on)
	row.add_child(slow_box)
	info = Label.new()
	info.name = "ClassicPlaybackInfo"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = custom_minimum_size.x
	info.text = "「再生」を押すと、技を1回使ったときの弾の動きを見られます。"
	parent.add_child(info)


# 技を直したら記録を捨てる（次に再生するときに作り直す）。
func mark_stale() -> void:
	_playback = null
	playing = false
	set_process(false)
	if play_button != null:
		play_button.text = "再生"
	queue_redraw()


# 記録が無ければ作る。再生できないときは説明を出して false。
func ensure() -> bool:
	if _playback == null and rebuild.is_valid():
		_playback = rebuild.call()
		if seek != null:
			seek.set_value_no_signal(0)
			seek.max_value = maxi(1, _playback.frames.size() - 1) if _playback.problem.is_empty() else 1
	if _playback == null:
		return false
	if not _playback.problem.is_empty():
		if info != null:
			info.text = _playback.problem
		return false
	return true


func toggle() -> void:
	if playing:
		playing = false
		set_process(false)
		play_button.text = "再生"
		return
	if not ensure():
		return
	if frame >= _playback.frames.size() - 1:
		frame = 0
	playing = true
	_clock = 0.0
	set_process(true)
	play_button.text = "止める"
	show_frame(frame)


func _process(delta: float) -> void:
	_clock += delta * (0.25 if slow else 1.0)
	var steps := floori(_clock * TICK_RATE)
	if steps <= 0:
		return
	_clock -= steps / TICK_RATE
	var next := frame + steps
	if next >= _playback.frames.size() - 1:
		next = _playback.frames.size() - 1
		playing = false
		set_process(false)
		play_button.text = "再生"
	show_frame(next)


func show_frame(index: int) -> void:
	if _playback == null or _playback.frames.is_empty():
		return
	frame = clampi(index, 0, _playback.frames.size() - 1)
	if seek != null:
		seek.set_value_no_signal(frame)
	if info != null:
		var shots: PackedFloat32Array = _playback.frames[frame]
		info.text = "%.2f 秒　見えている弾 %d　当たり %d 回（ここまで）" % [
			(frame + 1) / TICK_RATE, shots.size() / 8, _playback.hits[frame]]
	queue_redraw()


func current() -> RefCounted:
	return _playback


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.14, 0.12))
	if _playback == null or not _playback.problem.is_empty() or _playback.board == Vector2i.ZERO:
		return
	var board: Vector2 = Vector2(_playback.board)
	var scale_px := minf(size.x / board.x, size.y / board.y)
	var offset := (size - board * scale_px) * 0.5
	var to_screen := func(tile: Vector2) -> Vector2: return offset + tile * scale_px
	draw_rect(Rect2(offset, board * scale_px), Color(0.2, 0.26, 0.2))
	draw_circle(to_screen.call(_playback.caster), maxf(3.0, 0.3 * scale_px), Color(0.4, 0.6, 1.0))
	draw_circle(to_screen.call(_playback.target), maxf(3.0, 0.3 * scale_px), Color(1.0, 0.35, 0.3))
	if _playback.frames.is_empty():
		return
	var shots: PackedFloat32Array = _playback.frames[frame]
	var font := get_theme_default_font()
	for k in range(0, shots.size(), 8):
		var part := int(shots[k])
		var center: Vector2 = to_screen.call(Vector2(shots[k + 1], shots[k + 2]))
		var dir := Vector2(shots[k + 3], shots[k + 4])
		var half := Vector2(maxf(2.0, shots[k + 5] / 32.0 * scale_px), maxf(2.0, shots[k + 6] / 32.0 * scale_px)) * 0.5
		var color: Color = COLORS[part % COLORS.size()]
		draw_set_transform(center, dir.angle() if dir.length_squared() > 0.0001 else 0.0)
		draw_rect(Rect2(-half, half * 2.0), Color(color, 0.45))
		draw_rect(Rect2(-half, half * 2.0), color, false, 1.0)
		draw_set_transform(Vector2.ZERO)
		if font != null and k < 8 * 6:
			draw_string(font, center + Vector2(half.x + 2, -half.y), _playback.part_label(part),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)
