# AviUtl2 の左右列と、その間の上・中央・下の各エリアに編集パネルを配置する。
extends MarginContainer

signal files_received(paths: PackedStringArray)
var drop_window: Window
var preview_context: Callable
signal panel_key(event: InputEvent, viewport: Viewport)
signal player_closed(source: Control)

const VIEW_ORDER := ["timeline", "inspector", "preview", "player", "color", "curve", "text", "layer", "scenes", "objects", "markers", "histogram", "log", "system"]
# 既存メニューの操作番号は表示順の変更から独立させる。
const VIEW_IDS := ["timeline", "inspector", "preview", "scenes", "objects", "markers", "layer", "color", "curve", "text", "player", "media1", "media2", "media3", "media4", "histogram", "log", "system"]
const LEVEL_METER := 200
var _meter: Control
const DETACH := 102
const INTEGRATE := 103
const CLOSE_PANEL := 104
const AREAS := ["左側エリア", "右側エリア", "上側エリア", "下側エリア", "中央エリア"]
const ORDER := ["先頭に移動", "上に移動", "下に移動", "最後に移動"]
const TITLES := {"preview": "プレビュー編集", "inspector": "オブジェクト設定", "timeline": "レイヤー編集", "scenes": "シーンリスト", "objects": "オブジェクトリスト", "markers": "マークリスト", "layer": "レイヤー設定", "text": "テキスト編集", "curve": "時間制御編集", "color": "色設定",
	"player": "シーン再生", "media1": "メディアエクスプローラー:1", "media2": "メディアエクスプローラー:2",
	"media3": "メディアエクスプローラー:3", "media4": "メディアエクスプローラー:4",
	"histogram": "ヒストグラム", "log": "ログ表示", "system": "システム情報"}
const CREATE_GROUP := 100
const LEAVE_GROUP := 101
var _groups: Array[Dictionary] = []
var _tab_origin := {}
var _areas: Array = [["media1", "media2", "media3", "media4", "markers", "scenes"], ["objects", "inspector", "color"], ["preview"], ["text", "timeline", "curve", "layer"], ["player", "histogram", "log", "system"]]
var _panels: Dictionary
var _frame: Control
var _offsets := {}
var _windows := {}
var _closed := {"scenes": true, "objects": true, "markers": true, "layer": true, "text": true, "curve": true, "color": true, "player": true, "media1": true, "media2": true, "media3": true, "media4": true, "histogram": true, "log": true, "system": true}
var _window_titles := {}
var _last_rect := {}
var _maximized := {}
var _context_window := 0
var _context_frame := -1
var _context_point := Vector2.ZERO
var _outline := Node2D.new()
var _blank_grabber := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))


# 編集内容を持つ各パネルは移動時も同じものを使う。
func mount(panels: Dictionary) -> void:
	for side in ["left", "right", "bottom"]:
		add_theme_constant_override("margin_" + side, 1)
	# 子パネルの丸めで外周が消えないよう、入力を受けない描画だけを手前に置く。
	_outline.z_index = 1
	add_child(_outline)
	_outline.draw.connect(_draw_outline)
	resized.connect(_outline.queue_redraw)
	get_viewport().size_changed.connect(_outline.queue_redraw)
	visibility_changed.connect(_sync_windows)
	_panels = panels
	for id: String in _panels:
		var panel: Control = _panels[id]
		panel.name = "StoryPanel" + id.capitalize()
		panel.size_flags_horizontal = SIZE_EXPAND_FILL
		panel.size_flags_vertical = SIZE_EXPAND_FILL
	_arrange()


# 実機の外周は左右と下辺のみ。縮小時も少なくとも1画素を確保する。
func _draw_outline() -> void:
	if _frame == null:
		return
	var edge := Color("585858")
	var scale := get_viewport().get_stretch_transform().get_scale()
	var width := maxf(1.0, 1.0 / scale.x)
	var height := maxf(1.0, 1.0 / scale.y)
	_outline.draw_rect(Rect2(0, 0, width, size.y), edge)
	_outline.draw_rect(Rect2(size.x - width, 0, width, size.y), edge)
	_outline.draw_rect(Rect2(0, size.y - height, size.x, height), edge)


# 配置メニューのチェックと並べ替えに使う所属先を返す。
func _area_of(id: String) -> int:
	for i in _areas.size():
		if id in _areas[i]:
			return i
	return -1


# 同じ配置に戻したときは境界を前回の位置に戻す。
func _remember(node: Control) -> void:
	if node is SplitContainer:
		_offsets[node.get_meta("layout_key")] = node.split_offset
		for child: Node in node.get_children():
			if child is SplitContainer:
				_remember(child)


# 左右の列が全高を使い、中央の行は空のエリアを詰めて配置する。
func _arrange() -> void:
	# タブの追加・解除や窓の開閉を越えて、古い配置を使い回さない。
	_tab_origin.clear()
	_outline.queue_redraw()
	if _frame:
		_remember(_frame)
	for id: String in _panels:
		if _windows.has(id):
			continue
		var panel: Control = _panels[id]
		if panel.get_parent():
			panel.get_parent().remove_child(panel)
		panel.visible = not _closed.has(id)
		if not panel.visible:
			add_child(panel)
	if _frame and not _panels.values().has(_frame):
		_frame.free()
	_frame = null
	var columns: Array[Control] = []
	var middle: Array[Control] = []
	for area: int in [0, 2, 4, 3, 1]:
		if area == 1 and not middle.is_empty():
			columns.append(_combine(middle, true, "StoryTimelineSplit"))
		var members: Array[Control] = []
		for id: String in _slots(area):
			var tabs := _group_of(id)
			members.append(_panels[id] if tabs.is_empty() else _tab_frame(tabs))
		if members.is_empty():
			continue
		var group := _combine(members, area in [0, 1], "StoryArea%d" % area, area)
		if area in [0, 1]:
			columns.append(group)
		else:
			middle.append(group)
	if columns.is_empty():
		return
	_frame = _combine(columns, false, "StoryColumnSplit")
	add_child(_frame)


# 外枠の境界は列・行の組合せで決まる。別エリア内の表示切替やタブ順には依存しない。
func _outer_slots(vertical: bool) -> Array[String]:
	var ids: Array[String] = []
	for area: int in [2, 4, 3]:
		if not _slots(area).is_empty():
			ids.append(str(area))
	if vertical:
		return ids
	if not ids.is_empty():
		ids = ["middle"]
	if not _slots(0).is_empty():
		ids.push_front("left")
	if not _slots(1).is_empty():
		ids.append("right")
	return ids


# 分割位置をパネル順ごとに記憶するため、同じ向きの境界にも別の名前を付ける。
func _combine(parts: Array[Control], vertical: bool, title: String, area := -1) -> Control:
	var layout := _slots(area) if area >= 0 else _outer_slots(vertical)
	var tail: Control = parts.back()
	for i in range(parts.size() - 2, -1, -1):
		var divider: SplitContainer = VSplitContainer.new() if vertical else HSplitContainer.new()
		divider.name = title if i == 0 else title + str(i)
		divider.size_flags_horizontal = SIZE_EXPAND_FILL
		divider.size_flags_vertical = SIZE_EXPAND_FILL
		# 実機の7pxの境界。つまみを描かず、境界全体でドラッグを受ける。
		divider.add_theme_constant_override("separation", 7)
		# 非表示でも既定のつまみ画像の幅が最小幅になる。
		divider.add_theme_icon_override("grabber", _blank_grabber)
		divider.dragger_visibility = SplitContainer.DRAGGER_HIDDEN
		var edge := StyleBoxFlat.new()
		edge.bg_color = Color.BLACK
		edge.border_color = Color("585858")
		edge.set_border_width(SIDE_TOP if vertical else SIDE_LEFT, 1)
		edge.set_border_width(SIDE_BOTTOM if vertical else SIDE_RIGHT, 1)
		divider.add_theme_stylebox_override("split_bar_background", edge)
		divider.add_child(parts[i])
		divider.add_child(tail)
		var ratio := float(parts.size() - i - 1)
		if title == "StoryColumnSplit" and parts.size() == 3:
			ratio = 5.0 if i == 0 else 0.32
		elif title == "StoryColumnSplit" and parts.size() == 2:
			ratio = 0.25 if _slots(0).is_empty() else 4.0
		elif title == "StoryTimelineSplit" and parts.size() == 2 and not _slots(3).is_empty():
			ratio = 0.4
		parts[i].size_flags_stretch_ratio = 1.0
		tail.size_flags_stretch_ratio = ratio
		# 設定が右列の一部になっても、二列の基準幅を変えない。
		if layout == ["middle", "right"] and _area_of("inspector") == 1 \
				and not _closed.has("inspector") and not _windows.has("inspector"):
			divider.resized.connect(_fit_inspector.bind(divider, tail))
		var layout_key := str(divider.name) + str(layout)
		divider.set_meta("layout_key", layout_key)
		divider.split_offset = _offsets.get(layout_key, 0)
		var handle: Control = divider.get_drag_area_controls()[0]
		handle.mouse_default_cursor_shape = CURSOR_VSIZE if vertical else CURSOR_HSIZE
		if area >= 0:
			handle.gui_input.connect(_check_swap.bind(area, i, vertical))
		tail = divider
	return tail


# イベント設定を開いたときも初期幅を確保する。手動の分割位置と最小幅は変更しない。
func _fit_inspector(divider: SplitContainer, panel: Control) -> void:
	var available := divider.size.x - divider.get_theme_constant("separation")
	if available > 0:
		# 分割時に端数が左へ寄っても、設定側を370px以上にする。
		var preferred := minf(371.0, available * 0.5)
		panel.size_flags_stretch_ratio = maxf(0.25, preferred / (available - preferred))


# 同一エリア内の境界を隣の枠の外まで引き切ったときに限り入れ替える。
func _check_swap(event: InputEvent, area: int, index: int, vertical: bool) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or event.pressed:
		return
	var slots := _slots(area)
	var first := _slot_control(slots[index])
	var second := _slot_control(slots[index + 1])
	var axis := 1 if vertical else 0
	var mouse: float = (get_canvas_transform().affine_inverse() * event.global_position)[axis]
	if mouse < first.get_global_rect().position[axis] or mouse > second.get_global_rect().end[axis]:
		reorder_panel.call_deferred(slots[index], index + 1)


# タブの場合は非表示の子ではなく枠の端を測る。
func _slot_control(id: String) -> Control:
	return _panels[id] if _group_of(id).is_empty() else _panels[id].get_parent()


# 右クリックで指定されたエリアに移す。
func move_panel(id: String, area: int) -> void:
	var old := _area_of(id)
	if old < 0 or area < 0 or area >= _areas.size() or area == old:
		return
	_leave(id)
	_areas[old].erase(id)
	_areas[area].append(id)
	_arrange()


# 他のエリアを変えずに同じ列・行の中だけを並べ替える。
func reorder_panel(id: String, index: int) -> void:
	var area := _area_of(id)
	if area < 0:
		return
	var slots := _slots(area)
	var group := _group_of(id)
	var slot: String = id if group.is_empty() else group.tabs[0]
	if index < 0 or index >= slots.size() or slots[index] == slot:
		return
	# 単独枠の移動では、他のタブの解除位置も含めた元の並びを記憶する。
	# 一枚だけのタブも単独枠として扱う。複数枚の組を動かすときは従来どおり。
	var origin := {}
	if group.get("tabs", []).size() <= 1 and slots.any(
			func(key: String) -> bool: return _group_of(key).get("tabs", []).size() > 1):
		origin = _tab_origin.get(area, {"slots": slots.duplicate(), "panels": _areas[area].duplicate()})
	slots.erase(slot)
	slots.insert(index, slot)
	if not origin.is_empty() and slots == origin.slots:
		_areas[area] = origin.panels
		_arrange()
		return
	# 加入順はタブの順番にのみ使い、分離時の並びは移動前の相対順を保つ。
	var previous: Array = _areas[area]
	_areas[area] = []
	for member in slots:
		var tabs := _group_of(member)
		for old_id: String in previous:
			if old_id == member or (not tabs.is_empty() and old_id in tabs.tabs):
				_areas[area].append(old_id)
	for i in previous.size():
		if _closed.has(previous[i]) or _windows.has(previous[i]):
			_areas[area].insert(i, previous[i])
	_arrange()
	if not origin.is_empty():
		_tab_origin[area] = origin


# 各パネルのメニューに配置を追加する。
func append_menu(menu: PopupMenu, id: String) -> void:
	var placement := PopupMenu.new()
	_fill_placement(placement, id)
	if menu.item_count > 0:
		menu.add_separator()
	menu.add_submenu_node_item("ウィンドウ配置", placement)
	preload("cutscene_popup_style.gd").apply(menu)


# タブとパネルで同じ配置操作を使う。
func _fill_placement(placement: PopupMenu, id: String) -> void:
	var area := _area_of(id)
	placement.name = &"StoryWindowPlacement"
	placement.id_pressed.connect(_placement_action.bind(id), CONNECT_DEFERRED)
	if _windows.has(id):
		placement.add_item("ウィンドウを統合", INTEGRATE)
		placement.add_separator()
		placement.add_item("ウィンドウを閉じる", CLOSE_PANEL)
		return
	for i in AREAS.size():
		placement.add_check_item(AREAS[i], i)
		placement.set_item_checked(i, area == i)
	var order := PopupMenu.new()
	var slots := _slots(area)
	var group := _group_of(id)
	var current := slots.find(id if group.is_empty() else group.tabs[0])
	var last := slots.size() - 1
	var targets := [0, current - 1, current + 1, last]
	for i in ORDER.size():
		order.add_item(ORDER[i], i)
		order.set_item_disabled(i, current == (0 if i < 2 else last))
	order.id_pressed.connect(func(i: int): reorder_panel.call_deferred(id, targets[i]))
	placement.add_separator()
	placement.add_submenu_node_item("ウィンドウの移動", order)
	placement.add_item("ウィンドウを分離", DETACH)
	_group_menu(placement, id)
	placement.add_separator()
	placement.add_item("ウィンドウを閉じる", CLOSE_PANEL)


# 数値の直接入力や本文の右クリックは各入力欄の編集メニューに譲る。
func _input(event: InputEvent) -> void:
	_panel_input(event, get_window())


# 分離後は入力を受けたウィンドウ内だけで対象部品を探す。
func _panel_input(event: InputEvent, window: Window) -> void:
	if not is_visible_in_tree() or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_RIGHT:
		return
	# 子部品が解放時に開く場合も、同じ窓で受け取った入力位置を使う。
	_context_window = window.get_instance_id()
	_context_frame = Engine.get_process_frames()
	_context_point = event.position
	if not event.pressed:
		return
	var hovered := window.gui_get_hovered_control()
	if not hovered or hovered is LineEdit or (hovered is TextEdit and hovered.context_menu_enabled):
		return
	if hovered.name in [&"StoryTimelineCanvas", &"StoryPreviewLens"]:
		return
	for id: String in _panels:
		var panel: Control = _panels[id]
		if hovered != panel and not panel.is_ancestor_of(hovered):
			continue
		if id in ["scenes", "markers", "objects"] and hovered == panel:
			return # 一覧で右ドラッグとクリックを区別する。
		if id == "curve" and hovered == panel.graph._graph:
			return # グラフ側で右ドラッグとクリックを判別する。
		if id == "player" and panel.has_method("handles_right") and panel.handles_right(hovered):
			return # シーン再生の画面は右ドラッグでスクロールするので、離したときに面が開く。
		if id == "preview" and preview_context.is_valid() and preview_context.call(hovered):
			return
		if id in ["color", "inspector"] and panel.has_method("open_context"):
			panel.open_context(event.position)
		elif panel.has_method("open_context") and id != "markers":
			panel.open_context()
		else:
			open_menu(id)
		return


# 編集用の右クリック操作がない場所にも配置への入口を用意する。
func open_menu(id: String) -> void:
	var menu := PopupMenu.new()
	menu.name = &"StoryPanelMenu"
	append_menu(menu, id)
	_show_popup(menu, id)


# パネル配置のメニューをポインター位置に開く。
func _show_popup(menu: PopupMenu, id := "") -> void:
	menu.popup_hide.connect(menu.queue_free)
	popup_at_panel(menu, id)


# 右クリックした窓の座標で、時間軸の編集メニューも表示する。
func popup_at_panel(menu: PopupMenu, id: String) -> void:
	var window: Window = _windows.get(id, get_window())
	if _windows.has(id):
		window.add_child(menu)
	else:
		add_child(menu)
	var point := window.get_mouse_position()
	if _context_window == window.get_instance_id() and _context_frame == Engine.get_process_frames():
		point = _context_point
	if OS.get_name() == "Windows" and id == "timeline" and _windows.has(id) \
			and menu.name == &"StoryRulerMenu" and not window.gui_embed_subwindows \
			and not window.is_embedded() and not menu.is_embedded():
		# OSのメニューには、入力を受けた別窓のクライアント原点も必要。
		menu.position = DisplayServer.window_get_position(window.get_window_id()) \
			+ Vector2i(window.get_final_transform() * point)
	else:
		menu.position = Vector2i(point if window.gui_embed_subwindows else window.get_screen_transform() * point)
	menu.popup()
	window.set_input_as_handled()


# 一つのグループは表示枠を一つ使う。解除後の順番はエリア側に残す。
func _group_of(id: String) -> Dictionary:
	for group in _groups:
		if id in group.tabs:
			return group
	return {}


# 同じグループの複数のタブを移動メニューに重複して数えない。
func _slots(area: int) -> Array[String]:
	var ids: Array[String] = []
	for id: String in _areas[area]:
		if _closed.has(id) or _windows.has(id):
			continue
		var group := _group_of(id)
		if group.is_empty() or group.tabs[0] == id:
			ids.append(id)
	return ids


# 追加前の所属を外し、残っているタブの選択を保つ。
func _leave(id: String) -> void:
	var group := _group_of(id)
	if group.is_empty():
		return
	group.tabs.erase(id)
	if group.tabs.is_empty():
		_groups.erase(group)
	elif group.active == id:
		group.active = group.tabs[0]


# 同一エリアの既存グループに追加する。新規の場合は単独のタブから始める。
func _join(id: String, group: Dictionary) -> void:
	if not group.is_empty() and (_area_of(id) != _area_of(group.tabs[0]) or id in group.tabs):
		return
	_leave(id)
	if group.is_empty():
		group = {"tabs": [], "active": id}
		_groups.append(group)
	group.tabs.append(id)
	group.active = id
	_arrange()


# グループの最後の一枚でも、明示的に解除するまではタブを表示する。
func _ungroup(id: String) -> void:
	_leave(id)
	_arrange()


# 選択中のタブだけに描画と入力の領域を割り当てる。
func _activate(id: String, group: Dictionary, bar: HBoxContainer) -> void:
	group.active = id
	for i in group.tabs.size():
		var member: String = group.tabs[i]
		_panels[member].visible = member == id
		var tab: Button = bar.get_child(i)
		tab.set_pressed_no_signal(member == id)


# タブ上では「ウィンドウ配置」の中身を直接開き、選択は変更しない。
func _tab_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var menu := PopupMenu.new()
		_fill_placement(menu, id)
		preload("cutscene_popup_style.gd").apply(menu)
		_show_popup(menu)


# メディアはフォルダー名をタブ、パスをヒントと表示メニューに使う。
func _caption(id: String, full := false) -> String:
	if not id.begins_with("media"):
		return TITLES[id]
	var folder: String = _panels[id].folder_label()
	if full:
		return folder if folder.begins_with("user://") or OS.get_name() != "Windows" else folder.replace("/", "\\")
	var leaf := folder.trim_suffix("/").get_file()
	return folder if leaf.is_empty() or folder.ends_with(":/") else leaf


# 分割の組み直しでタブが解放されると、古い接続も自動で外れる。
class PanelTab extends Button:
	var _media_path := false

	func refresh(layout: Control, id: String) -> void:
		_media_path = id.begins_with("media")
		text = layout._caption(id)
		tooltip_text = layout._caption(id, true)

	# 省略した名前と素材の完全パスは引き続き案内する。
	func _get_tooltip(_at: Vector2) -> String:
		return "" if not _media_path and _full_name_fits() else tooltip_text

	# 実際のボタンの字形と余白を使い、境界や計測できない構成では案内を残す。
	func _full_name_fits() -> bool:
		if text.is_empty() or text != tooltip_text or not clip_text \
				or autowrap_mode != TextServer.AUTOWRAP_OFF or icon != null or has_theme_icon("icon") \
				or get_theme_constant("outline_size") > 0:
			return false
		var translated := atr(text)
		var font := get_theme_font("font")
		var font_size := get_theme_font_size("font_size")
		if translated.is_empty() or translated.contains("\n") or font == null or font_size <= 0:
			return false
		var paragraph := TextParagraph.new()
		paragraph.break_flags = TextServer.BREAK_MANDATORY | autowrap_trim_flags
		if text_direction == Control.TEXT_DIRECTION_INHERITED:
			paragraph.direction = TextServer.DIRECTION_RTL if is_layout_rtl() else TextServer.DIRECTION_LTR
		else:
			paragraph.direction = text_direction as TextServer.Direction
		var locale := language
		if locale.is_empty():
			var domain := get_translation_domain()
			if TranslationServer.has_domain(domain):
				locale = TranslationServer.get_or_add_domain(domain).get_locale_override()
			if locale.is_empty():
				locale = TranslationServer.get_locale()
		if not paragraph.add_string(translated, font, font_size, locale):
			return false
		var width := paragraph.get_non_wrapped_size().x
		# clip_text が有効な素の Button では最小幅に本文の幅が入らない。
		var available := size.x - get_minimum_size().x
		return is_finite(width) and width > 0.0 and available > ceilf(width)


# 幅を等分し、短い枠では省略した正式名をツールチップにも表示する。
func _tab_frame(group: Dictionary) -> VBoxContainer:
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 0)
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	frame.add_child(bar)
	for id: String in group.tabs:
		var tab := PanelTab.new()
		tab.name = "StoryTab_" + id
		tab.refresh(self, id)
		if id.begins_with("media"):
			_panels[id].folder_changed.connect(tab.refresh.bind(self, id))
		tab.clip_text = true
		tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tab.custom_minimum_size.y = 24
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.add_theme_font_size_override("font_size", 13)
		tab.add_theme_color_override("font_color", Color("#999999"))
		tab.add_theme_color_override("font_pressed_color", Color.WHITE)
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("#373737") if state == "normal" else Color("#494949")
			style.border_color = Color("#606060")
			style.set_border_width_all(1)
			tab.add_theme_stylebox_override(state, style)
		tab.pressed.connect(_activate.bind(id, group, bar))
		tab.gui_input.connect(_tab_input.bind(id))
		bar.add_child(tab)
		var panel: Control = _panels[id]
		panel.size_flags_stretch_ratio = 1.0
		frame.add_child(panel)
	_activate(group.active, group, bar)
	return frame


# グループへの追加先には同じエリアのグループだけを表示する。
func _group_menu(menu: PopupMenu, id: String) -> void:
	var local: Array[Dictionary] = []
	for group in _groups:
		if _area_of(group.tabs[0]) == _area_of(id):
			local.append(group)
	menu.add_separator()
	if not local.is_empty():
		var choices := PopupMenu.new()
		for i in local.size():
			var labels: Array[String] = []
			for member: String in local[i].tabs:
				labels.append(_caption(member))
			choices.add_check_item("[" + ",".join(labels) + "]", i)
			choices.set_item_checked(i, id in local[i].tabs)
		choices.id_pressed.connect(func(i: int): _join.call_deferred(id, local[i]))
		menu.add_submenu_node_item("ウィンドウのグループに追加", choices)
	menu.add_item("ウィンドウのグループを作成", CREATE_GROUP)
	menu.add_item("ウィンドウのグループから外す", LEAVE_GROUP)
	menu.set_item_disabled(menu.item_count - 1, _group_of(id).is_empty())


# メニューが閉じてから分割枠を組み直す。
func _placement_action(action: int, id: String) -> void:
	match action:
		DETACH: _detach(id)
		INTEGRATE: _integrate(id)
		CLOSE_PANEL: _set_open(id, false)
		CREATE_GROUP: _join(id, {})
		LEAVE_GROUP: _ungroup(id)
		_: move_panel(id, action)


# 表示メニューはタブで隠れたパネルも開いているものとして扱う。
func install_view_menu(menu: PopupMenu, meter: Control) -> void:
	_meter = meter
	menu.about_to_popup.connect(_refresh_view.bind(menu))
	menu.id_pressed.connect(_toggle_view)


# 各パネルと追加の表示項目を、実機の順で同じメニューに入れる。
func append_view_item(menu: PopupMenu, label: String) -> bool:
	for id: String in VIEW_ORDER:
		if label == TITLES[id]:
			menu.add_check_item(label, VIEW_IDS.find(id))
			menu.set_item_checked(menu.item_count - 1, not _closed.has(id))
			return true
	if label == "音量レベルメーターの表示":
		menu.add_check_item(label, LEVEL_METER)
		menu.set_item_checked(menu.item_count - 1, _meter.visible)
		return true
	if label != "メディアエクスプローラー":
		return false
	var explorers := PopupMenu.new()
	explorers.name = &"StoryMediaViews"
	for i in 4:
		var id := "media%d" % (i + 1)
		explorers.add_check_item(TITLES[id], VIEW_IDS.find(id))
	explorers.about_to_popup.connect(_refresh_view.bind(explorers))
	explorers.id_pressed.connect(_toggle_view)
	menu.add_submenu_node_item("メディアエクスプローラー", explorers)
	return true


# 別窓の閉じるボタンを使った場合も次に開くときにチェックを同期する。
func _refresh_view(menu: PopupMenu) -> void:
	for i in menu.item_count:
		if menu.get_item_id(i) == LEVEL_METER:
			menu.set_item_checked(i, _meter.visible)
		elif menu.is_item_checkable(i) and menu.get_item_id(i) >= 0 and menu.get_item_id(i) < VIEW_IDS.size():
			var id: String = VIEW_IDS[menu.get_item_id(i)]
			menu.set_item_checked(i, not _closed.has(id))
			if id.begins_with("media"):
				menu.set_item_text(i, _caption(id, true))


# 表示とエクスプローラーの階層で共通の番号を使う。
func _toggle_view(index: int) -> void:
	if index == LEVEL_METER:
		_meter.visible = not _meter.visible
		return
	if index >= 0 and index < VIEW_IDS.size():
		_set_open.call_deferred(VIEW_IDS[index], _closed.has(VIEW_IDS[index]), true)


# 閉じた別窓は表示を戻したときも同じ場所を使う。
func _set_open(id: String, opened: bool, preserve_integrated_focus := false) -> void:
	if opened:
		_closed.erase(id)
	else:
		var closes_player := id == "player" and not _closed.has(id)
		_closed[id] = true
		if closes_player:
			# 既に隠れた分離窓には可視性の通知が来ないため、状態遷移を起動元へ通知する。
			var player: Control = _panels.get(id)
			if player != null:
				player_closed.emit(player)
	if _windows.has(id):
		_sync_windows()
		return
	# 統合枠の付け直しで、対象外のパネルまで一時的にツリーから外れる。
	var view := get_viewport()
	var window := get_window()
	var owner: WeakRef
	var owner_panel_id := ""
	if preserve_integrated_focus and _can_restore_open_focus(window):
		var focused := view.gui_get_focus_owner()
		if focused != null:
			for other_id: String in _panels:
				var panel: Control = _panels[other_id]
				if other_id != id and not _closed.has(other_id) and not _windows.has(other_id) \
						and panel.is_visible_in_tree() and focused.get_viewport() == view \
						and (panel == focused or panel.is_ancestor_of(focused)):
					owner = weakref(focused)
					owner_panel_id = other_id
					break
	if not opened:
		_leave(id)
	_arrange()
	if owner == null or get_viewport() != view or not _can_restore_open_focus(window) \
			or view.gui_get_focus_owner() != null or _closed.has(owner_panel_id) or _windows.has(owner_panel_id):
		return
	var control: Control = owner.get_ref()
	var panel: Control = _panels.get(owner_panel_id)
	if control != null and panel != null and control.is_visible_in_tree() \
			and control.get_viewport() == view and control.focus_mode != Control.FOCUS_NONE \
			and (panel == control or panel.is_ancestor_of(control)):
		control.grab_focus()


# 別の窓や排他的なPopupが入力先なら、統合枠のフォーカスには触れない。
func _can_restore_open_focus(window: Window) -> bool:
	if window == null or not window.visible or not window.is_inside_tree():
		return false
	var exclusive := window.get_last_exclusive_window()
	return (exclusive == null or exclusive == window) and (DisplayServer.get_name() == "headless" or window.has_focus())


# Windowsでは非表示にした窓を作り直すとき、最大化中の寸法が通常寸法に変わる。
# 移動だけではサイズ変更通知が来ないので、表示中の通常窓だけ位置も追う。
class PanelWindow extends Window:
	var normal_rect: Rect2i
	var maximized := false

	func _process(_delta: float) -> void:
		remember()

	func remember() -> void:
		if not visible:
			return
		if borderless and maximized:
			return
		if mode == MODE_WINDOWED:
			normal_rect = Rect2i(position, size)
			maximized = false
		elif not borderless and mode == MODE_MAXIMIZED:
			maximized = true

	# Windowsの枠なし窓は、OSの最大化後もMODE_WINDOWEDを返す。
	func set_frame_zoom(value: bool) -> void:
		if not borderless:
			mode = MODE_MAXIMIZED if value else MODE_WINDOWED
			return
		if value and not maximized:
			remember()
		maximized = value
		var rect := DisplayServer.screen_get_usable_rect(current_screen) if value else normal_rect
		position = rect.position
		size = rect.size

	func display(opened: bool) -> void:
		if visible == opened:
			return
		if not opened:
			remember()
			hide()
			return
		mode = MODE_WINDOWED
		position = normal_rect.position
		size = normal_rect.size
		show()
		if maximized:
			set_frame_zoom(true)


# 編集画面から離れたときに、分離したパネルだけが残るのを防ぐ。
func _sync_windows() -> void:
	for id: String in _windows:
		var window: PanelWindow = _windows[id]
		window.display(is_visible_in_tree() and not _closed.has(id))


# ネイティブウィンドウの表示領域に収まるよう初回の位置・サイズを決める。
func _window_rect(id: String, panel: Control) -> Rect2i:
	var screen := get_window().current_screen
	var available := DisplayServer.screen_get_usable_rect(screen)
	var rect: Rect2i = _last_rect.get(id, Rect2i(Vector2i(panel.get_screen_position()), Vector2i(panel.size)))
	for i in DisplayServer.get_screen_count():
		var bounds := DisplayServer.screen_get_usable_rect(i)
		if bounds.has_point(rect.get_center()):
			available = bounds
			break
	# 初回だけ開きやすい寸法を使う。手動で縮めた別窓は前回の寸法で戻す。
	if not _last_rect.has(id):
		rect.size = rect.size.max(Vector2i(360, 240))
	rect.size = rect.size.min(available.size)
	rect.position = rect.position.clamp(available.position, available.end - rect.size)
	return rect


# 分離先のビューポートで親と同じ入力段階に右クリックを受け取る。
class PanelHost extends "res://scripts/strategy/cutscene_window_frame.gd":
	var receive: Callable
	var key_handler: Callable

	# 各入力欄で使い終わったキーを除き、親と共通のショートカットへ渡す。
	func _unhandled_key_input(event: InputEvent) -> void:
		key_handler.call(event, get_viewport())


	# 操作を受けた窓を渡し、背景の親画面へ誤ってメニューを出さない。
	func _input(event: InputEvent) -> void:
		if frame_input(event):
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			receive.call(event, get_window())


# 「表示」の固定名と区別し、別窓ではいま編集している対象を示す。
func set_window_title(id: String, caption: String) -> void:
	if _window_titles.get(id) == caption:
		return
	_window_titles[id] = caption
	if _windows.has(id):
		_windows[id].title = caption


# タブを分離すると単独の窓になる。残りのタブと他の別窓は再作成しない。
func _detach(id: String) -> void:
	if _windows.has(id):
		return
	var panel: Control = _panels[id]
	var rect := _window_rect(id, panel)
	_leave(id)
	var window := PanelWindow.new()
	window.normal_rect = rect
	window.maximized = _maximized.has(id)
	window.name = "StoryWindow_" + id
	window.title = _window_titles.get(id, TITLES[id])
	window.visible = false
	window.force_native = true
	window.borderless = id in PanelHost.PANELS
	window.transient = true
	window.exclusive = false
	window.wrap_controls = true
	# 色設定は固有の最小寸法まで縮められる。
	window.min_size = Vector2i(panel.get_combined_minimum_size().ceil()) if id == "color" else Vector2i(320, 220)
	window.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	window.close_requested.connect(_set_open.bind(id, false))
	window.files_dropped.connect(_receive_files.bind(id))
	add_child(window)
	var host := PanelHost.new()
	host.receive = _panel_input
	host.key_handler = panel_key.emit
	window.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_windows[id] = window
	panel.reparent(host, false)
	host.setup_frame(id)
	host.integrate_requested.connect(_integrate.bind(id), CONNECT_DEFERRED)
	panel.show()
	_arrange()
	_sync_windows()


# 別窓が受けたドロップだけを、元の編集面と同じ素材読み込みへ渡す。
func _receive_files(paths: PackedStringArray, id: String) -> void:
	var parent_window := get_window()
	var exclusive := parent_window.get_last_exclusive_window()
	if exclusive != null and exclusive != parent_window:
		return
	if is_visible_in_tree() and _windows.has(id) and not _closed.has(id):
		drop_window = _windows[id]
		files_received.emit(paths)
		drop_window = null


# 元のエリアに単独枠として戻し、次の分離時に前回の窓位置を使う。
func _integrate(id: String) -> void:
	if not _windows.has(id):
		return
	var window: PanelWindow = _windows[id]
	window.remember()
	_last_rect[id] = window.normal_rect
	if window.maximized:
		_maximized[id] = true
	else:
		_maximized.erase(id)
	_windows.erase(id)
	window.hide()
	_arrange()
	window.queue_free()
