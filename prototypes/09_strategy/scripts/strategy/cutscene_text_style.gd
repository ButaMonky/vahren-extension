# テキスト設定。2.1.21a の文字装飾・揃えメニューの順序。
extends RefCounted

const OPTIONS := {
	"individual": "文字毎に個別オブジェクト",
	"auto_scroll": "自動スクロール",
	"auto_length": "オブジェクトの長さを自動調節",
}
const DECORATIONS := ["標準文字", "影付き文字", "影付き文字(薄)", "縁取り文字", "縁取り文字(細)", "縁取り文字(太)", "縁取り文字(角)"]
const ANCHORS := [
	"左寄せ[上]", "中央揃え[上]", "右寄せ[上]",
	"左寄せ[中]", "中央揃え[中]", "右寄せ[中]",
	"左寄せ[下]", "中央揃え[下]", "右寄せ[下]",
	"縦書 上寄[右]", "縦書 中央[右]", "縦書 下寄[右]",
	"縦書 上寄[中]", "縦書 中央[中]", "縦書 下寄[中]",
	"縦書 上寄[左]", "縦書 中央[左]", "縦書 下寄[左]"]


static func valid(style: Variant) -> bool:
	if not style is Dictionary:
		return false
	for key: String in ["bold", "italic", "plain_default"] + OPTIONS.keys():
		if not style.get(key, false) is bool:
			return false
	for key: String in ["decoration", "anchor"]:
		var value: Variant = style.get(key, 0)
		if not (value is int or value is float) or value != floorf(value) or value < 0 or value >= (ANCHORS.size() if key == "anchor" else DECORATIONS.size()):
			return false
	return true


static func _choose_style(value: Variant, key: String, board: Control, track: Dictionary) -> void:
	var before: Dictionary = board._edit_view()
	track.get_or_add("text_style", {})[key] = value
	board._changed("テキストの表示を変更", before)


# 通常の新規文字は標準。台詞と既存の帯では従来の縁の指定を尊重する。
static func default_plain(track: Dictionary) -> bool:
	return track.get("text_style", {}).get("plain_default", false) and String(track.get("speaker", "")).is_empty() and not track.get("properties", {}).has("outline_size") and not track.get("keys", {}).has("outline_size")


static func decoration_index(track: Dictionary) -> int:
	if track.get("text_style", {}).has("decoration"):
		return int(track.text_style.decoration)
	return 0 if default_plain(track) or track.get("properties", {}).get("outline_size", 7.0) <= 0 else 3


static func add_row(board: Control, rows: Control, track: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.name = &"StoryTextStyle"
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var style: Dictionary = track.get("text_style", {})
	var props: Dictionary = track.get("properties", {})
	for key: String in ["decoration", "anchor", "bold", "italic"]:
		var button: Button
		if key in ["decoration", "anchor"]:
			var picker := OptionButton.new()
			var decoration := key == "decoration"
			picker.tooltip_text = "文字の装飾方法を選択します" if decoration else "文字の揃え方や縦書きを選択します"
			var items := DECORATIONS if decoration else ANCHORS
			for item: String in items:
				picker.add_item(item)
			var initial := decoration_index(track) if decoration else (0 if props.get("align") == "left" else 4)
			picker.select(int(style.get(key, initial)))
			picker.fit_to_longest_item = false
			picker.allow_reselect = true
			picker.add_theme_color_override("font_color", Color.WHITE)
			picker.clip_text = true
			picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			picker.add_theme_icon_override("arrow", ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8)))
			picker.add_theme_constant_override("arrow_margin", 0)
			picker.item_selected.connect(_choose_style.bind(key, board, track))
			button = picker
		else:
			button = Button.new()
			button.text = "B" if key == "bold" else "I"
			button.tooltip_text = "太文字にするかを切り替えます" if key == "bold" else "斜体にするかを切り替えます"
			button.custom_minimum_size.x = 29
			button.toggle_mode = true
			button.button_pressed = style.get(key, false)
			button.toggled.connect(_choose_style.bind(key, board, track))
			button.add_theme_color_override("font_color", Color("b0b0b0"))
			button.add_theme_color_override("font_pressed_color", Color.WHITE)
		button.name = "StoryText_" + key
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.custom_minimum_size.y = 22
		button.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
		button.add_theme_font_size_override("font_size", 13)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var face := StyleBoxFlat.new()
			face.set_border_width_all(1)
			face.bg_color = Color("304080") if state.contains("pressed") else (Color("747474") if state == "hover" else Color("606060") if button is OptionButton else Color("404040"))
			face.border_color = Color.WHITE if state == "focus" else Color("909090")
			face.draw_center = state != "focus"
			button.add_theme_stylebox_override(state, face)
		row.add_child(button)
	row.add_child(Control.new())
	rows.add_child(row)
	board._inspector.register_item("object", row)


static func outline(p: Dictionary) -> int:
	match int(p.get("decoration", -1)):
		0, 1, 2: return 0
		3, 6: return maxi(1, roundi(p.text_size * 0.08))
		4: return maxi(1, roundi(p.text_size * 0.04))
		5: return maxi(1, roundi(p.text_size * 0.14))
	return roundi(p.outline_size)


static func shadow(p: Dictionary) -> int:
	return maxi(1, roundi(p.text_size * 0.06)) if int(p.get("decoration", -1)) in [1, 2] else 0


# 縦書きでは一つの書記素を一つの描画単位にし、元の文字位置を保つ。
static func vertical(lines: Array[Dictionary], text: String, font: Font, metrics: Dictionary) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	var server := TextServerManager.get_primary_interface()
	for column in lines.size():
		var line := lines[column]
		var start := int(line.start)
		var content := text.substr(start, int(line.end) - start)
		var stops := server.string_get_character_breaks(content, "ja")
		if content and (stops.is_empty() or stops[-1] != content.length()):
			stops.append(content.length())
		var first := 0
		for i in stops.size():
			var last := stops[i]
			var width := font.get_string_size(content.substr(first, last - first), HORIZONTAL_ALIGNMENT_LEFT, -1, metrics.size).x
			cells.append({"start":start + first, "end":start + last, "width":width * metrics.ratio,
				"column":column, "columns":lines.size(), "index":i, "length":stops.size()})
			first = last
	return cells


static func baseline(p: Dictionary, line: Dictionary, i: int, count: int, step: float, ascent: float, height: float) -> Vector2:
	var anchor := int(p.get("anchor", -1))
	var origin := Vector2(p.x, p.y)
	if anchor < 0:
		return origin + Vector2(0.0 if p.align == "left" else -line.width * 0.5, i * step)
	var along := (anchor % 3) * 0.5
	var across := floorf((anchor % 9) / 3.0) * 0.5
	if anchor < 9:
		return origin + Vector2(-line.width * along, ascent + i * step - (height + (count - 1) * step) * across)
	var pitch: float = p.text_size + p.letter_spacing
	var x: float = (across - 1.0) * p.text_size + ((line.columns - 1) * across - line.column) * step
	var y: float = line.index * pitch - (height + (line.length - 1) * pitch) * along
	return origin + Vector2(x + (p.text_size - line.width) * 0.5, y + ascent)


# 本文の右の矢印は設定パネルと同じ寸法。本文だけをスクロールする。
static func add_body(board: Control, body: TextEdit) -> void:
	# 通常は従来の本文行と同じ高さ。注意はこの設定行の中だけで開く。
	var body_stack := VBoxContainer.new()
	body_stack.add_theme_constant_override("separation", 0)
	body_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board._fields.add_child(body_stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.name = &"StoryTextBodyRow"
	body_stack.add_child(row)
	var inset := Control.new()
	inset.custom_minimum_size.x = 6
	row.add_child(inset)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	body.add_theme_font_size_override("font_size", 13)
	body.add_theme_color_override("font_color", Color.WHITE)
	for state in ["normal", "focus"]:
		var face := StyleBoxFlat.new()
		face.bg_color = Color("383838")
		face.set_border_width_all(1)
		face.border_color = Color.WHITE if state == "focus" else Color("909090")
		face.draw_center = state != "focus"
		face.set_content_margin_all(3)
		body.add_theme_stylebox_override(state, face)
	row.add_child(body)
	var rail := VScrollBar.new()
	rail.name = &"StoryTextBodyScroll"
	rail.custom_minimum_size.x = 20
	rail.custom_step = 1
	var source: VScrollBar = board._inspector.rail
	for style: String in ["scroll", "scroll_focus", "grabber", "grabber_highlight", "grabber_pressed"]:
		rail.add_theme_stylebox_override(style, source.get_theme_stylebox(style))
	for icon: String in ["increment", "decrement", "increment_highlight", "decrement_highlight", "increment_pressed", "decrement_pressed"]:
		rail.add_theme_icon_override(icon, source.get_theme_icon(icon))
	row.add_child(rail)
	var inner := body.get_v_scroll_bar()
	for style: String in ["scroll", "scroll_focus", "grabber", "grabber_highlight", "grabber_pressed"]:
		inner.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	inner.share(rail)

	var wait_hint := TextBodyWaitHint.new()
	body_stack.add_child(wait_hint)
	wait_hint.bind_body(board, body)


# 本文欄の寿命だけで、現在の帯に対する既存のクリック待ちの注意を出す。
class TextBodyWaitHint extends Label:
	const Message := preload("cutscene_message.gd")

	var _board: Control
	var _band: Dictionary
	var _last_key: Array = []
	var _queued := false

	func _init() -> void:
		name = &"StoryTextBodyWaitProblem"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_theme_color_override("font_color", Color("#ffbdb1"))
		hide()

	func bind_body(board: Control, body: TextEdit) -> void:
		_board = board
		_band = board._current()
		body.text_changed.connect(_request_refresh)
		board.history_changed.connect(_request_refresh)
		_request_refresh()

	func _request_refresh() -> void:
		if _queued or not is_inside_tree() or is_queued_for_deletion() or _key() == _last_key:
			return
		_queued = true
		_refresh.call_deferred()

	func _refresh() -> void:
		_queued = false
		if not is_inside_tree() or is_queued_for_deletion():
			return
		var key := _key()
		if key == _last_key:
			return
		var previous := _last_key
		_last_key = key
		# 色名の表だけ変わっても、そのタグがなければ本文の読み方は変わらない。
		if not key.is_empty() and not previous.is_empty() and key.slice(0, 4) == previous.slice(0, 4) \
				and not String(key[0]).contains(Message.COLOR_TAG):
			return
		var problem := ""
		if not key.is_empty() and String(key[0]).contains(Message.PAUSE_TAG):
			problem = Message.text_problem(_band)
		var message := "" if problem.is_empty() else "この帯の本文\n" + problem
		if text != message:
			text = message
		visible = not message.is_empty()

	func _key() -> Array:
		if not is_instance_valid(_board) or not is_same(_board._current(), _band) or _band.get("kind") != "text":
			return []
		var properties: Variant = _band.get("properties", {})
		if not properties is Dictionary:
			return []
		var body: Variant = properties.get("text", "")
		var rate: Variant = properties.get("reveal_speed", 0.0)
		var start: Variant = _band.get("start")
		var end: Variant = _band.get("end")
		if not body is String or not _number(rate) or not _number(start) or not _number(end):
			return []
		if float(rate) < 0.0 or float(start) < 0.0 or float(end) <= float(start):
			return []
		return [body, float(rate), float(start), float(end), Message.ColorNames.revision]

	static func _number(value: Variant) -> bool:
		return (value is float or value is int) and is_finite(float(value))


# 入力とフォーカスは標準のチェックボックスを使い、実機の枠・文字間隔を揃える。
class TextOption extends CheckBox:
	func _init() -> void:
		custom_minimum_size.y = 22
		clip_text = true
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
		add_theme_font_size_override("font_size", 13)
		add_theme_constant_override("h_separation", 6)
		var space := ImageTexture.create_from_image(Image.create(24, 22, false, Image.FORMAT_RGBA8))
		for icon: String in ["checked", "unchecked", "checked_disabled", "unchecked_disabled"]:
			add_theme_icon_override(icon, space)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
			add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Color.WHITE)

	func _draw() -> void:
		var box := Rect2(0, (size.y - 22) * 0.5, 24, 22)
		if is_hovered():
			draw_rect(box, Color("606060"))
		draw_rect(box.grow(-0.5), Color.WHITE if has_focus() else Color("909090"), false, 1)
		draw_rect(box.grow(-1.5), Color("646464"), false, 1)
		if button_pressed:
			draw_polyline(PackedVector2Array([Vector2(5,11), Vector2(10,16), Vector2(19,5)]), Color.WHITE, 2, true)


static func add_options(board: Control, track: Dictionary) -> void:
	var rows := VBoxContainer.new()
	rows.name = &"StoryTextOptions"
	rows.add_theme_constant_override("separation", 2)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 2)
	board._fields.add_child(margin)
	margin.add_child(rows)
	for key: String in OPTIONS:
		var option := TextOption.new()
		option.name = "StoryText_" + key
		option.text = OPTIONS[key]
		if key == "auto_scroll":
			option.tooltip_text = "EXでは設定を保存できますが、再生にはまだ反映されません。"
		option.button_pressed = track.get("text_style", {}).get(key, false)
		option.toggled.connect(_choose_style.bind(key, board, track))
		rows.add_child(option)
