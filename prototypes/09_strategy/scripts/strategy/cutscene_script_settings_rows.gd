# 「スクリプト制御」の頭書き（--track@ など）を、右パネルの欄にする（#2673 段階5c）。
# 欄は文の入力欄の下の入れ物 StoryScriptSettings_<group> に並べ、変えた値は項目の script_values に保存する。
# この小段で出すのは、つまみ・チェック・選択・色と、information・区切りの選択・全部を既定に戻すボタン。
# cutscene_filter_options.gd はここを使うので、こちらからは preload しない（循環を避ける）。
extends RefCounted

const Header := preload("cutscene_script_header.gd")
const ColorRow := preload("cutscene_color_row.gd")
const SliderRow := preload("cutscene_track_bar.gd")
const Caption := preload("cutscene_number_caption.gd")
const Toggle := preload("cutscene_text_style.gd").TextOption
const SHOWN_TYPES := ["track", "check", "select", "color"]
# script_values に書き込める文字の合計（バイト）と鍵の数の上限。超える書き込みは断る。
const TEXT_LIMIT := 65536
const KEY_LIMIT := 256


static func build(board: Control, item: Dictionary, group: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "StoryScriptSettings_" + group
	box.add_theme_constant_override("separation", 2)
	update(box, board, item, group)
	return box


# 頭書きの読み結果が変わった時だけ、欄を作り直す。
static func update(box: VBoxContainer, board: Control, item: Dictionary, group: String) -> void:
	var saved: Variant = item.get("script_values")
	var selected := ""
	if saved is Dictionary and saved.get("@") is String:
		selected = saved.get("@")
	var parsed := Header.parse(str(item.filter_options.get("スクリプト", "")), selected)
	var signature := var_to_str([parsed.blocks, parsed.block, parsed.information, parsed.items])
	if box.get_meta(&"signature", "") == signature:
		return
	box.set_meta(&"signature", signature)
	_fill(box, board, item, group, parsed)


static func _fill(box: VBoxContainer, board: Control, item: Dictionary, group: String, parsed: Dictionary) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	# 欄の部品に渡す、書き込み先の情報。
	var ctx := {"board": board, "item": item, "group": group, "block": str(parsed.block), "box": box,
		"parsed": parsed}
	for text: String in parsed.information:
		var note := Label.new()
		note.text = text
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 11)
		box.add_child(note)
	if not parsed.blocks.is_empty():
		_block_row(ctx)
	var stored := Header.stored_of(item.get("script_values"), ctx.block)
	for entry: Dictionary in parsed.items:
		if not SHOWN_TYPES.has(entry.type):
			continue
		match str(entry.type):
			"track":
				_track_row(ctx, entry, _value(entry, stored))
			"check":
				_check_row(ctx, entry, _value(entry, stored))
			"select":
				_select_row(ctx, entry, _value(entry, stored))
			"color":
				_color_rows(ctx, entry, _value(entry, stored))
	if box.get_child_count() > parsed.information.size():
		var reset := Button.new()
		reset.name = "StoryScriptReset_" + group
		reset.text = "設定値を全部、既定に戻す"
		reset.add_theme_font_size_override("font_size", 12)
		reset.visible = _has_saved(item, ctx.block)
		reset.pressed.connect(_reset.bind(ctx))
		box.add_child(reset)
	box.visible = box.get_child_count() > 0


# 欄に出す値。保存した値が型に合えばそれ、無ければ頭書きの既定値（null は色の未指定）。
static func _value(entry: Dictionary, stored: Dictionary) -> Variant:
	if stored.has(entry.name):
		var read := Header.accept(entry, stored[entry.name])
		if read.ok:
			return read.value
	return entry.get("default")


static func _now(ctx: Dictionary, entry: Dictionary) -> Variant:
	return _value(entry, Header.stored_of(ctx.item.get("script_values"), ctx.block))


static func _title(entry: Dictionary) -> String:
	return str(entry.name) if str(entry.label).is_empty() else str(entry.label)


static func _id(ctx: Dictionary, name: String) -> String:
	return "StoryScript_%s_%s" % [ctx.group, name]


# 数の行と同じ並び（余白・名前・部品・余白）。名前のボタンを返す。
static func _row(ctx: Dictionary, title: String, input: Control) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var label := Caption.new()
	label.text = title
	label.key.hide()
	label.tooltip_text = title
	row.add_child(label)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	row.add_child(Control.new())
	ctx.box.add_child(row)
	return label


static func _block_row(ctx: Dictionary) -> void:
	var blocks: PackedStringArray = ctx.parsed.blocks
	var picker := OptionButton.new()
	# ノード名に "@" は使えないので、変数の欄とは別の名前にする。
	picker.name = "StoryScriptBlockPicker_" + str(ctx.group)
	for name: String in blocks:
		picker.add_item(name)
	picker.select(blocks.find(ctx.block))
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 13)
	var label := _row(ctx, "スクリプト", picker)
	label.pressed.connect(picker.show_popup)
	picker.item_selected.connect(_change_block.bind(picker, ctx))


static func _change_block(index: int, picker: OptionButton, ctx: Dictionary) -> void:
	var name: String = ctx.parsed.blocks[index]
	if name == ctx.block:
		return
	if _write(ctx, "@", name, true):
		update(ctx.box, ctx.board, ctx.item, ctx.group)
	else:
		picker.select(ctx.parsed.blocks.find(ctx.block))


static func _slider(ctx: Dictionary, name: String, low: float, high: float, step: float, value: float) -> SliderRow:
	var slider := SliderRow.new()
	slider.name = _id(ctx, name)
	slider.inspector_row = true
	slider.custom_minimum_size.x = 122
	slider.digits = step_decimals(step)
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	# つまみのドラッグは、数の行と同じく押してから離すまでを履歴1件にまとめる。
	slider.bar.gui_input.connect(ctx.board._pointer_edit_input.bind(slider))
	ctx.board._watch_spin_edit(slider)
	return slider


static func _track_row(ctx: Dictionary, entry: Dictionary, value: Variant) -> void:
	var slider := _slider(ctx, entry.name, entry.min, entry.max, entry.step, float(value))
	var label := _row(ctx, _title(entry), slider)
	_zero_hint(label, entry, slider.value)
	slider.value_changed.connect(_change_track.bind(slider, label, ctx, entry))


# ゼロ名は、値が 0 の時の説明（ツールチップ）に出す。
static func _zero_hint(label: Button, entry: Dictionary, value: float) -> void:
	label.tooltip_text = str(entry.zero) if value == 0.0 and entry.has("zero") else _title(entry)


static func _change_track(value: float, slider: SliderRow, label: Button, ctx: Dictionary, entry: Dictionary) -> void:
	if not _write(ctx, entry.name, value):
		slider.set_value_no_signal(float(_now(ctx, entry)))
		slider.bar.queue_redraw()
		return
	_zero_hint(label, entry, value)


static func _check_row(ctx: Dictionary, entry: Dictionary, value: Variant) -> void:
	var toggle := Toggle.new()
	toggle.name = _id(ctx, entry.name)
	toggle.text = _title(entry)
	toggle.button_pressed = _is_on(value)
	toggle.toggled.connect(_change_check.bind(toggle, ctx, entry))
	ctx.box.add_child(toggle)


static func _is_on(value: Variant) -> bool:
	return value if value is bool else float(value) != 0.0


static func _change_check(on: bool, toggle: CheckBox, ctx: Dictionary, entry: Dictionary) -> void:
	if not _write(ctx, entry.name, on):
		toggle.set_pressed_no_signal(_is_on(_now(ctx, entry)))


static func _choice_index(entry: Dictionary, value: Variant) -> int:
	var choices: Array = entry.choices
	for i in choices.size():
		if _same(choices[i].value, value):
			return i
	return -1


static func _select_row(ctx: Dictionary, entry: Dictionary, value: Variant) -> void:
	if entry.choices.is_empty():
		return
	var picker := OptionButton.new()
	picker.name = _id(ctx, entry.name)
	for choice: Dictionary in entry.choices:
		picker.add_item(choice.label)
	picker.select(_choice_index(entry, value))
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 13)
	var label := _row(ctx, _title(entry), picker)
	label.pressed.connect(picker.show_popup)
	picker.item_selected.connect(_change_select.bind(picker, ctx, entry))


static func _change_select(index: int, picker: OptionButton, ctx: Dictionary, entry: Dictionary) -> void:
	if not _write(ctx, entry.name, entry.choices[index].value):
		picker.select(_choice_index(entry, _now(ctx, entry)))


# ---- 色 ----
# 保存する値は数（0xRRGGBB。alpha は 0xAARRGGBB）。未指定は null。色の欄は RGB だけを扱い、不透明度は別の行。

static func _rgb_color(value: int) -> Color:
	return Color8((value >> 16) & 255, (value >> 8) & 255, value & 255)


static func _alpha_of(value: Variant) -> int:
	return 255 if value == null else (int(value) >> 24) & 255


static func _color_rows(ctx: Dictionary, entry: Dictionary, value: Variant) -> void:
	var input := ColorRow.new()
	input.name = _id(ctx, entry.name)
	input.add_theme_font_size_override("font_size", 13)
	var source := ColorPickerButton.new()
	source.visible = false
	input.add_child(source)
	var widgets := {"input": input, "source": source, "unset": null, "alpha": null}
	var line := HBoxContainer.new()
	line.add_child(input)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if entry.has("undefined"):
		var unset := Toggle.new()
		unset.name = _id(ctx, str(entry.name) + "_unset")
		unset.text = "未指定"
		unset.clip_text = false
		unset.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		unset.button_pressed = value == null
		widgets.unset = unset
		unset.toggled.connect(_change_unset.bind(widgets, ctx, entry))
		line.add_child(unset)
	var label := _row(ctx, _title(entry), line)
	_show_color(widgets, value)
	var apply := _change_color.bind(widgets, ctx, entry)
	source.color_changed.connect(apply)
	input.pressed.connect(_open_color.bind(ctx.board, source, _title(entry), false))
	input.dropper.pressed.connect(_open_color.bind(ctx.board, source, _title(entry), true))
	input.code_button.pressed.connect(input.edit_code.bind(apply))
	var menu: PopupMenu = input.presets.get_popup()
	input.presets.about_to_popup.connect(_fill_presets.bind(ctx.board, menu))
	menu.id_pressed.connect(_pick_preset.bind(ctx.board, menu, apply))
	label.pressed.connect(input.pressed.emit)
	if entry.has("alpha"):
		var alpha := _slider(ctx, str(entry.name) + "_alpha", 0.0, 255.0, 1.0, float(_alpha_of(value)))
		widgets.alpha = alpha
		alpha.value_changed.connect(_change_alpha.bind(widgets, ctx, entry))
		_row(ctx, "不透明度", alpha)


# 色の欄の表示を値に合わせる。未指定は空欄。
static func _show_color(widgets: Dictionary, value: Variant) -> void:
	var input: ColorRow = widgets.input
	# 未指定は透明な白にしておく。白（FFFFFF）を選んだ時も「変わった」と分かるように。
	var color := Color(1, 1, 1, 0) if value == null else _rgb_color(int(value))
	widgets.source.color = color
	widgets.source.set_meta(&"accepted", color)
	if value == null:
		input.code = ""
		input.rgb = ""
		input.sample = Color.WHITE
		input.tooltip_text = "未指定"
		input.accessibility_name = "未指定"
		input.queue_redraw()
	else:
		input.show_value(color.to_html(false))


static func _color_value(color: Color, alpha: int, entry: Dictionary) -> int:
	var value := (color.r8 << 16) | (color.g8 << 8) | color.b8
	return (alpha << 24) | value if entry.has("alpha") else value


static func _change_color(color: Color, widgets: Dictionary, ctx: Dictionary, entry: Dictionary) -> void:
	var value := _color_value(color, _alpha_of(_now(ctx, entry)), entry)
	if not _write(ctx, entry.name, value):
		widgets.source.color = widgets.source.get_meta(&"accepted")
		return
	_show_color(widgets, value)
	if widgets.unset != null:
		widgets.unset.set_pressed_no_signal(false)


static func _change_alpha(alpha: float, widgets: Dictionary, ctx: Dictionary, entry: Dictionary) -> void:
	var now: Variant = _now(ctx, entry)
	var value := _color_value(Color.WHITE if now == null else _rgb_color(int(now)), int(alpha), entry)
	if not _write(ctx, entry.name, value):
		widgets.alpha.set_value_no_signal(float(_alpha_of(now)))
		widgets.alpha.bar.queue_redraw()
		return
	_show_color(widgets, value)
	if widgets.unset != null:
		widgets.unset.set_pressed_no_signal(false)


static func _change_unset(on: bool, widgets: Dictionary, ctx: Dictionary, entry: Dictionary) -> void:
	var value: Variant = null
	if not on:
		var first: Variant = entry.get("default")
		value = _color_value(Color.WHITE, 255, entry) if first == null else int(first)
	if not _write(ctx, entry.name, value):
		widgets.unset.set_pressed_no_signal(_now(ctx, entry) == null)
		return
	_show_color(widgets, value)
	if widgets.alpha != null:
		widgets.alpha.set_value_no_signal(float(_alpha_of(value)))
		widgets.alpha.bar.queue_redraw()


# 色設定パネルは、ほかの色の欄と同じ接続先を使う。
static func _open_color(board: Control, source: ColorPickerButton, caption: String, sample: bool) -> void:
	board._color_panel.bind_source(source, caption)
	if sample:
		board._color_panel.start_sampling()
		return
	var found: Dictionary = board._panel_layout._group_of("color")
	if not found.is_empty():
		found.active = "color"
	if not board._color_panel.is_visible_in_tree():
		board._panel_layout._set_open("color", true)


static func _fill_presets(board: Control, menu: PopupMenu) -> void:
	board._color_panel.palettes.fill_presets(menu)


static func _pick_preset(id: int, board: Control, menu: PopupMenu, apply: Callable) -> void:
	var color: Variant = board._color_panel.palettes.preset_color(menu, id)
	if color is Color:
		apply.call(color)


# ---- 書き込み ----

static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b


# 別の帯に移った後の遅れた入力や、施錠した帯・外した効果には書かない。
static func _writable(board: Control, item: Dictionary) -> bool:
	var parent: Dictionary = board._current()
	if not is_same(parent, item):
		var effects: Array = parent.get("attached_effects", [])
		if not effects.any(func(effect: Dictionary): return is_same(effect, item)):
			return false
	return board._can_edit_target(parent)


# 値の中の文字の合計（バイト）。
static func _text_size(value: Variant) -> int:
	var total := 0
	if value is String:
		total = value.to_utf8_buffer().size()
	elif value is Array:
		for one: Variant in value:
			total += _text_size(one)
	elif value is Dictionary:
		for one: Variant in value.values():
			total += _text_size(one)
	return total


# 値の鍵の数。区切りの入れ物は中の鍵を数える。
static func _key_count(values: Dictionary) -> int:
	var total := 0
	for key: Variant in values:
		var value: Variant = values[key]
		total += value.size() if str(key).begins_with("@") and value is Dictionary else 1
	return total


# 変えた値を script_values に書いて履歴に積む。書けなければ false。top は区切りの選択（"@"）。
static func _write(ctx: Dictionary, name: String, value: Variant, top := false) -> bool:
	var board: Control = ctx.board
	var item: Dictionary = ctx.item
	if not _writable(board, item):
		return false
	var old: Variant = item.get("script_values")
	var old_values: Dictionary = old if old is Dictionary else {}
	var values: Dictionary = old_values.duplicate(true)
	var place := values
	if not top and not str(ctx.block).is_empty():
		var key := "@" + str(ctx.block)
		if not values.get(key) is Dictionary:
			values[key] = {}
		place = values[key]
	if place.has(name) and _same(place[name], value):
		return true
	place[name] = value
	var keys := _key_count(values)
	var bytes := _text_size(values)
	if (keys > KEY_LIMIT and keys > _key_count(old_values)) or (bytes > TEXT_LIMIT and bytes > _text_size(old_values)):
		board._show_track_status("スクリプトの設定値の上限（64 KiB・256 個）を超えるので、保存できません。")
		return false
	var before: Dictionary = board._edit_view()
	item["script_values"] = values
	board._changed("スクリプトの設定を変更", before)
	_sync_reset(ctx)
	return true


# いまの欄の置き場（区切りの無い文は直下、複数登録は選んでいる区切り）に保存した値があるか。
static func _has_saved(item: Dictionary, block: String) -> bool:
	var values: Variant = item.get("script_values")
	if not values is Dictionary:
		return false
	if not block.is_empty():
		var place: Variant = values.get("@" + block)
		return place is Dictionary and not place.is_empty()
	return values.keys().any(func(key: Variant): return not str(key).begins_with("@"))


static func _sync_reset(ctx: Dictionary) -> void:
	var reset: Node = ctx.box.get_node_or_null("StoryScriptReset_" + str(ctx.group))
	if reset != null:
		reset.visible = _has_saved(ctx.item, ctx.block)


# いまの置き場の値だけを消す。ほかの区切りの値と区切りの選択は残し、空になったら鍵ごと消す。
static func _reset(ctx: Dictionary) -> void:
	var board: Control = ctx.board
	var item: Dictionary = ctx.item
	if not _writable(board, item) or not _has_saved(item, ctx.block):
		return
	var values: Dictionary = item["script_values"].duplicate(true)
	if str(ctx.block).is_empty():
		for key: Variant in values.keys():
			if not str(key).begins_with("@"):
				values.erase(key)
	else:
		values.erase("@" + str(ctx.block))
	var before: Dictionary = board._edit_view()
	if values.is_empty():
		item.erase("script_values")
	else:
		item["script_values"] = values
	board._changed("スクリプトの設定を既定に戻す", before)
	# 読み結果は同じなので、印を消して欄の値を作り直す。
	ctx.box.remove_meta(&"signature")
	update(ctx.box, board, item, ctx.group)
