# レイヤー設定。設定対象の追従と鍵は時間軸に接続する。
# 補正欄の値（X・Y・音量・左右）は作品の shot.layer_settings に書き、プレビューとゲームの再生に効かせる。
extends VBoxContainer

const TrackBar := preload("res://scripts/strategy/cutscene_track_bar.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
const DEFAULTS := {"X": 0.0, "Y": 0.0, "音量": 100.0, "左右": 0.0}
# 欄の名前と作品に書く項目の対応。
const KEYS := {"X": "x", "Y": "y", "音量": "volume", "左右": "pan"}

const Ui := preload("cutscene_ui_font.gd")


# 段補正は時間変化の両端や現在値の縦線を描かない。
class LayerValue extends TrackBar:
	static var digits_font: SystemFont

	func _init() -> void:
		inspector_row = true
		if digits_font == null:
			digits_font = SystemFont.new()
			digits_font.font_names = PackedStringArray(["Consolas", "monospace"])

	func _number_bounds() -> Rect2:
		var width := minf(bar.size.x, digits_font.get_string_size(_display_number(), 0, -1, 13).x + 6)
		return Rect2((bar.size.x - width) * 0.5, 0, width, bar.size.y)

	func _draw_bar() -> void:
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color("606060"))
		bar.draw_string(digits_font, Vector2(0, 15), _display_number(), HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 13)


var board: Variant
var target := 1
var follow := false
var _title := Label.new()
var _lock := Button.new()
var _fields := {}
var _owner_shot := {}
var _member := -1


# 実機の見出しと描画・音声の二つの区分を作る。
func setup(editor: Control) -> void:
	board = editor
	add_theme_constant_override("separation", 0)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 24
	header.add_theme_constant_override("separation", 0)
	add_child(header)
	var icon := Control.new()
	icon.custom_minimum_size.x = 24
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.draw.connect(func():
		for i in 3:
			var box := Rect2(5 + i * 2, 6 + i * 2, 8, 8)
			icon.draw_rect(box, Color.WHITE)
			icon.draw_rect(box, Color("393939"), false))
	header.add_child(icon)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.add_theme_font_override("font", Ui.regular())
	_title.add_theme_font_size_override("font_size", 13)
	header.add_child(_title)
	_lock.flat = true
	_lock.custom_minimum_size.x = 22
	_lock.tooltip_text = "レイヤーのロック"
	_lock.pressed.connect(_toggle_lock)
	_lock.draw.connect(_draw_lock)
	header.add_child(_lock)
	var close := Button.new()
	close.flat = true
	close.custom_minimum_size.x = 24
	close.tooltip_text = "閉じる"
	close.draw.connect(func():
		for dy in [-4, 4]:
			close.draw_line(Vector2(7, 12 - dy), Vector2(15, 12 + dy), Color.WHITE, 2.5, true))
	close.pressed.connect(func(): board._panel_layout._set_open.call_deferred("layer", false))
	header.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(154, 52)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	scroll.add_child(margin)
	var fields := VBoxContainer.new()
	fields.add_theme_constant_override("separation", 2)
	margin.add_child(fields)
	for prop: String in DEFAULTS:
		if prop in ["X", "音量"]:
			var section := Label.new()
			section.text = "描画" if prop == "X" else "音声"
			section.add_theme_font_override("font", Ui.regular())
			section.add_theme_font_size_override("font_size", 10)
			var indent := StyleBoxEmpty.new()
			indent.content_margin_left = 24
			section.add_theme_stylebox_override("normal", indent)
			section.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			section.custom_minimum_size.y = 22
			section.draw.connect(func(): section.draw_circle(Vector2(11, 11), 3.5, Color("606060"), true, -1, true))
			fields.add_child(section)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		fields.add_child(row)
		var label := Label.new()
		label.text = prop
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size = Vector2(96, 22)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", Ui.regular())
		label.add_theme_font_size_override("font_size", 13)
		var face := StyleBoxFlat.new()
		face.bg_color = Color("484848")
		label.add_theme_stylebox_override("normal", face)
		# 共通数値欄に項目名を取り込ませず、常に独立した列として表示する。
		var column := MarginContainer.new()
		column.add_theme_constant_override("margin_right", 6)
		column.add_child(label)
		row.add_child(column)
		var slider := LayerValue.new()
		slider.digits = 0 if prop in ["X", "Y"] else 1
		slider.min_value = 0 if prop == "音量" else (-100 if prop == "左右" else -2000)
		slider.max_value = 100 if prop == "左右" else (500 if prop == "音量" else 2000)
		slider.step = 1.0 if prop in ["X", "Y"] else 0.1
		slider.value = DEFAULTS[prop]
		slider.value_changed.connect(_change.bind(prop))
		# つまみのドラッグは押してから離すまでを1回の操作として履歴に置く。
		slider.bar.gui_input.connect(_pointer_input.bind(slider))
		row.add_child(slider)
		_fields[prop] = slider
	visibility_changed.connect(sync_target)
	sync_target()


# パネル全体の地色と境界線を描く。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("393939"))
	draw_line(Vector2(0, 24), Vector2(size.x, 24), Color("202020"), 2)


# 見出しの鍵の開閉を示す。
func _draw_lock() -> void:
	var center := _lock.size / 2
	var ink := Color.WHITE if _lock.button_pressed else Color("999999")
	if not _lock.disabled and not _lock.button_pressed:
		# 解錠だけ輪を小さくし、右端を本体につながない。
		_lock.draw_rect(Rect2(center + Vector2(-5, -3), Vector2(10, 8)), ink)
		_lock.draw_arc(center + Vector2(-0.25, -4), 3.25, PI, deg_to_rad(338.0), 12, ink, 1.5, true)
		_lock.draw_line(center + Vector2(-3.5, -4), center + Vector2(-3.5, -2.8), ink, 1.5, true)
		_lock.draw_circle(center + Vector2(0, 1), 1.5, Color("393939"))
		return
	_lock.draw_rect(Rect2(center + Vector2(-5, -1), Vector2(10, 8)), ink)
	_lock.draw_arc(center + Vector2(0 if _lock.button_pressed else 3, -1), 4, PI, TAU, 10, ink, 2)
	_lock.draw_circle(center + Vector2(0, 3), 1.5, Color("393939"))


# 段ごとの値を作品に書き、プレビューを描き直す。
func _change(value: float, prop: String) -> void:
	if board.shot.is_empty():
		return
	var before: Dictionary = board._edit_view()
	var key: String = KEYS[prop]
	if is_equal_approx(float(Layers.settings(board.shot, target)[key]), value):
		return
	Layers.set_setting(board.shot, target, key, value)
	board._changed("レイヤー設定", before)


func _pointer_input(event: InputEvent, slider: Control) -> void:
	board._pointer_edit_input(event, slider)


# 作品の値を欄の名前で読む。
func values_of(layer: int) -> Dictionary:
	var stored := Layers.settings(board.shot, layer) if not board.shot.is_empty() else Layers.SETTING_DEFAULTS
	var result := {}
	for prop: String in KEYS:
		result[prop] = float(stored[KEYS[prop]])
	return result


# 別の場面の調整値を引き継がず、選択追従が有効な場合だけ段を切り替える。
func show_layer(layer: int) -> void:
	# 裏タブなら通常のタブ切替を使い、時間軸のフォーカスを配置の作り直しで失わない。
	var group: Dictionary = board._panel_layout._group_of("layer")
	var tab: Button
	if not group.is_empty() and group.active != "layer":
		tab = get_parent().find_child("StoryTab_layer", true, false) as Button
	if tab:
		tab.pressed.emit()
	else:
		board._panel_layout._set_open("layer", true)
	target = layer
	sync_target(true)


func sync_target(explicit := false) -> void:
	if not is_same(_owner_shot, board.shot):
		_owner_shot = board.shot
		target = 1
	if not is_visible_in_tree():
		return
	var current: Dictionary = {} if board.shot.is_empty() else board._current()
	if not explicit and follow and board._layer_cursor > 0:
		target = board._layer_cursor
	elif not explicit and follow and not current.is_empty():
		target = Layers.of(board.shot, current)
	_member = board._layer_member(target)
	var caption := Layers.title(board.shot, target)
	_title.text = caption
	board._panel_layout.set_window_title("layer", caption)
	_lock.disabled = board.shot.is_empty()
	_lock.toggle_mode = true
	_lock.set_pressed_no_signal(board._layer_is_locked(target))
	_lock.queue_redraw()
	var values := values_of(target)
	for prop: String in _fields:
		var slider: TrackBar = _fields[prop]
		slider.set_value_no_signal(values[prop])
		slider.bar.queue_redraw()


# 段全体の鍵を時間軸と同じ処理で変更する。
func _toggle_lock() -> void:
	board._layer_action(_member, 3, target)


# 実機の右クリックメニューと共通の配置メニューを並べる。
func open_context() -> void:
	var menu := PopupMenu.new()
	menu.name = &"StoryLayerPanelMenu"
	var options := PopupMenu.new()
	options.add_check_item("レイヤー選択時に設定対象レイヤーを変更", 0)
	options.set_item_checked(0, follow)
	options.id_pressed.connect(_toggle_follow)
	menu.add_submenu_node_item("オプション", options)
	board._panel_layout.append_menu(menu, "layer")
	board._panel_layout._show_popup(menu, "layer")


# 追従を切った場合は現在の対象を保持する。
func _toggle_follow(_id: int) -> void:
	follow = not follow
	sync_target()


# 選択段を切り替えず、空き段も設定欄と同じ精度で表示する。
func correction_hint(layer: int) -> String:
	var values := values_of(layer)
	return "X: %d　Y: %d　音量: %.1f　左右: %.1f" % [values.X, values.Y, values["音量"], values["左右"]]
