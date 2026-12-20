# 選択中の帯の時間と設定をまとめる。スクロールしても時間表示は固定する。
extends HBoxContainer

const LengthDialog := preload("cutscene_length_dialog.gd")

const HeadingSwitch := preload("cutscene_heading_switch.gd")
const Context := preload("cutscene_effect_context.gd")
const EffectSelection := preload("cutscene_effect_selection.gd")
const Effects := preload("cutscene_effect_menu.gd")
const Points := preload("cutscene_band_points.gd")
const TrackBar := preload("cutscene_track_bar.gd")
# 通常のテキスト欄は実機で確認できた行を順番に指定する。
# 内部のチャンネルや台詞用の設定を追加しても通常欄には混ぜない。
const TEXT_ROWS := {"text_size": "サイズ", "letter_spacing": "字間", "line_spacing": "行間",
	"reveal_speed": "表示速度", "color": "文字色", "outline_color": "影・縁色"}
const MENU_PATH := "res://scripts/strategy/cutscene_inspector_menus.json"
var aux_start := -1
var aux_fields: Array[Control] = []
var board: Variant
var menus: Dictionary
var strip := Control.new()
var time_area := MarginContainer.new()
var presets: Button
var effects: Button
var title: HBoxContainer
var master: Button
const HeadingIcon := preload("cutscene_heading_icon.gd")
const EXCLUSIVE := ["camera", "light", "upper"]
const HEADING_HINTS := {"camera": "カメラ制御の対象", "link": "グループ制御の対象", "light": "クリッピングオブジェクト"}
const HEADING_NAMES := {"camera": "カメラ制御の対象", "link": "グループ制御の対象", "light": "クリッピングオブジェクト", "upper": "上のオブジェクトでクリッピング"}
var switches := {}
var anchor_lock: Button
var enabled: Button
var groups := {}
var folded := {}
var contents: ScrollContainer
var body := VBoxContainer.new()
var rail := VScrollBar.new()
var source_id := ""
var _text_fold_pointer := 0
var _text_fold_device := 0
var _text_fold_release_seen := false
var _text_fold_refresh_reserved := false
var frames := false
var start := 0.0
var duration := 0.0
var elapsed := 0.0


# 上端の時間表示とリスト、追加ボタンは選択なしでも位置を保つ。
func setup(editor: Control, scroll: ScrollContainer) -> void:
	board = editor
	board.child_entered_tree.connect(_watch_menu_settings)
	board.history_changed.connect(_sync_camera_access)
	menus = JSON.parse_string(FileAccess.get_file_as_string(MENU_PATH))
	add_theme_constant_override("separation", 0)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	var top := HBoxContainer.new()
	top.name = &"StoryInspectorTime"
	top.add_theme_constant_override("separation", 6)
	time_area.add_theme_constant_override("margin_left", 6)
	time_area.add_theme_constant_override("margin_right", 6)
	column.add_child(time_area)
	time_area.add_child(top)
	strip.custom_minimum_size = Vector2(86, 48)
	strip.size_flags_horizontal = SIZE_EXPAND_FILL
	strip.focus_mode = Control.FOCUS_CLICK
	strip.draw.connect(_draw_time)
	strip.gui_input.connect(_scrub)
	top.add_child(strip)
	presets = _time_button(top, "プリセット", "preset")
	effects = _time_button(top, "フィルタ効果を追加", "effects")
	contents = scroll
	_setup_scroll(column)
	clear_selection()


# 時間表示を除く見出しと本文は一緒に動き、右端のバーだけは全高を使う。
func _setup_scroll(column: VBoxContainer) -> void:
	contents.size_flags_vertical = SIZE_EXPAND_FILL
	contents.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	contents.gui_input.connect(_wheel)
	rail.gui_input.connect(_wheel)
	column.add_child(contents)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	contents.add_child(body)
	rail.name = &"StoryInspectorScroll"
	rail.custom_minimum_size.x = 20
	rail.custom_step = 48
	rail.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	rail.add_theme_stylebox_override("scroll_focus", StyleBoxEmpty.new())
	for state: String in ["", "_highlight", "_pressed"]:
		var shade := Color("606060") if state.is_empty() else Color("808080") if state == "_highlight" else Color("a0a0a0")
		var grip := StyleBoxFlat.new()
		grip.bg_color = shade
		grip.expand_margin_left = -4
		grip.expand_margin_right = -4
		grip.content_margin_top = 6
		grip.content_margin_bottom = 6
		rail.add_theme_stylebox_override("grabber" + state, grip)
		rail.add_theme_icon_override("decrement" + state, _arrow(shade, false))
		rail.add_theme_icon_override("increment" + state, _arrow(shade, true))
	add_child(rail)
	contents.get_v_scroll_bar().share(rail)


# 標準のホイール量は表示高で変わるため、矢印と同じ量を使う。
func _wheel(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.shift_pressed:
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		rail.value += direction * rail.custom_step * event.factor
		accept_event()


# 矢印は上下とも20pxの領域に収める。
func _arrow(shade: Color, down: bool) -> Texture2D:
	var image := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	for i in 8:
		var y := 6 + i
		image.fill_rect(Rect2i(9 - i, 19 - y if down else y, 2 + i * 2, 1), shade)
	return ImageTexture.create_from_image(image)


# 背景と時間帯の境界。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	draw_rect(Rect2(0, 0, size.x - 20, size.y), Color("383838"))
	draw_rect(Rect2(0, 48, size.x - 20, 2), Color("202020"))


# 操作列の小ボタン。未接続の処理は無効にする。
func _button(parent: Control, symbol: String, hint: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = symbol
	button.tooltip_text = hint
	button.custom_minimum_size = Vector2(22, 22)
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 13)
	var face := StyleBoxFlat.new()
	face.bg_color = Color("565656")
	face.border_color = Color("949494")
	face.set_border_width_all(1)
	button.add_theme_stylebox_override("normal", face)
	button.disabled = not action.is_valid()
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button


# 実機の上端の2ボタン。字形に依存せず一覧と追加を描く。
func _time_button(parent: Control, hint: String, key: String) -> Button:
	var button := _button(parent, "", hint, _popup.bind(key))
	button.accessibility_name = hint
	button.custom_minimum_size = Vector2(24, 24)
	var colors := {"normal": "606060", "hover": "808080", "pressed": "a0a0a0",
		"hover_pressed": "a0a0a0", "disabled": "484848"}
	for state: String in colors:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(colors[state])
		box.border_color = Color("909090")
		box.set_border_width_all(1)
		button.add_theme_stylebox_override(state, box)
	button.draw.connect(_draw_time_button.bind(button, key))
	return button


# 無選択時は枠を残して線を暗くする。
func _draw_time_button(button: Button, key: String) -> void:
	var ink := Color("909090") if button.disabled else Color.WHITE
	if key == "effects":
		button.draw_rect(Rect2(11, 6, 2, 12), ink)
		button.draw_rect(Rect2(6, 11, 12, 2), ink)
	else:
		for y in [5, 12, 19]:
			button.draw_circle(Vector2(5, y), 2.5, ink, true, -1, true)
			button.draw_rect(Rect2(9, y - 1, 11, 2), ink)


# 選択解除時は前のボタンを参照しない。
func clear_selection() -> void:
	aux_start = -1
	aux_fields.clear()
	if title:
		body.remove_child(title)
		title.queue_free()
	if board._fields != null:
		board._fields.show()
	title = null
	switches.clear()
	anchor_lock = null
	enabled = null
	master = null
	groups.clear()
	duration = 0.0
	presets.disabled = true
	effects.disabled = true
	strip.queue_redraw()


# オブジェクト全体と配下のグループは別々に折りたためる。
func begin(track: Dictionary, kind: String) -> Button:
	if source_id != track.id:
		folded.clear()
		source_id = track.id
	presets.disabled = false
	effects.disabled = not Effects.available(track) or not board._can_edit_target(track)
	title = HBoxContainer.new()
	title.name = &"StoryInspectorHeading"
	title.add_theme_constant_override("separation", 0)
	body.add_child(title)
	body.move_child(title, 0)
	var output := HeadingSwitch.output_name(track, kind)
	var suffix := " [" + output + "]" if output != "" and track.kind != "audio" else ""
	master = _fold_button(title, kind + suffix, "all")
	master.tooltip_text = board.track_title(track)
	title.custom_minimum_size.y = 24
	for key: String in HEADING_HINTS:
		var action := _toggle_camera.bind(track) if key == "camera" else toggle_heading.bind(key)
		var icon := HeadingIcon.new(key, HEADING_HINTS[key], action)
		icon.disabled = not board._has_preview_anchor(track.kind)
		title.add_child(icon)
		switches[key] = icon
	_sync_heading(track)
	_sync_camera_access()
	title.add_child(HeadingIcon.new("list", "プリセット", _popup.bind("preset")))
	title.add_child(HeadingIcon.new("cycle", ""))
	anchor_lock = HeadingIcon.new("lock", "オブジェクトのアンカー操作をロック", board._toggle_anchor_lock)
	anchor_lock.disabled = not board._has_preview_anchor(track.kind)
	title.add_child(anchor_lock)
	enabled = HeadingIcon.new("visible", "下見での表示・試聴", _toggle_visibility)
	enabled.name = &"StoryInspectorEnabled"
	title.add_child(enabled)
	sync_time()
	return master


# 下見のローカル設定と連動させ、作品の値は変えない。
func _toggle_visibility() -> void:
	var track: Dictionary = board._current()
	if not track.is_empty() and track.id == source_id:
		board._set_track_preview_mute(not _hidden(track))


# 選択更新の順番に依存せず、対象のIDで状態を確認する。
func _hidden(track: Dictionary) -> bool:
	# 単独試聴中も、見出しでは独立した消音フラグを切り替える。
	if track.kind in board.Cuts.FilterObjects.AUDIO_KINDS:
		return board._preview_muted_ids.has(track.id)
	return board._preview_hidden_ids.has(track.id)


# 左寄せの見出しを作る。
func _fold_button(parent: Control, label: String, id: String) -> Button:
	var action := _toggle.bind(id)
	var button := _button(parent, label, label, action)
	button.name = "StoryInspectorFold_" + id
	button.flat = true
	button.clip_text = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 24 if id == "all" else 22
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := StyleBoxFlat.new()
		face.bg_color = Color("383838") if state == "normal" else Color("484848")
		face.content_margin_left = 24 if id == "all" else 30
		button.add_theme_stylebox_override(state, face)
	if id == "object" and board._current().get("kind") == "text":
		button.pressed.disconnect(action)
		button.pressed.connect(_toggle_text_fold.bind(id, button))
		button.gui_input.connect(_watch_text_fold_pointer.bind(button))
		button.button_up.connect(_release_text_fold_pointer.bind(button))
		button.focus_exited.connect(_release_text_fold_pointer.bind(button))
	button.draw.connect(_draw_fold.bind(button, id))
	button.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", Color.WHITE)
	return button


# 同じテキスト見出しの左押下と、その入力機器から届いた通常解放だけを追う。
func _watch_text_fold_pointer(event: InputEvent, button: Button) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_text_fold_pointer = button.get_instance_id()
			_text_fold_device = event.device
			_text_fold_release_seen = false
			_text_fold_refresh_reserved = false
		elif _text_fold_pointer == button.get_instance_id():
			_text_fold_release_seen = event.device == _text_fold_device


func _release_text_fold_pointer(button: Button) -> void:
	if _text_fold_pointer == button.get_instance_id():
		_text_fold_pointer = 0
		_text_fold_release_seen = false
		_text_fold_refresh_reserved = false


# 内部の解放は gui_input を経由しない。更新を待った回だけ、それを折り畳みに使わない。
func _toggle_text_fold(id: String, button: Button) -> void:
	if _text_fold_pointer == button.get_instance_id() and _text_fold_refresh_reserved and not _text_fold_release_seen:
		return
	_toggle(id)


func hold_text_fold_pointer(track_id: String) -> bool:
	var button: Button = groups.get("object", {}).get("button")
	var held := source_id == track_id and is_instance_valid(button) \
		and button.get_instance_id() == _text_fold_pointer and button.is_visible_in_tree() \
		and button.get_viewport().gui_get_focus_owner() == button
	if held:
		_text_fold_refresh_reserved = true
	return held


# 折り畳みを示す三角と、グループを分ける横線。
func _draw_fold(button: Button, id: String) -> void:
	var whole := id == "all"
	var center := Vector2(11, 12) if whole else Vector2(17, 11)
	var radius := 5 if whole else 4
	var points := PackedVector2Array([Vector2(-1, -0.7), Vector2(1, -0.7), Vector2(0, 0.9)])
	for i in points.size():
		var direction := points[i].rotated(-PI / 2) if folded.get(id, false) else points[i]
		points[i] = center + direction * radius
	button.draw_colored_polygon(points, Color("909090"))
	if not whole:
		button.draw_rect(Rect2(6, 0, maxf(0, button.size.x - 12), 1), Color("4c4c4c"))


# 既存の入力欄を同じ親に保つ。数値欄を作り直さず開閉する。
func section(parent: Control, label: String, id: String) -> void:
	var button := _fold_button(parent, label, id)
	if id == "object" and board._current().get("kind") == "text":
		button.tooltip_text = "テキストを表示します\nテキストには各種制御文字が利用出来ます"
	elif id == "object" and board._current().get("kind") == "camera_control":
		button.tooltip_text = "下位のレイヤーにあるオブジェクトをカメラの座標と目標点の方向にあわせて描画します"
	groups[id] = {"button": button, "items": []}


# グループの子だけを対象にして、個別の有効状態は保つ。
func register_item(id: String, control: Control) -> void:
	groups[id].items.append(control)


# 見出しを押したときの展開状態を保持。
func _toggle(id: String) -> void:
	folded[id] = not folded.get(id, false)
	refresh()


# 既存の詳細欄は入力先を保持し、元から非表示の子は対象に含めない。
func collect_aux_fields() -> void:
	if aux_start >= 0:
		for field: Control in board._fields.get_children().slice(aux_start):
			if field.visible:
				aux_fields.append(field)


# 全体を再展開したときに個別の折りたたみを復元する。
func refresh() -> void:
	if master == null:
		# 右欄が空のままCtrl選択している間は、場面の補助設定も明示した時だけ出す。
		board._fields.visible = not board._ctrl_bands or board._transport_bar.visible
		return
	var closed: bool = folded.get("all", false)
	master.queue_redraw()
	board._fields.visible = not closed
	for field: Control in aux_fields:
		field.visible = board._transport_bar.visible
	for id: String in groups:
		var button: Button = groups[id].button
		var local: bool = folded.get(id, false)
		button.queue_redraw()
		for item: Control in groups[id].items:
			item.visible = not local and (not item.has_meta(&"story_aux") or board._transport_bar.visible)


# 現在の時刻を帯の先頭からの時間に換算する。
func sync_time() -> void:
	if master == null:
		return
	var track: Dictionary = board._current()
	if track.is_empty() or track.id != source_id:
		return
	start = track.start
	duration = maxf(0, track.end - start)
	elapsed = clampf(board.time - start, 0, duration)
	enabled.set_pressed_no_signal(not _hidden(track))
	anchor_lock.set_pressed_no_signal(board._anchor_locks.has(track.id))
	strip.queue_redraw()


# 41229 はメニュー専用。読み込んだ画像のクリッピングを初期表示に反映する。
func _heading_defaults(track: Dictionary) -> Dictionary:
	return Points.Cuts.heading_defaults(track)


func heading_active(key: String, target: Dictionary = {}) -> bool:
	var track: Dictionary = board._current() if target.is_empty() else target
	return not track.is_empty() and Points.Cuts.heading_flags(track)[key]


func _sync_heading(track: Dictionary) -> void:
	for key: String in switches:
		switches[key].set_pressed_no_signal(heading_active(key, track))


# 同じ編集グループの施解錠は、選択を変えずに行える。毎コマではなく履歴の変更時に調べる。
func _sync_camera_access() -> void:
	if not switches.has("camera"):
		return
	var track: Dictionary = board._current()
	switches.camera.disabled = (track.get("id") != source_id
		or not board._has_preview_anchor(track.kind) or not board._can_edit_target(track))


# 編集メニューのCtrl選択ではなく、この見出しの帯だけを操作する。
func _toggle_camera(target: Dictionary) -> void:
	if not switches.has("camera") or not is_same(target, board._current()):
		return
	_sync_camera_access()
	if not switches.camera.disabled:
		toggle_heading("camera")


func toggle_heading(key: String) -> void:
	if board.shot.is_empty():
		return
	var track: Dictionary = board._current()
	if not board._has_preview_anchor(track.get("kind", "")) or track.id != source_id:
		return
	toggle_target(key, track)


# 編集メニューからは設定欄を切り替えず、最初にCtrlで選択した帯を変更する。
func toggle_target(key: String, track: Dictionary) -> void:
	if not board._has_preview_anchor(track.get("kind", "")):
		return
	var defaults := _heading_defaults(track)
	var flags: Dictionary = Points.Cuts.heading_flags(track)
	flags[key] = not flags[key]
	if flags[key] and key in EXCLUSIVE:
		for other: String in EXCLUSIVE:
			flags[other] = other == key
	# 作品に保存し、遊ぶ画面の描画にも効かせる（#1563 O1）。
	if flags == defaults:
		track.erase("heading")
	else:
		track.heading = flags
	board._changed("見出しの切り替え（%s）" % HEADING_NAMES[key])
	if track.id == source_id:
		_sync_heading(track)


# 秒と百分の一秒の表示。
func _stamp(at: float) -> String:
	var ticks := floori(at * 100.0 + 0.00001)
	return "%02d:%02d.%02d" % [floori(ticks / 6000.0), floori(ticks / 100.0) % 60, ticks % 100]


# 帯の先頭と最終コマの間を描く。描画とマウス入力の両方で同じ幅を使う。
func _time_width() -> float:
	return maxf(1, strip.size.x - 13)


func _draw_time() -> void:
	var width := _time_width()
	# 縮小時も再生線や両端の縦線が画素の隙間に落ちないようにする。
	var stroke := maxf(1.0, 1.0 / strip.get_viewport().get_stretch_transform().get_scale().x)
	strip.draw_rect(Rect2(6, 11, width, 19), Color("202020"))
	var playhead := -1.0
	var first := start
	var span := duration
	var local_time := elapsed
	if duration > 0 and board._timeline._points.dragging():
		var preview: Dictionary = board._timeline._points.shown(board._current())
		if not preview.is_empty():
			first = preview.start
			span = float(preview.end) - first
			local_time = clampf(board.time - first, 0.0, span)
	var left := "---- / ----"
	var right := "--:--.-- / --:--.--"
	if span > 0.0:
		var start_color := Color("3040e0")
		var end_color := Color("2030c0")
		strip.draw_polygon(PackedVector2Array([Vector2(6, 19), Vector2(6 + width, 19),
			Vector2(6 + width, 30), Vector2(6, 30)]),
			PackedColorArray([start_color, end_color, end_color, start_color]))
		var total := maxi(1, roundi(span * board.MARKER_FPS))
		var current := mini(total, 1 + floori(local_time * board.MARKER_FPS + 0.00001))
		playhead = 6.0 + roundf(width * local_time / span)
		left = "%d / %d" % [current, total]
		right = _stamp(local_time) + " / " + _stamp(span)
		if frames:
			right = "%d / %d" % [roundi((first + local_time) * board.MARKER_FPS), roundi((first + span) * board.MARKER_FPS)]
	_draw_intervals(width, stroke, first, span, local_time)
	if playhead >= 0:
		strip.draw_rect(Rect2(playhead, 11, stroke, 19), Color("b53245"))
	var font := preload("cutscene_ui_font.gd").regular()
	var left_size := font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var right_size := font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	strip.draw_string(font, Vector2(6, 43), left, HORIZONTAL_ALIGNMENT_LEFT, width, 13)
	if width >= left_size + right_size + 6:
		strip.draw_string(font, Vector2(6, 43), right, HORIZONTAL_ALIGNMENT_RIGHT, width, 13)


func point_at(pos: Vector2) -> int:
	if duration <= 0 or pos.y < 10 or pos.y > 30:
		return -1
	var track: Dictionary = board._current()
	var offsets: Array = track.get("midpoints", [])
	var best := Points.HIT
	var result := -1
	for i in offsets.size():
		var at := Points.Cuts.key_origin(track) + float(offsets[i])
		var distance := absf(pos.x - 6 - _time_width() * (at - start) / duration)
		if Points.inside(track, at) and distance <= best:
			result = i
			best = distance
	return result


func _draw_intervals(width: float, stroke: float, first: float, span: float, local_time: float) -> void:
	var times: Array[float] = []
	if span > 0.0:
		times = board._timeline._points.visible_times(board._current())
	var segment := times.bsearch(first + local_time, false)
	times.push_front(first)
	times.append(first + span)
	for i in times.size():
		var x := 6.0 + (roundf(width * (times[i] - first) / span) if span > 0 else width * i)
		strip.draw_rect(Rect2(x, 19, stroke, 11), Color("909090"))
		if i == segment or i == segment + 1:
			strip.draw_colored_polygon(PackedVector2Array([Vector2(x - 6, 12), Vector2(x + 7, 12), Vector2(x + 0.5, 19)]), Color("a0a0a0"))
		elif i > 0 and i < times.size() - 1:
			strip.draw_circle(Vector2(x, 15), 2, Color("909090"))


func _point_menu(menu: PopupMenu, pos: Vector2) -> void:
	var track: Dictionary = board._current()
	if track.is_empty() or duration <= 0 or track.get("locked", false):
		return
	var at: float = board.time
	var hit := point_at(pos)
	var times: Array[float] = board._timeline._points.visible_times(track)
	var target := Points.Cuts.key_origin(track) + float(track.midpoints[hit]) if hit >= 0 else at
	var count := roundi(duration * board.MARKER_FPS)
	menu.set_item_disabled(0, not Points.can_add(track, at))
	menu.set_item_disabled(1, hit < 0 and not times.any(func(t: float) -> bool: return absf(t - at) < Points.EPS))
	menu.set_item_disabled(3, times.is_empty() or count <= times.size())
	menu.set_item_disabled(4, false)
	menu.index_pressed.connect(_point_command.bind(menu, track, at, target))


func _point_command(i: int, menu: PopupMenu, track: Dictionary, at: float, target: float) -> void:
	if menu.is_item_disabled(i) or not is_same(track, board._current()) or track.get("locked", false):
		return
	match menu.get_item_text(i):
		"カーソル位置に中間点を追加": Points.edit(board, track, at, false)
		"中間点を削除": Points.edit(board, track, target, true)
		"中間点を均等配置": Points.evenly(board, track)
		"選択区間の長さを変更": LengthDialog.show_for(board, self, true)


# 時間帯内で位置を指定し、ドラッグは端で止める。
func _scrub(event: InputEvent) -> void:
	if duration <= 0:
		return
	if board._timeline._points.handle_strip(self, event):
		strip.accept_event()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		board.pause()
	elif not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	var ratio := clampf((event.position.x - 6) / _time_width(), 0, 1)
	var count := maxi(1, roundi(duration * board.MARKER_FPS))
	var frame := mini(count - 1, roundi(ratio * count))
	board.seek(start + float(frame) / board.MARKER_FPS)
	strip.accept_event()


# 設定の保存直後、選び直さなくても＋の有効状態を切り替える。
func _watch_menu_settings(child: Node) -> void:
	if child is ConfirmationDialog and child.name == &"StoryMenuSettings_object":
		if not child.confirmed.is_connected(_update_effects_button):
			child.confirmed.connect(_update_effects_button, CONNECT_DEFERRED)


func _update_effects_button() -> void:
	effects.disabled = not Effects.available(board._current()) or not board._can_edit_target(board._current())


func _effects_menu() -> PopupMenu:
	return Effects.build(board, board._current())


# 実機で取得した項目順と階層を保ち、未接続の末端は無効表示する。
func _menu(items: Dictionary, effect: Variant = null) -> PopupMenu:
	var menu := PopupMenu.new()
	var heading := items.has(HeadingSwitch.INPUT)
	for label: String in items:
		if effect != null and label in [HeadingSwitch.INPUT, HeadingSwitch.OUTPUT]:
			continue
		if ((effect != null or heading) and label in Context.BREAKS) or label == HeadingSwitch.INPUT:
			menu.add_separator()
		if label == "中間点を均等配置" or (label == "オプション" and items.has("中間点を均等配置")):
			menu.add_separator()
		var child: Variant = items[label]
		if child is String and child == "effects":
			var popup := Effects.build(board, board._current(), [], effect)
			menu.add_submenu_node_item(label, popup)
			menu.set_item_disabled(menu.item_count - 1, popup.item_count == 0)
			continue
		if child is String:
			child = menus[child]
		if label in [HeadingSwitch.INPUT, HeadingSwitch.OUTPUT]:
			var switches_menu := HeadingSwitch.for_track(board, board._current(), child, label)
			menu.add_submenu_node_item(label, switches_menu)
			menu.set_item_disabled(menu.item_count - 1, switches_menu.item_count == 0)
		elif child is Dictionary:
			menu.add_submenu_node_item(label, _menu(child, effect))
		elif effect != null and label in [Context.RESET, Context.SAVE, Context.STANDARD, Effects.Alias.COMMAND]:
			menu.add_item(label)
			Context.connect_action(board, menu, effect, label)
		elif label == "全ての項目を折りたたみ/展開":
			menu.add_item(label, 9001)
		elif label == "再生位置をフレーム番号で表示":
			menu.add_check_item(label, 9002)
			menu.set_item_checked(menu.item_count - 1, frames)
		else:
			menu.add_item(label)
			menu.set_item_disabled(menu.item_count - 1, true)
	menu.id_pressed.connect(_command)
	return menu


# 表示にだけ作用するメニュー操作。
func _command(id: int) -> void:
	if id == 9001:
		_toggle("all")
	elif id == 9002:
		frames = not frames
		strip.queue_redraw()


# 右クリックしたウィンドウで配置操作も行える。
func open_context(position_in_window := Vector2.INF) -> void:
	if board._timeline._points.dragging():
		get_window().set_input_as_handled()
		return
	var hover := get_window().gui_get_hovered_control()
	if hover and (hover == time_area or time_area.is_ancestor_of(hover)):
		var local := strip.get_global_transform_with_canvas().affine_inverse() * position_in_window if position_in_window.is_finite() else Vector2.INF
		_popup("time", strip, local)
	elif hover and _attached_at(hover) != null:
		_popup("title", hover, position_in_window)
	elif hover and title and (hover == title or title.is_ancestor_of(hover) or _over_number(hover)):
		_popup("title", hover)
	else:
		board._panel_layout.open_menu("inspector")


# 見出しと入力行は同じ効果を指す。文字入力は自身の編集メニューを使う。
func _attached_at(node: Node) -> Variant:
	while node and node != self:
		if node is LineEdit or node is TextEdit or (node is TrackBar and node.editing):
			return null
		if node.has_meta(&"attached_effect"):
			return node.get_meta(&"attached_effect")
		node = node.get_parent()
	return null


# 入力中の文字欄は自身の編集メニューを使う。
func _over_number(node: Node) -> bool:
	while node and node != self:
		if node is LineEdit:
			return false
		if node is TrackBar:
			return node.inspector_row and not node.editing
		node = node.get_parent()
	return false


# 分離中もメニューを操作元に所属させる。
func _popup(key: String, anchor: Control = null, pos := Vector2.INF) -> void:
	var item: Variant = _attached_at(anchor) if key == "title" else null
	var menu := _effects_menu() if key == "effects" else _menu(menus[key], item)
	if menu.item_count == 0:
		menu.free()
		return
	menu.name = &"StoryInspectorMenu"
	if item != null and Effects.Attached.index_of(board, item) >= 0:
		EffectSelection.setup_menu(board, menu, item)
	if key == "time":
		_point_menu(menu, pos)
	if key in ["time", "title"]:
		board._panel_layout.append_menu(menu, "inspector")
		if menu.item_count >= 2 and menu.is_item_separator(menu.item_count - 2):
			menu.remove_item(menu.item_count - 2)
		if item != null:
			Context.style(menu, Effects)
		elif key == "title":
			HeadingSwitch.style(menu)
	var window := get_window()
	if item != null:
		menu.popup_hide.connect(menu.queue_free)
		menu.force_native = not window.gui_embed_subwindows
		var parent: Node = board._panel_layout if window == board.get_window() else window
		parent.add_child(menu)
		Effects.show_at(menu, window, pos)
		window.set_input_as_handled()
		return
	if anchor == null and key == "preset":
		anchor = window.gui_get_hovered_control()
	if anchor and is_ancestor_of(anchor) and (key == "time" or not anchor.get_global_rect().has_point(window.get_mouse_position())):
		# OSのポインターと入力先が異なる場合にも、対象の近くで開く。
		var point := anchor.get_global_rect().get_center()
		if key == "time":
			point.y = anchor.get_global_rect().end.y
			if pos.is_finite():
				point.x = (anchor.get_global_transform_with_canvas() * pos).x
		menu.popup_hide.connect(menu.queue_free)
		if window == board.get_window():
			board._panel_layout.add_child(menu)
		else:
			window.add_child(menu)
		menu.position = Vector2i(point if window.gui_embed_subwindows else window.get_screen_transform() * point)
		menu.popup()
		window.set_input_as_handled()
	else:
		board._panel_layout._show_popup(menu, "inspector")
