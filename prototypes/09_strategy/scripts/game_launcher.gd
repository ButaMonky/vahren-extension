# 選んだゲームの絵を見ながら、起動か制作ツールを選ぶ。
extends Control

const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const Registration := preload("res://scripts/strategy/game_registration_editor.gd")
const StrategyScene := "res://scenes/strategy.tscn"
const ACCENT := Color("#efd189")
const TEXT := Color("#f6f2e8")
const SECONDARY := Color("#d0dce2")

var _games: Array[Dictionary]
var _selected := ""
var _choices := ButtonGroup.new()
var _game_rows := VBoxContainer.new()
var _backdrop := TextureRect.new()
var _title := Label.new()
var _description := Label.new()
var _location := Label.new()
var _clock := Label.new()
var _status := Label.new()
var _launch: Button
var _fade: Tween
var _loading := false


func _ready() -> void:
	var text_font := SystemFont.new()
	text_font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	theme = Theme.new()
	theme.default_font = text_font
	theme.default_font_size = 20
	_build()
	_update_clock()
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	add_child(timer)
	timer.timeout.connect(_update_clock)
	_refresh_games(Bridge.game_profile)


func _build() -> void:
	var base := ColorRect.new()
	base.color = Color("#111c25")
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(base)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_shade(Vector2.ZERO, Vector2.RIGHT, [Color("#111923"), Color("#121b24ad"), Color("#111a2324")])
	_shade(Vector2(0.5, 1.0), Vector2(0.5, 0.45), [Color("#0a121aee"), Color("#10192200")])
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_right", 64)
	margin.add_theme_constant_override("margin_top", 46)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 76)
	margin.add_child(layout)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 420
	left.add_theme_constant_override("separation", 14)
	layout.add_child(left)
	_text(left, "ゲームを選ぶ", 28, TEXT)
	var rule := HSeparator.new()
	left.add_child(rule)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	left.add_child(scroll)
	_game_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_rows.add_theme_constant_override("separation", 14)
	scroll.add_child(_game_rows)
	var create := _button(left, "ゲームを作って登録…")
	create.name = "CreateRegisteredGame"
	create.pressed.connect(_create_game)
	var import_game := _button(left, "あるゲームを登録…")
	import_game.name = "RegisterExistingGame"
	import_game.pressed.connect(_choose_game)
	_text(left, "制作ツール", 18, SECONDARY)
	_button(left, "戦略地図を作る").pressed.connect(_open_strategy_author)
	_button(left, "マップエディター").pressed.connect(_open_map_author)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 16)
	layout.add_child(right)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.add_theme_font_size_override("font_size", 24)
	_clock.add_theme_color_override("font_color", TEXT)
	right.add_child(_clock)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(space)
	_title.add_theme_font_size_override("font_size", 60)
	_title.add_theme_color_override("font_color", TEXT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_title)
	_description.add_theme_font_size_override("font_size", 23)
	_description.add_theme_color_override("font_color", SECONDARY)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_description)
	_location.name = "GameLocation"
	_location.add_theme_font_size_override("font_size", 16)
	_location.add_theme_color_override("font_color", SECONDARY)
	_location.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	right.add_child(_location)
	_status.name = "GameLaunchStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", SECONDARY)
	right.add_child(_status)
	_launch = _button(right, "このゲームを起動")
	_launch.name = "LaunchSelectedGame"
	_launch.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_launch.custom_minimum_size = Vector2(250, 58)
	_launch.pressed.connect(_open_selected)


func _refresh_games(preferred: String) -> void:
	Catalog.refresh_registered()
	_games = Catalog.games()
	for node: Node in _game_rows.get_children():
		_game_rows.remove_child(node)
		node.queue_free()
	_choices = ButtonGroup.new()
	_selected = ""
	var labels := row_labels(_games)
	for game: Dictionary in _games:
		var choice := _button(_game_rows, String(labels.get(String(game.id), game.name)))
		choice.tooltip_text = String(game.get("manifest_path", ""))
		choice.name = "GameSelect_" + String(game.id)
		choice.custom_minimum_size.y = 76
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.toggle_mode = true
		choice.button_group = _choices
		choice.set_meta("game", game.id)
		var icon := Catalog.picture(String(game.get("icon", "")))
		if icon != null:
			choice.icon = icon
			choice.expand_icon = true
			choice.add_theme_constant_override("icon_max_width", 48)
		choice.pressed.connect(_select.bind(String(game.id)))
		choice.focus_entered.connect(func() -> void:
			choice.button_pressed = true
			_select(String(game.id)))
	var select: BaseButton
	for choice: BaseButton in _choices.get_buttons():
		if select == null or choice.get_meta("game") == preferred:
			select = choice
	if select != null:
		_select(String(select.get_meta("game")), false)
		select.grab_focus()
	else:
		_launch.disabled = true


# 同じ表示名が2件以上あるときだけ、保存先フォルダー名（なければ登録IDの先頭）を括弧で添える。表示専用。
static func row_labels(games: Array[Dictionary]) -> Dictionary:
	var counts := {}
	for game: Dictionary in games:
		var key := String(game.name)
		counts[key] = int(counts.get(key, 0)) + 1
	var hints := {}
	var hint_counts := {}
	for game: Dictionary in games:
		var key := String(game.name)
		if int(counts[key]) < 2:
			continue
		var hint: String = String(game.get("manifest_path", "")).get_base_dir().get_file()
		if hint.is_empty():
			hint = String(game.id).substr(0, 8)
		hints[String(game.id)] = hint
		var pair := key + "\n" + hint
		hint_counts[pair] = int(hint_counts.get(pair, 0)) + 1
	var result := {}
	for game: Dictionary in games:
		var id := String(game.id)
		if not hints.has(id):
			result[id] = String(game.name)
			continue
		var hint: String = hints[id]
		if int(hint_counts[String(game.name) + "\n" + hint]) > 1:
			hint += " " + id.substr(0, 8)
		result[id] = "%s（%s）" % [game.name, hint]
	return result


func _create_game() -> void:
	if _loading:
		return
	var editor := Registration.new()
	editor.name = "GameRegistration"
	editor.registered.connect(_refresh_games)
	add_child(editor)
	editor.popup_centered()


func _choose_game() -> void:
	if _loading:
		return
	var picker := FileDialog.new()
	picker.title = "登録するゲームの game.json を選ぶ"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["game.json ; ゲームの設定"])
	picker.file_selected.connect(func(path: String) -> void:
		_register_game(path)
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered_ratio(0.7)


func _register_game(path: String) -> bool:
	var result := Catalog.Portable.register(path)
	if not result.problem.is_empty():
		_status.text = result.problem
		return false
	_refresh_games(result.game.id)
	return true



func _shade(from: Vector2, to: Vector2, colors: Array) -> void:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(colors)
	gradient.offsets = PackedFloat32Array([0.0, 0.48, 1.0]) if colors.size() == 3 else PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 1024
	texture.height = 1024
	texture.fill_from = from
	texture.fill_to = to
	var layer := TextureRect.new()
	layer.texture = texture
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)


func _text(parent: Container, content: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Container, text: String) -> Button:
	var result := Button.new()
	result.text = text
	result.custom_minimum_size.y = 47
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#273846") if state != "normal" else Color("#171f28")
		style.set_content_margin_all(18)
		style.border_color = ACCENT
		style.border_width_left = 3 if state in ["pressed", "focus"] else 0
		result.add_theme_stylebox_override(state, style)
	result.add_theme_color_override("font_color", TEXT)
	result.add_theme_color_override("font_pressed_color", ACCENT)
	parent.add_child(result)
	return result


func _select(id: String, animate := true) -> void:
	if _loading or id == _selected:
		return
	var game := Catalog.game(id)
	if game.is_empty():
		return
	_selected = id
	for choice: BaseButton in _choices.get_buttons():
		if choice.get_meta("game") == id:
			choice.button_pressed = true
			break
	_title.text = String(game.name)
	_description.text = String(game.description)
	var manifest: String = String(game.get("manifest_path", ""))
	_location.text = "保存先：" + manifest.get_base_dir() if not manifest.is_empty() else ""
	_status.text = game.get("problem", "")
	_launch.disabled = not _status.text.is_empty()
	_backdrop.texture = Catalog.picture(String(game.get("background", "")))
	if _fade != null:
		_fade.kill()
	if animate:
		_backdrop.modulate.a = 0.5
		_fade = create_tween()
		_fade.tween_property(_backdrop, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD)
		Audio.se("ui_decide")
	Catalog.play_menu(game, Audio)


func _update_clock() -> void:
	var now := Time.get_time_dict_from_system()
	_clock.text = "%02d:%02d" % [now.hour, now.minute]


func _open_selected() -> void:
	if _loading:
		return
	Catalog.refresh_registered()
	var game := Catalog.game(_selected)
	if not String(game.get("problem", "")).is_empty():
		_status.text = game.problem
		_launch.disabled = true
		return
	if not Bridge.select_game_profile(_selected):
		_status.text = "ゲームを開けません。登録元の game.json を確認してください。"
		return
	_loading = true
	_launch.disabled = true
	_status.text = "%sを読み込んでいます…" % _title.text
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	Bridge.core = null
	Bridge.battle_request.clear()
	Bridge.battle_result.clear()
	Bridge.restored_battle.clear()
	Bridge.battle_save_id = ""
	var result := get_tree().change_scene_to_file(StrategyScene)
	if result != OK:
		_loading = false
		_launch.disabled = false
		_status.text = "ゲームの画面を読み込めませんでした。"


func _open_strategy_author() -> void:
	if _loading:
		return
	Bridge.select_game_profile("")
	Audio.stop_music({"fade": 0.35})
	Bridge.open_strategy_author_requested = true
	get_tree().change_scene_to_file(StrategyScene)

func _open_map_author() -> void:
	if _loading:
		return
	Audio.stop_music({"fade": 0.35})
	get_tree().change_scene_to_file("res://scenes/editor.tscn")
