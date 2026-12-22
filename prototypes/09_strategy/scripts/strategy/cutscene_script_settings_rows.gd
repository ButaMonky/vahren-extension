# 「スクリプト制御」の頭書き（--track@ など）を、右パネルの欄にする（#2673 段階5c）。
# 欄は文の入力欄の下の入れ物 StoryScriptSettings_<group> に並べ、変えた値は項目の script_values に保存する。
# 全部の種類の欄（つまみ・チェック・選択・色・色の一覧・ファイル・フォルダ・書体・図形・文字・値）と、
# まとまり・区切り線・非表示の条件（#2673 段階5d）、information・区切りの選択・全部を既定に戻すボタン。
# cutscene_filter_options.gd はここを使うので、こちらからは preload しない（循環を避ける）。
extends RefCounted

const Header := preload("cutscene_script_header.gd")
const ColorRow := preload("cutscene_color_row.gd")
const SliderRow := preload("cutscene_track_bar.gd")
const Caption := preload("cutscene_number_caption.gd")
const Toggle := preload("cutscene_text_style.gd").TextOption
const Assets := preload("cutscene_script_assets.gd")
const ScriptRoot := preload("cutscene_script_root.gd")
const Bundled := preload("bundled_path.gd")
const UiFont := preload("cutscene_ui_font.gd")
# 欄を持つ種類と、並びの区切りになる種類。
const SHOWN_TYPES := ["track", "check", "select", "color", "colorlist", "file", "folder", "font", "figure", "text",
	"string", "value", "group", "group_end", "separator"]
# まとまりの開閉を覚える場所（board のメタ。作品には保存しない）。
const FOLDS := &"story_script_folds"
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
	# 項目ごとに、足した部品を覚える（非表示の条件とまとまりの開閉で出し入れする）。
	var rows := []
	ctx["rows"] = rows
	for i in parsed.items.size():
		var entry: Dictionary = parsed.items[i]
		if not SHOWN_TYPES.has(entry.type):
			continue
		var from := box.get_child_count()
		match str(entry.type):
			"track":
				_track_row(ctx, entry, _value(entry, stored))
			"check":
				_check_row(ctx, entry, _value(entry, stored))
			"select":
				_select_row(ctx, entry, _value(entry, stored))
			"color":
				_color_rows(ctx, entry, _value(entry, stored))
			"colorlist":
				_color_list_rows(ctx, entry, _value(entry, stored))
			"file", "folder":
				_path_row(ctx, entry, str(_value(entry, stored)))
			"font", "figure":
				_name_row(ctx, entry, str(_value(entry, stored)))
			"text":
				_text_row(ctx, entry, str(_value(entry, stored)))
			"string":
				_line_row(ctx, entry, str(_value(entry, stored)))
			"value":
				_line_row(ctx, entry, _value_text(entry, stored))
			"group":
				_group_row(ctx, entry, i)
			"separator":
				_separator_row(ctx, entry, i)
		rows.append({"entry": entry, "index": i, "controls": box.get_children().slice(from)})
	if box.get_child_count() > parsed.information.size():
		var reset := Button.new()
		reset.name = "StoryScriptReset_" + group
		reset.text = "設定値を全部、既定に戻す"
		reset.add_theme_font_size_override("font_size", 12)
		reset.visible = _has_saved(item, ctx.block)
		reset.pressed.connect(_reset.bind(ctx))
		box.add_child(reset)
	_apply_visibility(ctx)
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


# index は色の一覧の何番目か（1色の欄は -1）。
static func _color_rows(ctx: Dictionary, entry: Dictionary, value: Variant, index := -1) -> void:
	var key := str(entry.name) if index < 0 else "%s_%d" % [entry.name, index]
	var title := _title(entry)
	if index >= 0:
		var names: Array = entry.labels
		var name := str(names[mini(index, names.size() - 1)])
		title = str(entry.name) if name.is_empty() else name
	var input := ColorRow.new()
	input.name = _id(ctx, key)
	input.add_theme_font_size_override("font_size", 13)
	var source := ColorPickerButton.new()
	source.visible = false
	input.add_child(source)
	var widgets := {"input": input, "source": source, "unset": null, "alpha": null, "index": index}
	var line := HBoxContainer.new()
	line.add_child(input)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if entry.has("undefined"):
		var unset := Toggle.new()
		unset.name = _id(ctx, key + "_unset")
		unset.text = "未指定"
		unset.clip_text = false
		unset.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		unset.button_pressed = value == null
		widgets.unset = unset
		unset.toggled.connect(_change_unset.bind(widgets, ctx, entry))
		line.add_child(unset)
	var label := _row(ctx, title, line)
	_show_color(widgets, value)
	var apply := _change_color.bind(widgets, ctx, entry)
	source.color_changed.connect(apply)
	input.pressed.connect(_open_color.bind(ctx.board, source, title, false))
	input.dropper.pressed.connect(_open_color.bind(ctx.board, source, title, true))
	input.code_button.pressed.connect(input.edit_code.bind(apply))
	var menu: PopupMenu = input.presets.get_popup()
	input.presets.about_to_popup.connect(_fill_presets.bind(ctx.board, menu))
	menu.id_pressed.connect(_pick_preset.bind(ctx.board, menu, apply))
	label.pressed.connect(input.pressed.emit)
	if entry.has("alpha"):
		var alpha := _slider(ctx, key + "_alpha", 0.0, 255.0, 1.0, float(_alpha_of(value)))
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


# 欄の今の色（null は未指定）。
static func _color_now(ctx: Dictionary, entry: Dictionary, index: int) -> Variant:
	var now: Variant = _now(ctx, entry)
	if index < 0:
		return now
	return now[index].get("col") if index < now.size() else null


static func _color_put(ctx: Dictionary, entry: Dictionary, index: int, value: Variant) -> bool:
	if index < 0:
		return _write(ctx, entry.name, value)
	var colors := _colors_of(_now(ctx, entry))
	if index >= colors.size():
		return false
	colors[index] = value
	return _write(ctx, entry.name, Header._color_entries(colors))


static func _colors_of(entries: Array) -> Array:
	return entries.map(func(one: Dictionary): return one.get("col"))


static func _color_list_rows(ctx: Dictionary, entry: Dictionary, value: Array) -> void:
	for i in value.size():
		_color_rows(ctx, entry, value[i].get("col"), i)
	if entry.has("fixed"):
		return
	var line := HBoxContainer.new()
	for pair: Array in [["_add", "色を足す", 1], ["_remove", "色を減らす", -1]]:
		var button := Button.new()
		button.name = _id(ctx, str(entry.name) + str(pair[0]))
		button.text = pair[1]
		button.add_theme_font_size_override("font_size", 12)
		var next: int = value.size() + int(pair[2])
		button.disabled = next < 1 or next > int(entry.max_count)
		button.pressed.connect(_resize_colors.bind(int(pair[2]), ctx, entry))
		line.add_child(button)
	ctx.box.add_child(line)


# 色を足す（直前の色の写し）・減らす。行の数が変わるので欄を作り直す。
static func _resize_colors(step: int, ctx: Dictionary, entry: Dictionary) -> void:
	var colors := _colors_of(_now(ctx, entry))
	var count: int = colors.size() + step
	if count < 1 or count > int(entry.max_count):
		return
	if step > 0:
		colors.append(colors[-1])
	else:
		colors.resize(count)
	if _write(ctx, entry.name, Header._color_entries(colors)):
		_refill(ctx)


static func _change_color(color: Color, widgets: Dictionary, ctx: Dictionary, entry: Dictionary) -> void:
	var value := _color_value(color, _alpha_of(_color_now(ctx, entry, widgets.index)), entry)
	if not _color_put(ctx, entry, widgets.index, value):
		widgets.source.color = widgets.source.get_meta(&"accepted")
		return
	_show_color(widgets, value)
	if widgets.unset != null:
		widgets.unset.set_pressed_no_signal(false)


static func _change_alpha(alpha: float, widgets: Dictionary, ctx: Dictionary, entry: Dictionary) -> void:
	var now: Variant = _color_now(ctx, entry, widgets.index)
	var value := _color_value(Color.WHITE if now == null else _rgb_color(int(now)), int(alpha), entry)
	if not _color_put(ctx, entry, widgets.index, value):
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
		if int(widgets.index) >= 0:
			var defaults: Array = entry.default
			first = defaults[mini(widgets.index, defaults.size() - 1)].get("col")
		value = _color_value(Color.WHITE, 255, entry) if first == null else int(first)
	if not _color_put(ctx, entry, widgets.index, value):
		widgets.unset.set_pressed_no_signal(_color_now(ctx, entry, widgets.index) == null)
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


# ---- ファイル・フォルダ ----
# 保存するのは作品のフォルダ（Assets.root）からの相対の書き方だけ。外の場所は保存しない。

static func _path_row(ctx: Dictionary, entry: Dictionary, value: String) -> void:
	var button := Button.new()
	button.name = _id(ctx, entry.name)
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 13)
	_show_path(button, value)
	var label := _row(ctx, _title(entry), button)
	button.pressed.connect(_open_path.bind(button, ctx, entry))
	label.pressed.connect(button.pressed.emit)


static func _show_path(button: Button, value: String) -> void:
	button.text = "（未選択）" if value.is_empty() else value.get_file()
	button.tooltip_text = value


static func _open_path(button: Button, ctx: Dictionary, entry: Dictionary) -> void:
	var board: Control = ctx.board
	board.pause()
	var folder: bool = entry.type == "folder"
	var chooser := FileDialog.new()
	chooser.name = "StoryScriptFileDialog"
	chooser.title = _title(entry)
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_DIR if folder else FileDialog.FILE_MODE_OPEN_FILE
	if not folder:
		var patterns := PackedStringArray()
		for extension: String in _file_extensions():
			patterns.append("*." + extension)
		chooser.filters = PackedStringArray([",".join(patterns) + " ; 画像・動画・書体", "*.* ; すべてのファイル"])
	ScriptRoot.sync()
	var start := ProjectSettings.globalize_path(Assets.root)
	if DirAccess.dir_exists_absolute(start):
		chooser.current_dir = start
	var chosen := _choose_path.bind(chooser, button, ctx, entry)
	chooser.file_selected.connect(chosen)
	chooser.dir_selected.connect(chosen)
	if not str(_now(ctx, entry)).is_empty():
		chooser.add_button("解除", true, "clear")
		chooser.custom_action.connect(_clear_path.bind(chooser, button, ctx, entry))
	chooser.canceled.connect(chooser.queue_free)
	board.add_child(chooser)
	chooser.popup_centered_ratio(0.7)


static func _file_extensions() -> Array:
	return Assets.IMAGE_EXTENSIONS + Assets.MOVIE_EXTENSIONS + Assets.FONT_EXTENSIONS


# 作品のフォルダの中なら相対の書き方（フォルダ自身は "."）。外や、読めない名前は空。
static func _relative_path(path: String, folder: bool) -> String:
	var ignore_case := OS.get_name() == "Windows" or OS.get_name() == "macOS"
	for base: String in Assets._bases():
		if not Bundled.is_inside(path, base, ignore_case):
			continue
		var head := Bundled.normalize(base, false).trim_suffix("/")
		var relative := Bundled.normalize(path, false).substr(head.length()).trim_prefix("/")
		if folder:
			if relative.is_empty():
				return "."
			return "" if Assets.resolve(relative.path_join("a.png")).is_empty() else relative
		return "" if Assets.resolve(relative, _file_extensions()).is_empty() else relative
	return ""


static func _choose_path(path: String, chooser: FileDialog, button: Button, ctx: Dictionary, entry: Dictionary) -> void:
	ScriptRoot.sync()
	var relative := _relative_path(path, entry.type == "folder")
	if relative.is_empty():
		ctx.board._show_track_status("作品のデータのフォルダの中に置いてから選んでください（場所：%s）"
			% ProjectSettings.globalize_path(Assets.root))
	elif _write(ctx, entry.name, relative) and is_instance_valid(button):
		_show_path(button, relative)
	chooser.queue_free()


static func _clear_path(_action: StringName, chooser: FileDialog, button: Button, ctx: Dictionary, entry: Dictionary) -> void:
	if _write(ctx, entry.name, "") and is_instance_valid(button):
		_show_path(button, "")
	chooser.queue_free()


# ---- 書体・図形（名前を選ぶ） ----

static func _name_row(ctx: Dictionary, entry: Dictionary, value: String) -> void:
	var names: Array = Array(Assets.FIGURE_NAMES)
	if entry.type == "font":
		names = Array(OS.get_system_fonts())
		names.sort()
	if not names.has(value):
		names.push_front(value)
	var picker := OptionButton.new()
	picker.name = _id(ctx, entry.name)
	for name: String in names:
		picker.add_item("（指定なし）" if name.is_empty() else name)
		picker.set_item_metadata(picker.item_count - 1, name)
	picker.select(names.find(value))
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 13)
	var label := _row(ctx, _title(entry), picker)
	label.pressed.connect(picker.show_popup)
	picker.item_selected.connect(_change_name.bind(picker, ctx, entry))


static func _change_name(index: int, picker: OptionButton, ctx: Dictionary, entry: Dictionary) -> void:
	if _write(ctx, entry.name, picker.get_item_metadata(index)):
		return
	var now := str(_now(ctx, entry))
	for i in picker.item_count:
		if picker.get_item_metadata(i) == now:
			picker.select(i)


# ---- 文字・値の入力欄 ----
# 欄を離れた時（1行の欄は Enter も）に、打ち替えていれば書く。"shown" は打つ前に出していた文字。

static func _text_row(ctx: Dictionary, entry: Dictionary, value: String) -> void:
	var edit := TextEdit.new()
	edit.name = _id(ctx, entry.name)
	edit.custom_minimum_size.y = 64
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.add_theme_font_override("font", UiFont.regular())
	edit.add_theme_font_size_override("font_size", 13)
	edit.text = value
	edit.set_meta(&"shown", edit.text)
	var label := _row(ctx, _title(entry), edit)
	label.pressed.connect(edit.grab_focus)
	edit.focus_exited.connect(_commit_text.bind(edit, ctx, entry))


static func _line_row(ctx: Dictionary, entry: Dictionary, value: String) -> void:
	var edit := LineEdit.new()
	edit.name = _id(ctx, entry.name)
	edit.add_theme_font_size_override("font_size", 13)
	edit.text = value
	edit.set_meta(&"shown", edit.text)
	var label := _row(ctx, _title(entry), edit)
	label.pressed.connect(edit.grab_focus)
	edit.text_submitted.connect(_submit_line.bind(edit))
	edit.focus_exited.connect(_commit_text.bind(edit, ctx, entry))


static func _submit_line(_text: String, edit: LineEdit) -> void:
	edit.release_focus()


static func _commit_text(edit: Control, ctx: Dictionary, entry: Dictionary) -> void:
	var text: String = edit.get("text")
	if text == edit.get_meta(&"shown"):
		return
	if entry.type == "value" and not Header.accept(entry, text).ok:
		ctx.board._show_track_status("値の書き方が読めないので、保存しません（数・文字・{ } の表）。")
	elif _write(ctx, entry.name, text):
		edit.set_meta(&"shown", text)
		return
	edit.set("text", edit.get_meta(&"shown"))


# 値の欄に出す文字。保存した文字が読めればそのまま、無ければ既定値を Lua の書き方にする。
static func _value_text(entry: Dictionary, stored: Dictionary) -> String:
	if stored.has(entry.name) and Header.accept(entry, stored[entry.name]).ok:
		return stored[entry.name]
	return _literal(entry.default) if entry.has("default") else ""


static func _literal(value: Variant) -> String:
	if value is String:
		return "\"%s\"" % value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") \
			.replace("\t", "\\t").replace("\r", "\\r")
	if not value is Dictionary:
		return var_to_str(value)
	var parts := PackedStringArray()
	var position := 1
	while value.has(position):
		parts.append(_literal(value[position]))
		position += 1
	for key: Variant in value:
		if key is String:
			parts.append("%s=%s" % [key, _literal(value[key])])
	return "{%s}" % ",".join(parts)


# ---- まとまり・区切り線・非表示の条件 ----

static func _node_key(entry: Dictionary, index: int) -> String:
	var name := str(entry.get("name", ""))
	return str(index) if name.is_empty() else name


# 並び順の番号も鍵に入れる（同じ名前のまとまりが2つあっても別々に開閉する）。
static func _fold_key(ctx: Dictionary, entry: Dictionary, index: int) -> String:
	return "%s/%s/%s/%d/%s/%s" % [ctx.board._current().get("id", ""), ctx.group, ctx.block, index, entry.name, entry.label]


static func _is_open(ctx: Dictionary, entry: Dictionary, index: int) -> bool:
	return ctx.board.get_meta(FOLDS, {}).get(_fold_key(ctx, entry, index), entry.open)


static func _group_row(ctx: Dictionary, entry: Dictionary, index: int) -> void:
	var button := Button.new()
	button.name = "StoryScriptGroup_%s_%s" % [ctx.group, _node_key(entry, index)]
	button.flat = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 13)
	_show_group(button, str(entry.label), _is_open(ctx, entry, index))
	button.pressed.connect(_toggle_group.bind(button, ctx, entry, index))
	ctx.box.add_child(button)


static func _show_group(button: Button, label: String, open: bool) -> void:
	button.text = ("▼ " if open else "▶ ") + label


static func _toggle_group(button: Button, ctx: Dictionary, entry: Dictionary, index: int) -> void:
	var folds: Dictionary = ctx.board.get_meta(FOLDS, {})
	var open := not _is_open(ctx, entry, index)
	folds[_fold_key(ctx, entry, index)] = open
	ctx.board.set_meta(FOLDS, folds)
	_show_group(button, str(entry.label), open)
	_apply_visibility(ctx)


static func _separator_row(ctx: Dictionary, entry: Dictionary, index: int) -> void:
	var line := VBoxContainer.new()
	line.name = "StoryScriptSeparator_%s_%s" % [ctx.group, _node_key(entry, index)]
	line.add_child(HSeparator.new())
	if not str(entry.label).is_empty():
		var label := Label.new()
		label.text = entry.label
		label.add_theme_font_size_override("font_size", 12)
		line.add_child(label)
	ctx.box.add_child(line)


# 条件の左辺の数。分からないときは null（その条件は無視する）。
static func _condition_value(ctx: Dictionary, name: String, stored: Dictionary) -> Variant:
	for entry: Dictionary in ctx.parsed.items:
		if str(entry.get("name", "")) != name or not entry.type in ["check", "select", "file", "folder"]:
			continue
		var value: Variant = _value(entry, stored)
		if entry.type in ["file", "folder"]:
			return 0.0 if str(value).is_empty() else 1.0
		if value is bool or value is int or value is float:
			return float(value)
		return null
	return {"filter": 0.0, "input": 1.0, "output": 1.0}.get(name)


# どれか1つの条件でも満たせば隠す。
static func _is_hidden(ctx: Dictionary, entry: Dictionary, stored: Dictionary) -> bool:
	for condition: Dictionary in entry.get("hide", []):
		if condition.has("always"):
			return true
		var left: Variant = _condition_value(ctx, condition.left, stored)
		if left == null:
			continue
		var right: float = condition.value
		match str(condition.op):
			"==":
				if left == right:
					return true
			"~=":
				if left != right:
					return true
			">":
				if left > right:
					return true
			"<":
				if left < right:
					return true
	return false


# まとまりは次の group まで。隠れた --group@ は、その場所でまとまりが終わるのと同じ扱い。
static func _apply_visibility(ctx: Dictionary) -> void:
	var stored := Header.stored_of(ctx.item.get("script_values"), ctx.block)
	var open := true
	for row: Dictionary in ctx.rows:
		var entry: Dictionary = row.entry
		var shown := not _is_hidden(ctx, entry, stored)
		match str(entry.type):
			"group":
				open = _is_open(ctx, entry, int(row.index)) if shown else true
			"group_end":
				open = true
			_:
				shown = shown and open
		for control: Control in row.controls:
			if is_instance_valid(control):
				control.visible = shown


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
	# ファイルの選択を開いたまま欄が作り直された時は、古い欄に触らない。
	if is_instance_valid(ctx.box):
		_sync_reset(ctx)
		_apply_visibility(ctx)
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
	_refill(ctx)


# 読み結果は同じなので、印を消して欄を作り直す。
static func _refill(ctx: Dictionary) -> void:
	if not is_instance_valid(ctx.box):
		return
	ctx.box.remove_meta(&"signature")
	update(ctx.box, ctx.board, ctx.item, ctx.group)
