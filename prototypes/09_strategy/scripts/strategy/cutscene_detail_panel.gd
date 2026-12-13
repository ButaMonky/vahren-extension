# テキスト、色、時間制御の独立した編集面。
# 設定欄の選択に対応する入力部品を参照し、同じ編集履歴を使う。
extends VBoxContainer

const Dropper := preload("cutscene_eyedropper.gd")
var dropper: Dropper.Icon
var captures: Array[Dropper] = []
const Palettes := preload("cutscene_color_palettes.gd")
const CutscenePicker := preload("cutscene_color_picker.gd")
const Ease := preload("cutscene_time_control.gd")
const ColorTagHint := preload("cutscene_color_tag_hint.gd")
var board: Variant
var panel_id: String
var source: Variant
var title := Label.new()
var text_box: TextEdit
var picker: CutscenePicker
var palettes: Palettes
var hint: Label
var angle_dialog: ConfirmationDialog
var degrees: SpinBox
var targets: MenuButton
var _colors: Array[Dictionary] = []
var _color_group := {}
var graph: Ease
const CurvePresets := preload("cutscene_curve_presets.gd")
var curve_presets: CurvePresets
var _curve_clipboard: Array[Array] = []
var auto_open := false
var _updating := false


# パネルの見出しと入力領域を組み立てる。
func setup(editor: Control, id: String) -> void:
	board = editor
	panel_id = id
	add_theme_constant_override("separation", 1)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 23
	add_child(header)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	title.add_theme_font_size_override("font_size", 12)
	header.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.add_theme_font_size_override("font_size", 12)
	close.pressed.connect(func(): board._panel_layout._set_open.call_deferred(panel_id, false))
	header.add_child(close)
	match id:
		"text":
			text_box = TextEdit.new()
			text_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			text_box.size_flags_vertical = SIZE_EXPAND_FILL
			text_box.custom_minimum_size = Vector2(120, 66)
			text_box.context_menu_enabled = false
			var face := StyleBoxFlat.new()
			face.bg_color = Color("202020")
			face.border_color = Color("8c8c8c")
			face.set_border_width_all(1)
			text_box.add_theme_stylebox_override("normal", face)
			text_box.add_theme_stylebox_override("read_only", face)
			text_box.text_changed.connect(_send_text)
			# 色の印（<#…>）の中で Ctrl＋Space を押すとプリセット色の候補を出す。
			text_box.gui_input.connect(_text_key)
			add_child(text_box)
		"color":
			board.tree_exiting.connect(stop_sampling)
			board.visibility_changed.connect(stop_sampling)
			dropper = Dropper.Icon.new()
			header.add_child(dropper)
			header.move_child(dropper, 1)
			dropper.pressed.connect(_sample_from_header)
			palettes = Palettes.new()
			header.add_child(palettes)
			header.move_child(palettes, 1)
			targets = MenuButton.new()
			targets.name = &"StoryColorTargets"
			targets.tooltip_text = "編集する色を選択"
			targets.disabled = true
			targets.flat = true
			title.add_child(targets)
			title.mouse_filter = Control.MOUSE_FILTER_PASS
			targets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			targets.about_to_popup.connect(_list_colors)
			targets.get_popup().id_pressed.connect(_choose_color)
			title.draw.connect(_draw_color_icon)
			hint = Label.new()
			hint.name = &"StoryColorHint"
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint.add_theme_font_size_override("font_size", 12)
			add_child(hint)
			var scroll := ScrollContainer.new()
			scroll.size_flags_vertical = SIZE_EXPAND_FILL
			scroll.custom_minimum_size = Vector2(160, 75)
			add_child(scroll)
			picker = CutscenePicker.new()
			picker.palettes = palettes
			palettes.palette_changed.connect(picker.queue_redraw)
			picker.size_flags_horizontal = SIZE_EXPAND_FILL
			picker.color_changed.connect(_send_color)
			scroll.add_child(picker)
		"curve":
			targets = MenuButton.new()
			targets.name = &"StoryCurveTargets"
			targets.tooltip_text = "時間制御の設定対象を選択"
			targets.flat = true
			title.add_child(targets)
			title.mouse_filter = Control.MOUSE_FILTER_PASS
			targets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			targets.about_to_popup.connect(_list_curves)
			targets.get_popup().index_pressed.connect(_choose_curve)
			curve_presets = CurvePresets.new()
			curve_presets.panel = self
			header.add_child(curve_presets)
			header.move_child(curve_presets, 1)
			graph = Ease.new()
			graph.size_flags_vertical = SIZE_EXPAND_FILL
			add_child(graph)
			graph.context_requested.connect(_open_graph_context)
			graph.changed.connect(_send_curve)
			graph.edit_started.connect(board._begin_edit_group)
			graph.edit_finished.connect(board._finish_edit_group)
			auto_open = true
	bind_source(null)


# 共通の見出し色を使う。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	draw_rect(Rect2(0, 0, size.x, 23), Color("393939"))


# 色設定の見出しに色相環を描く。
func _draw_color_icon() -> void:
	for i in 24:
		var angle := -TAU * i / 24
		title.draw_arc(Vector2(12, title.size.y / 2), 5, angle, angle - 0.3, 3, Color.from_hsv(i / 24.0, 1, 1), 4, true)


# オブジェクト設定に現れた順で登録し、詳細欄の基準値・キー値は同じ一項目にまとめる。
func add_color_target(caption: String, prop: String, button: ColorPickerButton = null) -> void:
	_colors.append({"caption": caption, "prop": prop, "button": button})
	targets.disabled = false
	_update_color_hint()


func clear_color_targets() -> void:
	if not targets:
		return
	targets.get_popup().hide()
	targets.get_popup().clear()
	targets.disabled = true
	_colors.clear()
	_update_color_hint()


# 色相環を出せないときの案内。物を選んでいないときと、色の項目が無い物のとき。
func _update_color_hint() -> void:
	if not hint:
		return
	hint.text = ""
	if not is_instance_valid(source) and board._current().is_empty():
		hint.text = "オブジェクトを選ぶと、ここで色を変えられます。"
	elif not is_instance_valid(source) and _colors.is_empty():
		hint.text = "このオブジェクトには色の項目がありません。"
	hint.visible = hint.text != ""


func _list_colors() -> void:
	var menu := targets.get_popup()
	menu.clear()
	for i in _colors.size():
		var item := _colors[i]
		menu.add_radio_check_item(item.caption, i)
		var active := false
		if is_instance_valid(source):
			active = source == item.button if item.prop == "" else source.get_meta("color_channel", "") == item.prop
		menu.set_item_checked(i, active)


func _choose_color(index: int) -> void:
	if index < 0 or index >= _colors.size():
		return
	var item := _colors[index]
	if item.prop != "":
		if _color_group.is_empty():
			board._open_row_color(item.prop)
		else:
			board._open_selected_color(item.prop)
	elif is_instance_valid(item.button) and board._fields.is_ancestor_of(item.button):
		bind_source(item.button, item.caption)


# 複数の色欄では最後にフォーカスした欄を対象にする。
func offer_color(button: ColorPickerButton, caption: String, active: bool) -> void:
	if active:
		button.set_meta("color_channel", board.channel)
		if board._property_rows.has(board.channel):
			caption = board._row_title(board.channel, board._current())
	else:
		add_color_target(caption, "", button)
	button.focus_entered.connect(bind_source.bind(button, caption))
	if active or not is_instance_valid(source):
		bind_source(button, caption)


# 以前の部品の通知を切り、現在の値だけ写す。
func bind_source(control: Variant, caption := "") -> void:
	if is_instance_valid(source):
		if panel_id == "curve":
			graph.finish_drag()
		match panel_id:
			"text": source.text_changed.disconnect(_read_text)
			"color": source.color_changed.disconnect(_read_color)
			"curve": source.changed.disconnect(_read_curve)
	_color_group.clear()
	source = control
	var icon: String = {"text": "T", "color": "◉", "curve": "◷"}[panel_id]
	title.text = " " + icon + "  " + board._panel_layout.TITLES[panel_id] + ("  [" + caption + "]" if caption else "")
	if panel_id == "color":
		var kind: String = board._current().get("kind", "")
		var label: String = board.Cuts.KINDS.get(kind, "色設定")
		title.text = "      " + (label + " [" + caption + "]" if caption else "色設定")
		targets.accessibility_name = title.text.strip_edges()
		title.queue_redraw()
	title.modulate = Color.WHITE if source else Color.GRAY
	match panel_id:
		"text":
			text_box.editable = source != null
			_read_text()
			if source:
				source.text_changed.connect(_read_text)
				source.focus_entered.connect(_show_on_focus)
		"color":
			stop_sampling()
			dropper.disabled = source == null
			picker.visible = source != null
			if source:
				_read_color(source.color)
				source.color_changed.connect(_read_color)
			_update_color_hint()
		"curve":
			_update_curve_title()
			graph.visible = source != null
			if source:
				_read_curve(source._kind, source._handles)
				source.changed.connect(_read_curve)
				_show_on_focus()


# 設定欄の本文を選択したときの自動表示。
func _show_on_focus() -> void:
	if auto_open and board._panel_layout._closed.has(panel_id):
		_open_for.call_deferred(source)


# 再配置で入力中の欄が一度ツリーを離れても、同じ対象ならフォーカスを戻す。
func _open_for(expected: Control) -> void:
	if not is_instance_valid(expected) or source != expected or not board._panel_layout._closed.has(panel_id):
		return
	var focus := expected.get_viewport().gui_get_focus_owner()
	board._panel_layout._set_open(panel_id, true)
	if is_instance_valid(focus) and focus.is_visible_in_tree():
		focus.grab_focus()


# 色の連続操作をマウスを離したところで一つの履歴にまとめる。
func _input(event: InputEvent) -> void:
	if panel_id != "color" or not is_visible_in_tree() or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if event.pressed and (not picker.is_visible_in_tree() or not hovered or (hovered != picker and not picker.is_ancestor_of(hovered))):
		return
	board._pointer_edit_input(event, picker)


# 書き込み中に相手側のカーソルを移動させない。
func _read_text() -> void:
	var value: String = source.text if is_instance_valid(source) else ""
	if text_box.text != value:
		text_box.text = value
		text_box.clear_undo_history()


func _text_key(event: InputEvent) -> void:
	if ColorTagHint.handle_key(text_box, event):
		text_box.accept_event()


# 本文の反映は設定欄の変更処理に一本化する。
func _send_text() -> void:
	if is_instance_valid(source) and source.text != text_box.text:
		source.text = text_box.text
		source.text_changed.emit()


# 時間移動後に見出しを押した場合も、その時刻のキーを改めて選ぶ。
func _sample_from_header() -> void:
	if not is_instance_valid(source):
		return
	var prop: String = source.get_meta("color_channel", "")
	if prop.is_empty() or not _color_group.is_empty():
		start_sampling()
	else:
		board._open_row_color(prop, true)


# 元の設定欄を切り替えた場合は採色を取り消す。
func start_sampling() -> void:
	if not is_instance_valid(source) or not captures.is_empty():
		return
	var windows: Array = [board.get_window()] + board._panel_layout._windows.values()
	for window: Window in windows:
		if not window.visible:
			continue
		var overlay := Dropper.new()
		if window == board.get_window():
			overlay.bounds = board
		overlay.picked.connect(_sample_color)
		overlay.cancelled.connect(stop_sampling)
		captures.append(overlay)
		window.add_child(overlay)


func stop_sampling() -> void:
	for overlay in captures:
		if is_instance_valid(overlay):
			overlay.hide()
			overlay.queue_free()
	captures.clear()


func _sample_color(value: Color) -> void:
	stop_sampling()
	if not is_instance_valid(source):
		return
	var prop: String = source.get_meta("color_channel", "")
	var track: Dictionary = board._current()
	var keys: Array = track.get("keys", {}).get(prop, [])
	if not keys.is_empty():
		var index: int = board._camera_key_at(keys, board._key_time(track))
		if index < 0 or index != board.selected_key or not board._time_in_track(track, board.time):
			return
	var result := Color(value, source.color.a)
	picker.color = result
	_send_color(result)


# カラーサークルと選択欄を同期する。
func _read_color(value: Color) -> void:
	if not _updating:
		picker.color = value


func set_color_group(targets_by_id: Dictionary) -> void:
	_color_group = targets_by_id.duplicate()
	title.text += " ×%d" % _color_group.size()
	targets.accessibility_name = title.text.strip_edges()


# 色の通知を一度だけ送る。
func _send_color(value: Color) -> void:
	if not _color_group.is_empty() and is_instance_valid(source):
		var prop: String = source.get_meta("color_channel", "")
		if board._change_selected_color(prop, _color_group, value, picker.edit_part):
			source.color = value
		else:
			bind_source(null, "色設定を開き直してください")
		return
	if is_instance_valid(source) and source.color != value:
		_updating = true
		source.color = value
		source.color_changed.emit(value)
		_updating = false


# 現在の帯で設定欄から編集できる区間だけを列挙する。
func _curve_choices() -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	var track: Dictionary = board._current()
	if track.is_empty() or track.get("locked", false) or track.get("keys", {}).is_empty():
		return choices
	var origin: float = board.Cuts.key_origin(track)
	for prop: String in board._current_channels():
		var keys: Array = track.keys.get(prop, [])
		var start := choices.size()
		for i in range(keys.size() - 1):
			var key: Array = keys[i]
			if key.size() < 3 or key[2] not in ["curve", "in", "out", "inout"]:
				continue
			var at := origin + float(key[0])
			if not board._time_in_track(track, at) or board.Cuts.is_discrete_channel(prop, key[1]):
				continue
			var method: String = "直線移動(時間制御)" if key[2] == "curve" else board.Terms.text("motion." + str(key[2]))
			var label := "[%s] %s" % [board._row_title(prop, track), method]
			choices.append({"track": track.id, "prop": prop, "index": i, "at": at, "label": label})
		if choices.size() - start > 1:
			for j in range(start, choices.size()):
				choices[j].label += "　%.3f秒～" % choices[j].at
	return choices


func _active_curve(item: Dictionary) -> bool:
	return is_instance_valid(source) and board.channel == item.prop and board.selected_key == item.index


func _update_curve_title() -> void:
	curve_presets.bind_target()
	var menu := targets.get_popup()
	menu.hide()
	menu.clear()
	var choices := _curve_choices()
	title.text = " ◷  時間制御編集"
	targets.disabled = choices.is_empty()
	for item in choices:
		if _active_curve(item):
			var kind: String = board._current().kind
			title.text = " ◷  %s %s" % [board.Cuts.KINDS[kind], item.label]
			break
	title.modulate = Color.GRAY if targets.disabled else Color.WHITE
	targets.accessibility_name = title.text.strip_edges()
	targets.tooltip_text = title.text.strip_edges() + "　設定対象を選択" if not choices.is_empty() else "時間制御の設定対象なし"


func _list_curves() -> void:
	var menu := targets.get_popup()
	menu.clear()
	for item in _curve_choices():
		menu.add_radio_check_item(item.label)
		menu.set_item_checked(menu.item_count - 1, _active_curve(item))
		menu.set_item_metadata(menu.item_count - 1, item)


func _choose_curve(index: int) -> void:
	var menu := targets.get_popup()
	if index < 0 or index >= menu.item_count:
		return
	var item: Dictionary = menu.get_item_metadata(index)
	if _active_curve(item) or not _curve_choices().has(item):
		return
	board._finish_current_gesture()
	board.channel = item.prop
	board.selected_key = item.index
	board._key_selection.clear()
	board._rebuild()
	board._timeline.queue_redraw()


# 設定欄で選択した区間をグラフへ写す。
func _read_curve(kind: String, handles: Array) -> void:
	if _updating:
		return
	if graph._kind != kind:
		_update_curve_title()
	graph.set_segment(kind, handles)
	graph._coordinates.hide()
	graph._progress_label.hide()
	graph._preset.hide()
	graph._graph.size_flags_vertical = SIZE_EXPAND_FILL


# 制御点のドラッグを設定欄に送る。
func _send_curve(kind: String, handles: Array) -> void:
	if is_instance_valid(source):
		_updating = true
		var changed_method: bool = source._kind != kind
		source.set_segment(kind, handles)
		source.changed.emit(kind, handles)
		if changed_method:
			_update_curve_title()
		graph._coordinates.hide()
		_updating = false


# 右クリック時の項目と全区間を記録。コピーするのは補間設定だけで、時刻や値は含めない。
func _curve_target() -> Dictionary:
	if not is_instance_valid(source):
		return {}
	var track: Dictionary = board._current()
	if track.is_empty() or track.get("locked", false):
		return {}
	var keys: Array = track.get("keys", {}).get(board.channel, [])
	var indices: Array[int] = []
	var times: Array[Vector2] = []
	for choice in _curve_choices():
		if choice.prop == board.channel:
			var i: int = choice.index
			indices.append(i)
			times.append(Vector2(keys[i][0], keys[i + 1][0]))
	if not indices.has(board.selected_key):
		return {}
	return {"source": source.get_instance_id(), "track": track.id, "prop": board.channel,
		"index": board.selected_key, "indices": indices, "times": times}


func _curve_clipboard_menu(menu: PopupMenu) -> void:
	var target := _curve_target()
	if target.is_empty():
		return
	menu.set_item_disabled(2, false)
	var count: int = target.indices.size()
	menu.set_item_disabled(3, _curve_clipboard.size() != count)
	menu.set_item_tooltip(2, "この項目の時間制御をすべてコピー（%d区間）" % count)
	if _curve_clipboard.is_empty():
		menu.set_item_tooltip(3, "時間制御を先にコピーしてください。")
	elif count != _curve_clipboard.size():
		menu.set_item_tooltip(3, "時間制御の区間数が異なります（コピー元%d、貼り付け先%d）。" % [_curve_clipboard.size(), count])
	else:
		menu.set_item_tooltip(3, "キーの時刻と値を保ち、時間制御を貼り付け（%d区間）" % count)
	menu.index_pressed.connect(_curve_clipboard_action.bind(target))


func _curve_clipboard_action(index: int, target: Dictionary) -> void:
	if index not in [2, 3] or target != _curve_target():
		return
	var keys: Array = board._current().keys[target.prop]
	if index == 2:
		_curve_clipboard.clear()
		for i: int in target.indices:
			_curve_clipboard.append(keys[i].slice(2, 4, 1, true))
		return
	if _curve_clipboard.size() != target.indices.size():
		return
	board._finish_current_gesture()
	var before: Dictionary = board._edit_view()
	for j in _curve_clipboard.size():
		var key: Array = keys[target.indices[j]]
		key.resize(2)
		key.append_array(_curve_clipboard[j].duplicate(true))
	board._rebuild()
	board._changed("時間制御を貼り付け", before)


# 右ドラッグ判定に使った押下位置にメニューを開く。
func _open_graph_context() -> void:
	var view := graph._graph as Ease.TimeGraph
	open_context(view.get_global_transform_with_canvas() * view._start)


# 実機と同じ位置にオプションと配置メニューを置く。
func open_context(point := Vector2.INF) -> void:
	if panel_id == "color" and picker.is_visible_in_tree() and get_window().gui_get_hovered_control() == picker:
		var local: Vector2 = point - picker.global_position
		if picker.palette.has_point(local):
			var cell := Vector2i((local - picker.palette.position) * 8 / picker.palette.size)
			palettes.edit_cell(cell.y * 8 + cell.x, picker.color)
			get_viewport().set_input_as_handled()
			return
	var menu := PopupMenu.new()
	var options := PopupMenu.new()
	match panel_id:
		"text":
			options.add_check_item("テキストオブジェクトのフォーカス時にウィンドウを表示")
		"color":
			options.add_item("カラーサークルの基準角度")
			options.add_check_item("カラーコードを常に表示")
			options.set_item_checked(1, picker.hex_visible)
			options.id_pressed.connect(_color_option, CONNECT_DEFERRED)
		"curve":
			for label in ["制御点を追加", "制御点を削除", "コピー", "貼り付け", "中間点の位置を表示", "中間点の時間を表示"]:
				menu.add_item(label)
				menu.set_item_disabled(menu.item_count - 1, true)
			_curve_clipboard_menu(menu)
			menu.add_submenu_node_item("拡大表示", graph.zoom_menu())
			options.add_check_item("時間制御の設定対象へ変更した時にウィンドウを表示")
			options.add_check_item("時間制御へ変更した時に中間点と制御点のリンクを有効にする")
			options.set_item_disabled(1, true)
	if panel_id != "color":
		options.set_item_checked(0, auto_open)
		options.id_pressed.connect(func(_id: int): auto_open = not auto_open)
	menu.add_submenu_node_item("オプション", options)
	if panel_id == "curve" and point.is_finite():
		var window := get_window()
		menu.about_to_popup.connect(func():
			menu.position = Vector2i(point if window.gui_embed_subwindows else window.get_screen_transform() * point)
		)
	board._panel_layout.append_menu(menu, panel_id)
	board._panel_layout._show_popup(menu, panel_id)


func _color_option(id: int) -> void:
	if id == 1:
		picker.hex_visible = not picker.hex_visible
		return
	if not is_instance_valid(angle_dialog):
		angle_dialog = ConfirmationDialog.new()
		angle_dialog.title = "カラーサークルの基準角度"
		angle_dialog.ok_button_text = "決定"
		angle_dialog.cancel_button_text = "キャンセル"
		add_child(angle_dialog)
		degrees = SpinBox.new()
		degrees.min_value = 0
		degrees.max_value = 359
		degrees.suffix = "°"
		degrees.accessibility_name = "色相環の上端の色相"
		angle_dialog.add_child(degrees)
		angle_dialog.confirmed.connect(_set_circle_angle)
	degrees.value = picker.circle_angle
	angle_dialog.popup_centered(Vector2i(310, 108))
	degrees.get_line_edit().grab_focus()
	degrees.get_line_edit().select_all()


func _set_circle_angle() -> void:
	degrees.apply()
	picker.circle_angle = roundi(degrees.value)
