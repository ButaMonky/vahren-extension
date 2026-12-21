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
var _text_track: Dictionary = {}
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
const TimeCurve := preload("cutscene_time_curve.gd")
const Motion := preload("cutscene_motion.gd")
const MovementMenu := preload("cutscene_movement_menu.gd")
const BandPoints := preload("cutscene_band_points.gd")
# 時間制御の右クリックの項目（並びは AviUtl2 と同じ。押したときは番号でなくこの値で見分ける）。
enum CurveMenu {ADD, REMOVE, COPY, PASTE, POSITION, TIME, LINK}
var curve_presets: CurvePresets
var _curve_clipboard: Array[Array] = []
# 物全体の時間制御の写し（点の並び）。
var _whole_clipboard: Array = []
# 物全体の時間制御を編集中の項目（board.channel）と、その帯。空なら区間の曲線か未選択。
var curve_channel := ""
var _curve_track := ""
# オプション「時間制御へ変更した時に中間点と制御点のリンクを有効にする」。【未確認】AviUtl2 の既定値。
var link_on_change := false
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
			graph.points_edited.connect(_drag_whole_curve)
			graph.seek_requested.connect(_seek_curve)
			graph.points_model = _curve_model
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
	# 隠れて作り置きしている設定欄の色は、今の色設定には足さず、作り置きの側に覚えさせる。
	if board._preparing_inspector:
		board._prepared_colors.append({"caption": caption, "prop": prop, "button": button})
		return
	_colors.append({"caption": caption, "prop": prop, "button": button})
	targets.disabled = false
	_update_color_hint()


func clear_color_targets() -> void:
	if board._preparing_inspector:
		return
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
		# 基準値と区別し、入力欄の通知先になっている帯とキーそのものを覚える。
		if caption == "キーの値":
			var track: Dictionary = board._current()
			button.set_meta("color_track", track)
			button.set_meta("color_key", track.keys[board.channel][board.selected_key])
		if board._property_rows.has(board.channel):
			caption = board._row_title(board.channel, board._current())
	else:
		add_color_target(caption, "", button)
	button.focus_entered.connect(bind_source.bind(button, caption))
	if active or not is_instance_valid(source):
		bind_source(button, caption)


# 以前の部品の通知を切り、現在の値だけ写す。
func bind_source(control: Variant, caption := "") -> void:
	# 隠れて設定欄を作り置きしている間は、今つながっている欄（本文の取り消し履歴など）をそのままにする。
	if board._preparing_inspector:
		return
	if panel_id == "curve":
		if graph._graph != null:
			graph._graph._finish_points()
		curve_channel = ""
		_curve_track = ""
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
		_sync_color_window()
	title.modulate = Color.WHITE if source else Color.GRAY
	match panel_id:
		"text":
			board._panel_layout.set_window_title(panel_id, "テキスト編集 [テキスト]" if source else "テキスト編集")
			# 欄は同じ帯でも再生成される。親子でIDが重なるため帯の実体で判定する。
			var track: Dictionary = board._current() if source else {}
			if not is_same(_text_track, track):
				text_box.clear_undo_history()
			_text_track = track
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


# テキストの色は実機の別窓で使われる短い表記にする。
func _sync_color_window() -> void:
	var caption := title.text.strip_edges() if source else "色設定"
	if board._current().get("kind", "") == "text":
		caption = caption.replace("[文字の色]", "[文字色]")
	board._panel_layout.set_window_title(panel_id, caption)


func set_color_group(targets_by_id: Dictionary) -> void:
	_color_group = targets_by_id.duplicate()
	title.text += " ×%d" % _color_group.size()
	_sync_color_window()
	targets.accessibility_name = title.text.strip_edges()


# 時刻移動では入力欄が残る。別のコマや作り直されたキーには書き込まない。
func _current_color_key() -> bool:
	var prop: String = source.get_meta("color_channel")
	var track: Dictionary = board._current()
	if board.channel != prop or not is_same(track, source.get_meta("color_track")) or track.get("locked", false):
		return false
	if not board._time_in_track(track, board.time):
		return false
	var keys: Array = track.get("keys", {}).get(prop, [])
	var index: int = board._camera_key_at(keys, board._key_time(track))
	return index >= 0 and index == board.selected_key and is_same(keys[index], source.get_meta("color_key"))


# 色の通知を一度だけ送る。
func _send_color(value: Color) -> void:
	if not _color_group.is_empty() and is_instance_valid(source):
		var prop: String = source.get_meta("color_channel", "")
		if board._change_selected_color(prop, _color_group, value, picker.edit_part):
			source.color = value
		else:
			bind_source(null, "色設定を開き直してください")
		return
	if is_instance_valid(source) and source.has_meta("color_key") and not _current_color_key():
		# 非表示になった欄にはボタンの解放が届かず、次の操作にドラッグが残る。
		picker._drag = ""
		for field in picker.fields:
			if field.held:
				field.held = false
				field.set_process_input(false)
		if board._pointer_owner == picker:
			board._finish_pointer_edit(board._pointer_gesture)
		picker.color = source.color
		bind_source(null, "編集するキーを選択してください")
		return
	if is_instance_valid(source) and source.color != value:
		_updating = true
		source.color = value
		source.color_changed.emit(value)
		_updating = false


# 現在の帯で時間制御編集の対象にできるものを列挙する。
# 時間制御の方法（直線移動(時間制御)・補間移動(時間制御)・回転）は項目ごとに1つ（物全体の曲線）。
# ベジェ移動・加速移動等の区間の曲線は、以前どおり区間ごと。
func _curve_choices() -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	var track: Dictionary = board._current()
	if track.is_empty() or track.get("locked", false) or track.get("keys", {}).is_empty():
		return choices
	var origin: float = board.Cuts.key_origin(track)
	for prop: String in board._current_channels():
		var keys: Array = track.keys.get(prop, [])
		if keys.size() >= 2 and not board.Cuts.is_discrete_channel(prop, keys[0][1]):
			for i in range(keys.size() - 1):
				var method := Motion._method(keys[i])
				if method in Motion.TIMED:
					choices.append({"track": track.id, "prop": prop, "index": i, "whole": true, "curve": Motion.curve_channel(prop, method),
						"label": "[%s] %s" % [board._row_title(prop, track), _method_name(method)]})
					break
		var start := choices.size()
		for i in range(keys.size() - 1):
			var key: Array = keys[i]
			if key.size() < 3 or key[2] not in ["curve", "in", "out", "inout"]:
				continue
			var at := origin + float(key[0])
			if not board._time_in_track(track, at) or board.Cuts.is_discrete_channel(prop, key[1]):
				continue
			var label := "[%s] %s" % [board._row_title(prop, track), board.Terms.text("motion." + str(key[2]))]
			choices.append({"track": track.id, "prop": prop, "index": i, "at": at, "label": label})
		if choices.size() - start > 1:
			for j in range(start, choices.size()):
				choices[j].label += "　%.3f秒～" % choices[j].at
	return choices


static func _method_name(method: String) -> String:
	for item: Array in MovementMenu.ITEMS:
		if item[1] == method:
			return item[0]
	return method


func _active_curve(item: Dictionary) -> bool:
	if item.get("whole", false):
		return not curve_channel.is_empty() and board.channel == item.prop
	return is_instance_valid(source) and board.channel == item.prop and board.selected_key == item.index


# 実機記録のある「同じ直線の時間制御を使う位置3軸」だけ、見出しにまとまりを示す。
# 回転の保存先、混在する方式、候補一覧で選ぶ軸の名前は変えない。
func _curve_caption(item: Dictionary, track: Dictionary) -> String:
	if not item.get("whole", false) or item.prop not in MovementMenu.AXES \
			or not board._movement_groups.get(track.id, false):
		return item.label
	for axis: String in MovementMenu.AXES:
		var keys: Array = track.get("keys", {}).get(axis, [])
		if keys.size() < 2:
			return item.label
		for i in range(keys.size() - 1):
			if Motion._method(keys[i]) != "linear_curve":
				return item.label
	return "[X,Y,Z] " + _method_name("linear_curve")


func _update_curve_title() -> void:
	curve_presets.bind_target()
	var menu := targets.get_popup()
	menu.hide()
	menu.clear()
	refresh_curve_caption()


# グループ切替では、開いている対象メニューやプリセットの編集中状態を閉じない。
func refresh_curve_caption() -> void:
	var choices := _curve_choices()
	var caption := "時間制御"
	targets.disabled = choices.is_empty()
	for item in choices:
		if _active_curve(item):
			var track: Dictionary = board._current()
			caption = "%s %s" % [board.Cuts.KINDS[track.kind], _curve_caption(item, track)]
			break
	board._panel_layout.set_window_title(panel_id, caption)
	title.text = " ◷  " + ("時間制御編集" if caption == "時間制御" else caption)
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
		# 見出しの帯全体は別のコピー操作で扱い、貼り付け区間には数えない。
		if choice.prop == board.channel and not choice.get("whole", false):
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
	var copy := menu.get_item_index(CurveMenu.COPY)
	var paste := menu.get_item_index(CurveMenu.PASTE)
	menu.set_item_disabled(copy, false)
	var count: int = target.indices.size()
	menu.set_item_disabled(paste, _curve_clipboard.size() != count)
	menu.set_item_tooltip(copy, "この項目の時間制御をすべてコピー（%d区間）" % count)
	if _curve_clipboard.is_empty():
		menu.set_item_tooltip(paste, "時間制御を先にコピーしてください。")
	elif count != _curve_clipboard.size():
		menu.set_item_tooltip(paste, "時間制御の区間数が異なります（コピー元%d、貼り付け先%d）。" % [_curve_clipboard.size(), count])
	else:
		menu.set_item_tooltip(paste, "キーの時刻と値を保ち、時間制御を貼り付け（%d区間）" % count)
	menu.id_pressed.connect(_curve_clipboard_action.bind(target))


func _curve_clipboard_action(id: int, target: Dictionary) -> void:
	if id not in [CurveMenu.COPY, CurveMenu.PASTE] or target != _curve_target():
		return
	var keys: Array = board._current().keys[target.prop]
	if id == CurveMenu.COPY:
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
			# AviUtl2 と同じ並び：追加・削除／リンク／コピー・貼り付け／中間点の表示2つ・拡大表示／オプション。
			# リンク中は追加・削除が中間点の操作になり、名前も「中間点を追加」「中間点を削除」になる。
			var linked := _whole_linked()
			menu.add_item("中間点を追加" if linked else "制御点を追加", CurveMenu.ADD)
			menu.add_item("中間点を削除" if linked else "制御点を削除", CurveMenu.REMOVE)
			for id: int in [CurveMenu.ADD, CurveMenu.REMOVE]:
				menu.set_item_disabled(menu.get_item_index(id), true)
			menu.add_separator()
			if not curve_channel.is_empty():
				menu.add_check_item("中間点と制御点をリンク", CurveMenu.LINK)
				menu.set_item_disabled(menu.get_item_index(CurveMenu.LINK), true)
				menu.add_separator()
			menu.add_item("コピー", CurveMenu.COPY)
			menu.add_item("貼り付け", CurveMenu.PASTE)
			for id: int in [CurveMenu.COPY, CurveMenu.PASTE]:
				menu.set_item_disabled(menu.get_item_index(id), true)
			menu.add_separator()
			# T4：中間点の位置・時間の表示の切り替え（既定は両方 有効）。
			menu.add_check_item("中間点の位置を表示", CurveMenu.POSITION)
			menu.set_item_checked(menu.get_item_index(CurveMenu.POSITION), graph.show_section_position)
			menu.add_check_item("中間点の時間を表示", CurveMenu.TIME)
			menu.set_item_checked(menu.get_item_index(CurveMenu.TIME), graph.show_section_time)
			menu.id_pressed.connect(func(id: int):
				if id == CurveMenu.POSITION:
					graph.set_section_display(not graph.show_section_position, graph.show_section_time)
				elif id == CurveMenu.TIME:
					graph.set_section_display(graph.show_section_position, not graph.show_section_time))
			if curve_channel.is_empty():
				_curve_clipboard_menu(menu)
			else:
				_whole_curve_menu(menu)
			menu.add_submenu_node_item("拡大表示", graph.zoom_menu())
			menu.add_separator()
			options.add_check_item("時間制御の設定対象へ変更した時にウィンドウを表示")
			options.add_check_item("時間制御へ変更した時に中間点と制御点のリンクを有効にする")
			options.set_item_checked(1, link_on_change)
	if panel_id == "curve":
		options.set_item_checked(0, auto_open)
		options.id_pressed.connect(func(id: int):
			if id == 1:
				link_on_change = not link_on_change
			else:
				auto_open = not auto_open)
	elif panel_id != "color":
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


# ---- 物全体の時間制御（項目ごとに1本の曲線） ----

# 設定欄で時間制御の方法のキーを選んだときに呼ぶ。prop は項目名。
func bind_curve(prop: String, caption := "") -> void:
	bind_source(null, caption)
	var track: Dictionary = board._current()
	if track.is_empty():
		return
	curve_channel = prop
	_curve_track = track.id
	graph.visible = true
	graph._coordinates.hide()
	graph._progress_label.hide()
	graph._preset.hide()
	graph._graph.size_flags_vertical = SIZE_EXPAND_FILL
	title.modulate = Color.WHITE
	_update_curve_title()
	if auto_open and board._panel_layout._closed.has(panel_id):
		_open_whole.call_deferred(prop, track.id)


func _open_whole(prop: String, id: String) -> void:
	if curve_channel == prop and _curve_track == id and board._panel_layout._closed.has(panel_id):
		var focus := get_viewport().gui_get_focus_owner()
		board._panel_layout._set_open(panel_id, true)
		if is_instance_valid(focus) and focus.is_visible_in_tree():
			focus.grab_focus()


func _process(_delta: float) -> void:
	if panel_id == "curve" and not curve_channel.is_empty() and graph.is_visible_in_tree():
		graph._graph.queue_redraw()


# 編集中の帯（別の帯や取り消し後の古い帯は使わない）。
func _whole_track() -> Dictionary:
	if curve_channel.is_empty():
		return {}
	var track: Dictionary = board._current()
	return track if not track.is_empty() and track.get("id") == _curve_track else {}


# 実際に曲線を持つ項目。回転の Y は X の曲線を使う。
func _curve_key(track: Dictionary) -> String:
	var keys: Array = track.get("keys", {}).get(curve_channel, [])
	var index: int = board.selected_key
	var method := Motion._method(keys[index]) if index >= 0 and index < keys.size() else "linear_curve"
	if method not in Motion.TIMED:
		for key: Array in keys:
			if Motion._method(key) in Motion.TIMED:
				method = Motion._method(key)
				break
	return Motion.curve_channel(curve_channel, method)


# グラフに渡す内容。
func _curve_model() -> Dictionary:
	var track := _whole_track()
	if track.is_empty():
		return {}
	var key := _curve_key(track)
	var ratios := []
	for entry: Array in TimeCurve.midpoint_ratios(track):
		ratios.append(entry[0])
	var points := TimeCurve.resolve(track, key)
	var link := TimeCurve.linked(track, key)
	var values := []
	for spot: Vector2 in TimeCurve.midpoint_positions(points, ratios, link):
		values.append(spot.y)
	var head: float = (float(board.time) - board.Cuts.key_origin(track)) / TimeCurve.span(track)
	# 再生位置は物の範囲の中にあるときだけ描く（AviUtl2 と同じ）。
	var inside: bool = float(board.time) >= float(track.get("start", 0.0)) and float(board.time) <= float(track.get("end", 0.0))
	return {"points": points, "link": link, "ratios": ratios, "values": values,
		"playhead": head if inside and head >= 0.0 and head <= 1.0 else -1.0, "locked": track.get("locked", false),
		"length": TimeCurve.span(track), "fps": float(board._timeline.FPS)}


# グラフの何も無い所を押した・押したまま動かした：再生位置をその時間（コマにそろえ、物の範囲に収める）へ動かす。
func _seek_curve(at: float) -> void:
	var track := _whole_track()
	if track.is_empty():
		return
	var fps: float = board._timeline.FPS
	var seconds: float = board.Cuts.key_origin(track) + at * TimeCurve.span(track)
	seconds = clampf(roundf(seconds * fps) / fps, float(track.get("start", 0.0)), float(track.get("end", seconds)))
	if not is_equal_approx(seconds, float(board.time)):
		board.seek_display(seconds)


# 書き込む項目。X・Y・Z をまとめて動かしているときは、時間制御を使う軸すべてに同じ曲線を入れる。
func _curve_targets(track: Dictionary) -> Array:
	var main := _curve_key(track)
	var result := [main]
	if main in MovementMenu.AXES and board._movement_groups.get(track.id, false):
		for axis: String in MovementMenu.AXES:
			var keys: Array = track.get("keys", {}).get(axis, [])
			if axis != main and keys.any(func(key: Array) -> bool: return Motion._method(key) in Motion.TIMED):
				result.append(axis)
	return result


func _store_whole(track: Dictionary, points: Array) -> void:
	var link := TimeCurve.linked(track, _curve_key(track))
	for target: String in _curve_targets(track):
		TimeCurve.store(track, target, points, link)


# 中間点の時刻（キーの時刻）を表示のコマにそろえる。
func _frame_offset(track: Dictionary, offset: float) -> float:
	var fps: float = board._timeline.FPS
	var origin: float = board.Cuts.key_origin(track)
	return roundf((origin + offset) * fps) / fps - origin


# リンク中は、制御点の時間の変更を中間点の移動として書く。順番が入れ替わる移動や帯の外へは動かさない。
func _move_linked_midpoints(track: Dictionary, points: Array) -> void:
	var before: Array = track.get("midpoints", []).duplicate()
	_place_linked_midpoints(track, points)
	BandPoints.sync_keys(track, before)


func _place_linked_midpoints(track: Dictionary, points: Array) -> void:
	var offsets: Array = track.get("midpoints", [])
	var ratios := TimeCurve.midpoint_ratios(track)
	var length := TimeCurve.span(track)
	# Shift でまとめて動かすときは複数の中間点が一度に動くので、先に全部の行き先を決めてから確かめる。
	var planned := offsets.duplicate()
	for i in ratios.size():
		if i + 1 >= points.size() - 1:
			break
		planned[ratios[i][1]] = _frame_offset(track, float(points[i + 1][0]) * length)
	var ordered := true
	for i in planned.size():
		if (i > 0 and planned[i] <= planned[i - 1] + 0.000001) or not BandPoints.inside(track, board.Cuts.key_origin(track) + planned[i]):
			ordered = false
			break
	if ordered:
		for i in planned.size():
			offsets[i] = planned[i]
		return
	for i in ratios.size():
		if i + 1 >= points.size() - 1:
			break
		var index: int = ratios[i][1]
		var offset: float = planned[index]
		var low: float = offsets[index - 1] if index > 0 else -INF
		var high: float = offsets[index + 1] if index + 1 < offsets.size() else INF
		if offset > low + 0.000001 and offset < high - 0.000001 and BandPoints.inside(track, board.Cuts.key_origin(track) + offset):
			offsets[index] = offset


# ドラッグ中の変更。履歴はグラフの edit_started / edit_finished でひとまとめにする。
func _drag_whole_curve(points: Array) -> void:
	var track := _whole_track()
	if track.is_empty() or track.get("locked", false):
		return
	if TimeCurve.linked(track, _curve_key(track)):
		_move_linked_midpoints(track, points)
	_store_whole(track, points)
	board._changed("時間制御を変更")


# 一度で終わる編集（追加・削除・リンク・貼り付け・プリセット）。
func _edit_whole(label: String, change: Callable) -> void:
	var track := _whole_track()
	if track.is_empty() or track.get("locked", false):
		return
	board._finish_current_gesture()
	var before: Dictionary = board._edit_view()
	var snapshot: Dictionary = track.duplicate(true)
	change.call(track)
	if track == snapshot:
		return
	board._changed(label, before)


func apply_whole_points(points: Array, label: String) -> void:
	_edit_whole(label, func(track: Dictionary): _store_whole(track, points))


# 制御点を足す。リンク中は中間点を足す（そこに結んだ制御点ができる）。
# リンクしていないときは AviUtl2 と同じく、右クリックした所（時間 at・値 value）に、
# 横向きの取っ手（長さは 1÷(今の点の数＋3)）を持つ点を置く（AviUtl2 の FUN_140069980）。
func _add_curve_point(at: float, value := -1.0) -> void:
	var current := _whole_track()
	if current.is_empty() or current.get("locked", false):
		return
	var channel_key := _curve_key(current)
	# 古いメニューからの追加でも、上限なら別のドラッグや履歴を確定する前に止める。
	if TimeCurve.resolve(current, channel_key).size() >= TimeCurve.MAX_POINTS:
		return
	_edit_whole("制御点を追加", func(track: Dictionary):
		var key := _curve_key(track)
		var length := TimeCurve.span(track)
		if TimeCurve.linked(track, key):
			var offset := _frame_offset(track, at * length)
			if BandPoints.can_add(track, board.Cuts.key_origin(track) + offset):
				var before: Array = track.get("midpoints", []).duplicate()
				TimeCurve.add_midpoint(track, offset)
				BandPoints.sync_keys(track, before)
			return
		var points := TimeCurve.resolve(track, key)
		var place := 1
		while place < points.size() - 1 and float(points[place][0]) < at:
			place += 1
		if at - float(points[place - 1][0]) < TimeCurve.MIN_GAP * 2.0 or float(points[place][0]) - at < TimeCurve.MIN_GAP * 2.0:
			return
		var point := TimeCurve.point_on(points, at)
		if value >= 0.0:
			point = [at, clampf(value, 0.0, 1.0), minf(1.0 / (points.size() + 3), minf(at, 1.0 - at)), 0.0]
		points.insert(place, point)
		_store_whole(track, points))


# 制御点を消す（index は点の並びの番号。始点と終点は消せない）。リンク中は結んだ中間点を消す。
func _remove_curve_point(index: int) -> void:
	_edit_whole("制御点を削除", func(track: Dictionary):
		var key := _curve_key(track)
		var points := TimeCurve.resolve(track, key)
		if index <= 0 or index >= points.size() - 1:
			return
		if TimeCurve.linked(track, key):
			var ratios := TimeCurve.midpoint_ratios(track)
			if index - 1 < ratios.size():
				var before: Array = track.get("midpoints", []).duplicate()
				TimeCurve.remove_midpoint(track, ratios[index - 1][1])
				BandPoints.sync_keys(track, before)
			return
		points.remove_at(index)
		_store_whole(track, points))


func _toggle_link() -> void:
	_edit_whole("中間点と制御点をリンク", func(track: Dictionary):
		var link := not TimeCurve.linked(track, _curve_key(track))
		for target: String in _curve_targets(track):
			TimeCurve.set_link(track, target, link))


# 右クリックした位置に合わせて、制御点の追加・削除・コピー・貼り付け・リンクを使えるようにする。
# 削除は、右クリックした所が間の点のとき（マウスが乗って強調された点）だけ選べる。
func _whole_curve_menu(menu: PopupMenu) -> void:
	var track := _whole_track()
	if track.is_empty() or track.get("locked", false):
		return
	var view := graph._graph as Ease.TimeGraph
	var key := _curve_key(track)
	var points := TimeCurve.resolve(track, key)
	var spot := view.to_curve(view._start)
	var hit := view.point_at(view._start, points)
	var linked := TimeCurve.linked(track, key)
	var full := points.size() >= TimeCurve.MAX_POINTS
	menu.set_item_disabled(menu.get_item_index(CurveMenu.ADD), full or hit >= 0 or spot.x <= 0.0 or spot.x >= 1.0)
	menu.set_item_disabled(menu.get_item_index(CurveMenu.REMOVE), hit < 0)
	menu.set_item_disabled(menu.get_item_index(CurveMenu.COPY), false)
	menu.set_item_disabled(menu.get_item_index(CurveMenu.PASTE), _whole_clipboard.is_empty())
	var link := menu.get_item_index(CurveMenu.LINK)
	menu.set_item_disabled(link, false)
	menu.set_item_checked(link, linked)
	menu.id_pressed.connect(func(id: int):
		if not is_same(track, _whole_track()):
			return
		if id == CurveMenu.ADD:
			_add_curve_point(spot.x, spot.y)
		elif id == CurveMenu.REMOVE:
			_remove_curve_point(hit)
		elif id == CurveMenu.COPY:
			_whole_clipboard = TimeCurve.resolve(track, key)
		elif id == CurveMenu.PASTE:
			apply_whole_points(_whole_clipboard.duplicate(true), "時間制御を貼り付け")
		elif id == CurveMenu.LINK:
			_toggle_link())


func _whole_linked() -> bool:
	var track := _whole_track()
	return not track.is_empty() and TimeCurve.linked(track, _curve_key(track))
