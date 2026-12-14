# カットシーンの一覧。描画対象を見える行だけに絞り、帯と同じ選択を参照する。
# シーンは現在の編集面と、そこから開ける埋め込みを表示する。
extends Control

const HEAD := 23
const ROW := 27
const MARK_ROW := 28
const FILTERS := ["メディアオブジェクトを表示する", "フィルタオブジェクトを表示する", "制御オブジェクトを表示する",
	"映像(画像)系のオブジェクトを表示する", "音声系のオブジェクトを表示する"]
const COMMANDS := ["切り取り", "コピー", "貼り付け", "削除", "複製", "グループ化", "グループ解除"]

var board: Variant
var panel_id: String
var rows: Array[int] = []
var filters := [true, true, true, true, true]
var _scroll := VScrollBar.new()
var _hover := -1
var _right_origin := Vector2.INF
var _right_scroll := 0.0
var _right_moved := false


# 非表示のときは一覧の再構築を省く。
func setup(editor: Control, id: String) -> void:
	board = editor
	panel_id = id
	custom_minimum_size = Vector2(124, HEAD + ROW)
	clip_contents = true
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	_scroll.offset_top = HEAD
	_scroll.step = 0 if id == "markers" else 1
	if id == "markers":
		# ドラッグは1px単位で、矢印のあるテーマの送りは1行単位。
		_scroll.custom_step = 1
	_scroll.value_changed.connect(func(_value: float): queue_redraw())
	visibility_changed.connect(sync_rows)
	visibility_changed.connect(func(): _right_origin = Vector2.INF)
	resized.connect(_resize_bar)
	mouse_exited.connect(func(): _hover = -1; queue_redraw())


# 選択した帯が外から変わったときも同じ行を表示する。
func sync_rows() -> void:
	if not is_visible_in_tree():
		return
	rows.clear()
	if panel_id == "markers":
		if not board.shot.is_empty():
			for i in board._marker_list.item_count:
				rows.append(board._marker_list.get_item_metadata(i))
		_resize_bar()
		_reveal_row(rows.find(board._marker_index))
		queue_redraw()
		return
	if panel_id == "scenes":
		# -1は現在、-2から順にRootとその下の親を表す。
		for depth in board._navigation.parents.size():
			rows.append(-2-depth)
		rows.append(-1)
	var tracks: Array = board.shot.get("tracks", [])
	for i in tracks.size():
		var track: Dictionary = tracks[i]
		if panel_id == "scenes":
			if track.get("shot") is Dictionary:
				rows.append(i)
		else:
			var kind: String = track.kind
			var category: int = board._timeline.object_category(kind)
			if filters[category] and filters[4 if kind == "audio" else 3]:
				rows.append(i)
	_resize_bar()
	if panel_id == "objects":
		_reveal_row(rows.find(board.selected))
	queue_redraw()


# 外部から移動した選択行が見切れるときだけ一覧を送る。
func _reveal_row(row: int) -> void:
	if row >= 0:
		_scroll.value = clampf(_scroll.value, row - _scroll.page + 1, row)


# 行単位でスクロールする。
func _resize_bar() -> void:
	_scroll.max_value = rows.size()
	_scroll.page = maxf(1, (size.y - HEAD) / MARK_ROW if panel_id == "markers" else floorf((size.y - HEAD) / ROW))
	_scroll.visible = rows.size() > _scroll.page
	queue_redraw()


# 右端の小ボタンと行の当たり判定を同じ幅で計算する。
func _width() -> float:
	return size.x - (_scroll.size.x if _scroll.visible else 0.0)


# 余白と見出しを除いた行を返す。
func _row_at(point: Vector2) -> int:
	var row := int(_scroll.value) + floori((point.y - HEAD) / ROW)
	if panel_id == "markers":
		row = floori((point.y - HEAD + roundi(_scroll.value * MARK_ROW)) / MARK_ROW)
	return row if point.y >= HEAD and row < rows.size() else -1


# 見出し、選択色、鍵と表示チェックを描く。
func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	if panel_id == "markers":
		var shift := roundi(_scroll.value * MARK_ROW)
		var title_font := preload("cutscene_ui_font.gd").regular()
		for row in range(floori(float(shift) / MARK_ROW), rows.size()):
			var y := HEAD + row * MARK_ROW - shift
			if y >= size.y:
				break
			_draw_marker(title_font, row, rows[row], y)
		# 半端に送った先頭行を見出しで覆う。
		draw_rect(Rect2(0, 0, size.x, HEAD), Color("202020"))
		draw_rect(Rect2(1, 1, size.x - 2, 20), Color("404040"))
		draw_rect(Rect2(0, 0, size.x, size.y), Color("585858"), false)
		for i in 4:
			draw_rect(Rect2(6 + i % 2 * 7, 6 + floori(i / 2.0) * 7, 5, 5), Color.WHITE)
		var title: String = board._panel_layout.TITLES[panel_id]
		var points := 13
		while points > 9 and title_font.get_string_size(title, 0, -1, points).x > size.x - 102:
			points -= 1
		draw_string(title_font, Vector2(24, 12 + roundi(points * 0.35)), title, 0, size.x - 72, points)
		var plus := Vector2(size.x - 36, 12)
		draw_rect(Rect2(plus - Vector2(5, 1), Vector2(10, 2)), Color.WHITE)
		draw_rect(Rect2(plus - Vector2(1, 5), Vector2(2, 10)), Color.WHITE)
		for dy in [-4, 4]:
			draw_line(Vector2(size.x - 18, 12 - dy), Vector2(size.x - 10, 12 + dy), Color.WHITE, 2.5, true)
		return
	draw_rect(Rect2(0, 0, size.x, HEAD), Color("393939"))
	for i in 4:
		draw_rect(Rect2(4 + i % 2 * 7, 5 + floori(i / 2.0) * 7, 5, 5), Color.WHITE)
	draw_string(font, Vector2(22, 16), board._panel_layout.TITLES[panel_id], HORIZONTAL_ALIGNMENT_LEFT, size.x - 82, 12)
	draw_string(font, Vector2(size.x - 18, 17), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	if panel_id == "scenes":
		draw_string(font, Vector2(size.x - 60, 17), "＋ −", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.GRAY)
	var selected_ids := _selected_ids()
	for row in range(int(_scroll.value), mini(rows.size(), int(_scroll.value + _scroll.page) + 1)):
		var index := rows[row]
		var y := HEAD + (row - int(_scroll.value)) * ROW
		var active: bool = index == -1 or (panel_id == "objects" and selected_ids.has(board.shot.tracks[index].id))
		if active or row == _hover:
			draw_rect(Rect2(1, y, _width() - 2, ROW - 1), Color("7070bc") if active else Color("494949"))
		var title: String = board._scene_title() if index < 0 else ""
		if index < -1:
			title = board._navigation.parents[-2-index].title
		if index >= 0:
			var track: Dictionary = board.shot.tracks[index]
			title = board._scene_title(track) if panel_id == "scenes" else board._object_label(track)
			if panel_id == "objects":
				var x := _width() - 41
				var locked: bool = track.get("locked", false)
				var ink := Color.WHITE if locked else Color.GRAY
				draw_rect(Rect2(x, y + 12, 10, 8), ink)
				draw_arc(Vector2(x + (5 if locked else 8), y + 12), 4, PI, TAU, 10, ink, 2)
				var box := Rect2(x + 17, y + 3, 20, 20)
				draw_rect(box, Color("555555"))
				draw_rect(box, Color.GRAY, false)
				if board._preview_state(track) not in ["消音", "非表示"]:
					draw_polyline(PackedVector2Array([box.position + Vector2(3, 10), box.position + Vector2(8, 16), box.position + Vector2(17, 4)]), Color.WHITE, 2)
		var icon := Rect2(5, y + 5, 16, 16)
		draw_rect(icon, Color.BLACK)
		draw_rect(icon, Color.LIGHT_GRAY, false)
		if panel_id == "scenes":
			for j in 4:
				for dx in [1, 13]:
					draw_rect(Rect2(5 + dx, y + 6 + j * 4, 2, 2), Color.WHITE)
		else:
			draw_polyline(PackedVector2Array([Vector2(6, y + 17), Vector2(11, y + 11), Vector2(15, y + 15), Vector2(19, y + 12)]), Color.WHITE, 2)
		draw_string(font, Vector2(26, y + 19), title, HORIZONTAL_ALIGNMENT_LEFT, _width() - (74 if panel_id == "objects" else 28), 14)


# 一覧は時刻順、選択は元の番号で扱い同時刻の目印を区別する。
func _draw_marker(font: Font, row: int, index: int, y: int) -> void:
	var marker: Dictionary = board._markers()[index]
	var active: bool = board._marker_index == index
	if active or row == _hover:
		draw_rect(Rect2(1, y, _width() - 2, MARK_ROW - 1), Color("7070bc") if active else Color("494949"))
	var at := roundi(float(marker.time) * 100)
	var stamp := "%02d:%02d.%02d" % [floori(at / 6000.0), floori(at / 100.0) % 60, at % 100]
	draw_string(font, Vector2(6, y + 18), stamp + "  " + str(marker.name), HORIZONTAL_ALIGNMENT_LEFT, _width() - 10, 13)


# 時刻順の行番号でなく、押したマーク自体を保持する。
func _marker_context(point: Vector2) -> void:
	var row := _row_at(point)
	if row < 0:
		board._panel_layout.open_menu(panel_id)
		return
	var index := rows[row]
	var target: Dictionary = board._markers()[index]
	var menu := PopupMenu.new()
	menu.name = &"StoryMarkerMenu"
	menu.add_item("マークのメモを変更", 0)
	menu.add_item("マークを削除", 1)
	menu.id_pressed.connect(func(id: int):
		var markers: Array = board._markers()
		if index >= markers.size() or not is_same(markers[index], target):
			return
		if id == 0:
			preload("cutscene_mark_dialog.gd").open(board, 0.0, index, get_window())
		elif id == 1:
			board._delete_marker(index))
	board._panel_layout.append_menu(menu, panel_id)
	board._panel_layout._show_popup(menu, panel_id)


# 右ボタンは解放時にメニューを開く。ドラッグを始めたら元の行に戻っても開かない。
func _list_pointer(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_right_origin = event.position
			_right_scroll = _scroll.value
			_right_moved = false
		elif _right_origin != Vector2.INF:
			var start := _right_origin
			_right_origin = Vector2.INF
			if not _right_moved and start.distance_to(event.position) < 4.0:
				if panel_id == "markers":
					_marker_context(start)
				else:
					open_context(start)
		return true
	if event is InputEventMouseMotion and _right_origin != Vector2.INF:
		if not event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_right_origin = Vector2.INF
			return false
		var delta: Vector2 = event.position - _right_origin
		_right_moved = _right_moved or delta.length() >= 4.0
		if _right_moved:
			_scroll.value = _right_scroll - (delta.y / MARK_ROW if panel_id == "markers" else roundf(delta.y / ROW))
			_hover = _row_at(event.position)
			queue_redraw()
		return true
	return false


# 行の選択、表示、鍵は既存の編集操作を使う。
func _gui_input(event: InputEvent) -> void:
	if panel_id in ["scenes", "markers"] and _list_pointer(event):
		accept_event()
		return
	if event is InputEventMouseMotion:
		_hover = _row_at(event.position)
		queue_redraw()
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll.value += -3 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 3
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if event.position.y < HEAD:
		if event.position.x >= size.x - 22:
			board._panel_layout._set_open.call_deferred(panel_id, false)
		elif panel_id == "markers" and event.position.x >= size.x - 46 and not board.shot.is_empty():
			board._add_marker()
		return
	var row := _row_at(event.position)
	if row >= 0 and panel_id == "scenes" and rows[row] < -1:
		board._navigation.back_to(board, -2-rows[row])
		return
	if row < 0 or rows[row] < 0:
		return
	var index := rows[row]
	if panel_id == "markers":
		board._select_marker(index)
	elif panel_id == "scenes":
		board._navigation.enter(board, board.shot.tracks[index])
	elif event.position.x >= _width() - 25:
		board._layer_action(index, 2 if board.shot.tracks[index].kind == "audio" else 1)
	elif event.position.x >= _width() - 48:
		board._layer_action(index, 3)
	elif not board.shot.tracks[index].get("locked", false):
		board._select_band(index, event.is_command_or_control_pressed())
		board.reveal_selected_band()


# 履歴や追加で主選択だけ変わった場合も、編集対象と強調表示を一致させる。
func _selected_ids() -> Dictionary:
	if panel_id != "objects" or board.selected < 0:
		return {}
	return board._command_band_ids(false)


# 行と余白で実機のメニューを切り替える。未接続の項目は無効表示する。
func open_context(point := Vector2.INF) -> void:
	var row := _row_at(get_local_mouse_position() if point == Vector2.INF else point)
	var menu := PopupMenu.new()
	menu.name = &"StoryListMenu"
	if panel_id == "scenes":
		if row >= 0 and rows[row] < -1:
			board._navigation.back_to(board, -2-rows[row])
			if board._navigation.parents.size() != row:
				menu.free()
				return
		var track: Dictionary = board.shot.tracks[rows[row]] if row >= 0 and rows[row] >= 0 else {}
		preload("cutscene_scene_heading.gd").fill(menu, board, track, false, row < 0)
	else:
		if row >= 0 and not board.shot.tracks[rows[row]].get("locked", false):
			if not _selected_ids().has(board.shot.tracks[rows[row]].id):
				board._select_band(rows[row], false)
		var locked: bool = row >= 0 and board.shot.tracks[rows[row]].get("locked", false)
		for i in COMMANDS.size():
			if row < 0 and i != 2:
				continue
			menu.add_item(COMMANDS[i], i)
			menu.set_item_disabled(menu.item_count - 1, locked or (i == 2 and board._band_clipboard.is_empty()) or (i == 5 and board._command_band_ids().size() < 2) or (i == 6 and not board._current().has("band_group")))
		menu.id_pressed.connect(_command)
		var options := PopupMenu.new()
		for i in FILTERS.size():
			options.add_check_item(FILTERS[i], i)
			options.set_item_checked(i, filters[i])
		options.id_pressed.connect(_filter)
		menu.add_submenu_node_item("オプション", options)
	board._panel_layout.append_menu(menu, panel_id)
	if panel_id == "scenes" and row >= 0:
		# 実機の一覧行はチェックのない項目にも左の余白がある。
		var panel := menu.theme.get_stylebox("panel", "PopupMenu").duplicate() as StyleBoxFlat
		panel.content_margin_left += 16
		panel.content_margin_right += 34
		menu.add_theme_stylebox_override("panel", panel)
	board._panel_layout._show_popup(menu, panel_id)


# 選択中の帯の編集を既存の履歴にまとめる。
func _command(id: int) -> void:
	match id:
		0: board._remove_bands(true)
		1: board._copy_bands()
		2: board._paste_bands()
		3: board._remove_bands(false)
		4: board._duplicate_bands()
		5, 6: board._group_bands(id == 6)


# 表示対象だけを変え、台本は変更しない。
func _filter(index: int) -> void:
	filters[index] = not filters[index]
	sync_rows()
