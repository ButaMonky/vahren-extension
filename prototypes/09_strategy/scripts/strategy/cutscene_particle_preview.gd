# 一件の粒子設定だけを通常の演出キャンバスに渡し、自分の再生位置で下見する。
extends VBoxContainer

const Cuts := preload("cutscene_sample.gd")
const Canvas := preload("cutscene_canvas.gd")
const MAGNIFICATION := 1.8
const Bursts := preload("cutscene_particle_bursts.gd")
enum Playback { STOPPED, ONCE, LOOP }

var _canvas: Canvas
var _cursor: HSlider
var _clock: Label
var _play: Button
var _loop: Button
var _stop: Button
var _span := 0.0
var _time := 0.0
var _mode := Playback.STOPPED


func _ready() -> void:
	name = &"ParticlePresetPreview"
	var label := Label.new()
	label.text = "粒子の下見（表示1.8倍）"
	add_child(label)
	_canvas = Canvas.new()
	_canvas.name = &"ParticlePresetPreviewCanvas"
	_canvas.custom_minimum_size = Vector2(390, 230)
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_canvas)
	var middle := Cuts.STAGE_SIZE * 0.5
	_canvas.set_camera_overview(Transform2D(Vector2.RIGHT * MAGNIFICATION, Vector2.DOWN * MAGNIFICATION,
		middle * (1.0 - MAGNIFICATION)))
	_canvas.present({})
	var range := HBoxContainer.new()
	add_child(range)
	_cursor = HSlider.new()
	_cursor.name = &"ParticlePresetPreviewTime"
	_cursor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cursor.step = 0.001
	_cursor.scrollable = false
	_cursor.tooltip_text = "指定の時刻の下見で停止します。"
	_cursor.value_changed.connect(_scrub)
	range.add_child(_cursor)
	_clock = Label.new()
	_clock.name = &"ParticlePresetPreviewClock"
	range.add_child(_clock)
	var actions := HBoxContainer.new()
	add_child(actions)
	_play = _button(actions, &"ParticlePresetPlayOnce", "1回再生", play_once)
	_loop = _button(actions, &"ParticlePresetPlayLoop", "ループ再生", play_loop)
	_stop = _button(actions, &"ParticlePresetStop", "停止", stop)
	stop()
	_update_controls()


# 選んだ設定を複製する。位置は下見の中央に揃え、保存済みの設定は変えない。
func select_preset(preset: Dictionary) -> void:
	stop()
	_span = 0.0 if preset.is_empty() else float(preset.span)
	_cursor.max_value = _span
	_canvas.present(preview_shot(preset))
	_seek(minf(_span * 0.26, 0.38))
	_update_controls()


# 一覧と右側の下見は、同じ表示用の帯を通常の演出キャンバスへ渡す。
static func preview_shot(preset: Dictionary) -> Dictionary:
	if preset.is_empty():
		return {}
	var span := float(preset.span)
	var track := {"id": "preset_preview", "kind": Cuts.PARTICLE, "start": 0.0, "end": span,
		"emitter": preset.emitter.duplicate(true), "properties": preset.properties.duplicate(true),
		"keys": preset.keys.duplicate(true)}
	track.properties.x = Cuts.STAGE_SIZE.x * 0.5
	track.properties.y = Cuts.STAGE_SIZE.y * 0.5 + 95.0
	return {"duration": span, "tracks": [track]}


# 一斉発生だけの設定は、最初の粒が出た後を小さな絵にする。
static func thumbnail_time(preset: Dictionary) -> float:
	var span := float(preset.span)
	var emitter: Dictionary = preset.emitter
	var at := minf(span * 0.26, 0.38)
	var bursts: Array = emitter.get("bursts", [])
	if not emitter.get("continuous", true) and not bursts.is_empty():
		var first := float(bursts[0][0]) / Bursts.FPS
		at = first + minf(minf(float(emitter.lifetime) * 0.4, 0.28), maxf(0, span - first) * 0.5)
	return clampf(at, 0.0, span)


func play_once() -> void:
	_begin(Playback.ONCE)


func play_loop() -> void:
	_begin(Playback.LOOP)


func stop() -> void:
	_mode = Playback.STOPPED
	set_process(false)
	_update_controls()


# 再生モードを変更すると常に同じ発生時刻から比較を始められる。
func _begin(mode: Playback) -> void:
	if _span <= 0.0:
		return
	_mode = mode
	_seek(0.0)
	set_process(true)
	_update_controls()


func _scrub(at: float) -> void:
	stop()
	_seek(at)


func _seek(at: float) -> void:
	_time = clampf(at, 0.0, _span)
	_cursor.set_value_no_signal(_time)
	_clock.text = "%.2f / %.2f 秒" % [_time, _span]
	_canvas.seek(_time)


func _process(delta: float) -> void:
	var next := _time + delta
	if _mode == Playback.LOOP:
		_seek(fposmod(next, _span))
	elif next >= _span:
		_seek(_span)
		stop()
	else:
		_seek(next)


func _update_controls() -> void:
	_play.disabled = _span <= 0.0 or _mode == Playback.ONCE
	_loop.disabled = _span <= 0.0 or _mode == Playback.LOOP
	_stop.disabled = _mode == Playback.STOPPED
	_cursor.editable = _span > 0.0


func _button(parent: HBoxContainer, id: StringName, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.pressed.connect(action)
	parent.add_child(button)
	return button
