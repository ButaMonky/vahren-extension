# 戦略画面の左下に出す出来事の記録の板。
# ・「たたむ／広げる」で、最新の1行だけにできる（設定 log_collapsed に覚える）。
# ・しばらく新しい行が無く、マウスも上に無いときは薄くなる（設定 log_fade）。
# ・板と文字はマウスを受けないので、後ろの拠点や道はそのままクリックできる。押せるのはボタンだけ。
extends Control

const FULL_H := 176.0          # 広げたときの高さ
const ONE_H := 34.0            # たたんだときの高さ（1行）
const WIDTH := 760.0
const FADE_AFTER := 6.0        # 新しい行が来てから薄くなるまでの秒数
const FADED_ALPHA := 0.35      # 薄くなったときの濃さ
const FADE_SPEED := 3.0        # 濃さが変わる速さ（1秒あたり）

var collapsed := false
var fade_enabled := true
var lines: Array = []

var _bg := ColorRect.new()
var _label := Label.new()
var _toggle := Button.new()
var _idle := 0.0               # 最後に行が変わってからの秒数
var _screen_h := 1080.0


func _init() -> void:
	name = "StrategyLogPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.color = Color(0, 0, 0, 0.5)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_label.name = "LogText"
	_label.clip_text = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_toggle.name = "LogToggle"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.add_theme_font_size_override("font_size", 15)
	_toggle.pressed.connect(func() -> void: set_collapsed(not collapsed, true))
	add_child(_toggle)


# 文字の飾り（縁取り）と画面の高さを main から受け取って並べる。
func setup(screen_h: float, outline: Callable) -> void:
	_screen_h = screen_h
	outline.call(_label, 17)
	var bridge := get_node_or_null("/root/Bridge")
	if bridge != null:
		collapsed = bool(bridge.setting("log_collapsed", false))
		fade_enabled = bool(bridge.setting("log_fade", true))
	_layout()


func set_lines(new_lines: Array) -> void:
	if new_lines == lines:
		return
	lines = new_lines.duplicate()
	_idle = 0.0
	_show_text()


func set_collapsed(on: bool, remember := false) -> void:
	collapsed = on
	_layout()
	if remember:
		var bridge := get_node_or_null("/root/Bridge")
		if bridge != null:
			bridge.set_setting("log_collapsed", on)


func panel_rect() -> Rect2:
	return Rect2(position, size)


func _layout() -> void:
	var h := ONE_H if collapsed else FULL_H
	position = Vector2(0, _screen_h - h)
	size = Vector2(WIDTH, h)
	_bg.position = Vector2.ZERO
	_bg.size = size
	_label.position = Vector2(10, 4)
	_label.size = Vector2(WIDTH - 110, h - 8)
	_toggle.text = "▴ 広げる" if collapsed else "▾ たたむ"
	_toggle.tooltip_text = "記録を全部見る" if collapsed else "記録を最新の1行だけにする"
	_toggle.position = Vector2(WIDTH - 96, 4)
	_toggle.size = Vector2(90, 26)
	_show_text()


func _show_text() -> void:
	if collapsed:
		_label.text = String(lines[-1]) if not lines.is_empty() else ""
	else:
		_label.text = "\n".join(lines)


func _process(delta: float) -> void:
	_idle += delta
	var target := 1.0
	if fade_enabled and _idle >= FADE_AFTER and not _mouse_over():
		target = FADED_ALPHA
	modulate.a = move_toward(modulate.a, target, FADE_SPEED * delta)


func _mouse_over() -> bool:
	if not is_inside_tree():
		return false
	return panel_rect().has_point(get_viewport().get_mouse_position())
