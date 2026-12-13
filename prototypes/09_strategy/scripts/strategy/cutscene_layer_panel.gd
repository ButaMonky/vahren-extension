# レイヤー設定。設定対象の追従と鍵は時間軸に接続する。
# 補正欄の値は編集画面の中だけで保持し、作品には書き込まない。
extends VBoxContainer

const TrackBar := preload("res://scripts/strategy/cutscene_track_bar.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
const DEFAULTS := {"X": 0.0, "Y": 0.0, "音量": 100.0, "左右": 0.0}

var board: Variant
var target := 1
var follow := false
var _title := Label.new()
var _lock := Button.new()
var _fields := {}
var _values := {}
var _owner_shot := {}
var _member := -1


# 実機の見出しと描画・音声の二つの区分を作る。
func setup(editor: Control) -> void:
	board = editor
	add_theme_constant_override("separation", 1)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 23
	header.add_theme_constant_override("separation", 0)
	add_child(header)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.add_theme_font_size_override("font_size", 12)
	header.add_child(_title)
	_lock.flat = true
	_lock.custom_minimum_size.x = 22
	_lock.pressed.connect(_toggle_lock)
	_lock.draw.connect(_draw_lock)
	header.add_child(_lock)
	var close := Button.new()
	close.flat = true
	close.text = "×"
	close.add_theme_font_size_override("font_size", 12)
	close.pressed.connect(func(): board._panel_layout._set_open.call_deferred("layer", false))
	header.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(154, 52)
	add_child(scroll)
	var fields := VBoxContainer.new()
	fields.add_theme_constant_override("separation", 1)
	fields.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(fields)
	for prop: String in DEFAULTS:
		if prop in ["X", "音量"]:
			var section := Label.new()
			section.text = "  ●   " + ("描画" if prop == "X" else "音声")
			section.add_theme_font_size_override("font_size", 11)
			section.custom_minimum_size.y = 23
			fields.add_child(section)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		fields.add_child(row)
		var label := Label.new()
		label.text = prop
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.x = 96
		label.add_theme_font_size_override("font_size", 12)
		var face := StyleBoxFlat.new()
		face.bg_color = Color("484848")
		label.add_theme_stylebox_override("normal", face)
		# 共通数値欄に項目名を取り込ませず、常に独立した列として表示する。
		var column := MarginContainer.new()
		column.add_child(label)
		row.add_child(column)
		var slider := TrackBar.new()
		slider.min_value = 0 if prop == "音量" else (-100 if prop == "左右" else -2000)
		slider.max_value = 100 if prop == "左右" else (500 if prop == "音量" else 2000)
		slider.step = 1.0 if prop in ["X", "Y"] else 0.1
		slider.value = DEFAULTS[prop]
		slider.value_changed.connect(_change.bind(prop))
		row.add_child(slider)
		_fields[prop] = slider
	visibility_changed.connect(sync_target)
	sync_target()


# パネル全体の地色と境界線を描く。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("393939"))
	draw_line(Vector2(0, 23), Vector2(size.x, 23), Color("202020"))


# 見出しの鍵の開閉を示す。
func _draw_lock() -> void:
	var center := _lock.size / 2
	var ink := Color.WHITE if _lock.button_pressed else Color("999999")
	_lock.draw_rect(Rect2(center + Vector2(-5, -1), Vector2(10, 8)), ink)
	_lock.draw_arc(center + Vector2(0 if _lock.button_pressed else 3, -1), 4, PI, TAU, 10, ink, 2)


# 同じ場面を開いている間は段ごとに入力値を分ける。
func _change(value: float, prop: String) -> void:
	if not _values.has(target):
		_values[target] = DEFAULTS.duplicate()
	_values[target][prop] = value


# 別の場面の調整値を引き継がず、選択追従が有効な場合だけ段を切り替える。
func show_layer(layer: int) -> void:
	board._panel_layout._set_open("layer", true)
	target = layer
	sync_target(true)


func sync_target(explicit := false) -> void:
	if not is_same(_owner_shot, board.shot):
		_owner_shot = board.shot
		_values.clear()
		target = 1
	if not is_visible_in_tree():
		return
	var current: Dictionary = {} if board.shot.is_empty() else board._current()
	if not explicit and follow and not current.is_empty():
		target = Layers.of(board.shot, current)
	_member = -1
	var tracks: Array = board.shot.get("tracks", [])
	for i in tracks.size():
		if Layers.of(board.shot, tracks[i]) == target:
			if _member < 0 or tracks[i].get("locked", false):
				_member = i
	_title.text = "  ▣  " + Layers.title(board.shot, target)
	_lock.disabled = _member < 0
	_lock.toggle_mode = true
	_lock.set_pressed_no_signal(_member >= 0 and tracks[_member].get("locked", false))
	_lock.queue_redraw()
	for prop: String in _fields:
		var slider: TrackBar = _fields[prop]
		slider.set_value_no_signal(_values.get(target, DEFAULTS)[prop])
		slider.bar.queue_redraw()


# 段全体の鍵を時間軸と同じ処理で変更する。
func _toggle_lock() -> void:
	if _member >= 0:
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
