# カットシーンの一覧。描画対象を見える行だけに絞り、帯と同じ選択を参照する。
# シーンは現在の編集面と、そこから開ける埋め込みを表示する。
extends Control

const FilterObjects := preload("cutscene_filter_objects.gd")
const Clock := preload("cutscene_clock.gd")
const HEAD := 23
const SCENE_TOP := 25
const ROW := 28
const LIST_ROW := ROW
const Selection := preload("cutscene_object_selection.gd")
const FILTERS := ["メディアオブジェクトを表示する", "フィルタオブジェクトを表示する", "制御オブジェクトを表示する",
	"映像(画像)系のオブジェクトを表示する", "音声系のオブジェクトを表示する"]
const COMMANDS := ["切り取り", "コピー", "貼り付け", "削除", "複製", "グループ化", "グループ解除"]

var board: Variant
var panel_id: String
var rows: Array[int] = []
var _standalone := {}
var _labels := preload("cutscene_scene_labels.gd").new()
var _scene_indices: Array[int] = []
var _scene_first := 0
var filters := [true, true, true, true, true]
var _scroll := VScrollBar.new()
var _hover := -1
var _scene_root := false
var _scene_locked := false
var _scene_origin := Vector2.INF
var _scene_row := -1
var _scene_entry := {}
var _scene_owner := {}
var _scene_slot := -1
var _scene_drag := false
var _right_origin := Vector2.INF
var _right_scroll := 0.0
var _right_moved := false
var _right_object := ""
var _right_object_shot: Dictionary = {}
var _right_marker: Variant = null
var _right_marker_shot: Dictionary = {}
var _frame_first := 0
var _frame_last := -1


# 非表示のときは一覧の再構築を省く。
func setup(editor: Control, id: String) -> void:
	board = editor
	panel_id = id
	set_process_input(false)
	custom_minimum_size = Vector2(124, HEAD + LIST_ROW)
	clip_contents = true
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	_scroll.offset_top = HEAD
	_scroll.step = 0
	_scroll.custom_step = 1
	_scroll.value_changed.connect(func(_value: float): queue_redraw())
	visibility_changed.connect(sync_rows)
	visibility_changed.connect(_cancel_scene)
	visibility_changed.connect(func():
		_right_origin = Vector2.INF
		_right_object_shot = {}
		if panel_id == "markers":
			_clear_right_marker())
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
	if panel_id == "objects":
		_sync_objects(true)
		return
	# -1は現在、-2から順に親。独立面の行番号は親と重ならないようその先に割り振る。
	_standalone.clear()
	var parents: Array = board._navigation.parents
	var current: Dictionary = board._navigation.current_scene(board)
	var root: Dictionary = board._navigation.document(board.shot)
	_labels.begin(root)
	_collect_scenes(parents,current,root)
	# 対象がなくなったときはすべて表示し、一覧を空にしない。
	if rows.is_empty() and _labels.selected != null:
		_labels.selected = null
		_collect_scenes(parents,current,root)
	_resize_bar()
	queue_redraw()


func _collect_scenes(parents: Array, current: Dictionary, root: Dictionary) -> void:
	_scene_indices.clear()
	for depth in parents.size():
		if _labels.include(parents[depth].model):
			rows.append(-2-depth)
	if current.is_empty() and _labels.include(board.shot):
		rows.append(-1)
	_scene_first = rows.size()
	var entries: Array = root.get("editor_scenes", [])
	for i in entries.size():
		var entry: Dictionary = entries[i]
		if not _labels.include(entry.shot):
			continue
		if is_same(current, entry):
			rows.append(-1)
		elif parents.size() < 2 or not is_same(parents[1].model, entry.shot):
			var key := -2 - parents.size() - _standalone.size()
			_standalone[key] = entry
			rows.append(key)
		else:
			continue
		_scene_indices.append(i)
	var tracks: Array = board.shot.get("tracks", [])
	for i in tracks.size():
		if tracks[i].get("shot") is Dictionary and _labels.include(tracks[i].shot):
			rows.append(i)


func _choose_label(value: Variant) -> void:
	_labels.selected = value
	_hover = -1
	_scroll.value = 0
	sync_rows()


func _open_labels() -> void:
	var menu := _labels.popup(_choose_label)
	board._panel_layout._show_popup(menu, panel_id)


# 帯の出入りがない区間では一覧を作り直さず、手動のスクロール位置も維持する。
func sync_frame() -> void:
	if not is_visible_in_tree() or board.shot.is_empty():
		return
	var line: Control = board._timeline
	var frame: int = line.frame_range._frame(line, board.time)
	if frame < _frame_first or frame > _frame_last:
		_sync_objects(false)


func _sync_objects(reveal: bool) -> void:
	rows.clear()
	_frame_first = 0
	_frame_last = -1
	if not board.shot.is_empty():
		var line: Control = board._timeline
		var frame: int = line.frame_range._frame(line, board.time)
		_frame_last = line.frame_range._frame(line, board.shot.duration)
		var tracks: Array = board.shot.tracks
		for i in tracks.size():
			var track: Dictionary = tracks[i]
			var span := Selection.frame_span(track, line.FPS)
			if frame < span.x:
				_frame_last = mini(_frame_last, span.x - 1)
			elif frame > span.y:
				_frame_first = maxi(_frame_first, span.y + 1)
			else:
				_frame_first = maxi(_frame_first, span.x)
				_frame_last = mini(_frame_last, span.y)
				var kind: String = track.kind
				if filters[line.object_category(kind)] and filters[4 if kind in FilterObjects.AUDIO_KINDS else 3]:
					rows.append(i)
		rows.sort_custom(func(a: int, b: int) -> bool:
			var x := int(tracks[a].get("layer", a + 1))
			var y := int(tracks[b].get("layer", b + 1))
			return x < y or (x == y and a < b))
	_resize_bar()
	if reveal:
		_reveal_row(rows.find(board.selected))
	_hover = _row_at(get_local_mouse_position()) if Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()) else -1
	queue_redraw()


# 外部から移動した選択行が見切れるときだけ一覧を送る。
func _reveal_row(row: int) -> void:
	if row >= 0:
		_scroll.value = clampf(_scroll.value, row - _scroll.page + 1, row)


# 行単位でスクロールする。
func _resize_bar() -> void:
	_scroll.max_value = rows.size()
	_scroll.page = maxf(1, (size.y - _row_top()) / LIST_ROW)
	_scroll.visible = rows.size() > _scroll.page
	queue_redraw()


# 右端の小ボタンと行の当たり判定を同じ幅で計算する。
func _width() -> float:
	return size.x - (_scroll.size.x if _scroll.visible else 0.0)


# 余白と見出しを除いた行を返す。
func _row_top() -> int:
	return SCENE_TOP if panel_id == "scenes" else HEAD


func _row_at(point: Vector2) -> int:
	var row := floori((point.y - _row_top() + roundi(_scroll.value * LIST_ROW)) / LIST_ROW)
	return row if point.y >= _row_top() and row < rows.size() else -1


# 見出し、選択色、鍵と表示チェックを描く。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	var selected := _selected_ids()
	var shift := roundi(_scroll.value * LIST_ROW)
	var title_font := preload("cutscene_ui_font.gd").regular()
	for row in range(floori(float(shift) / LIST_ROW), rows.size()):
		var y := _row_top() + row * LIST_ROW - shift
		if y >= size.y:
			break
		if panel_id == "objects":
			_draw_object(title_font, row, rows[row], y, selected)
		elif panel_id == "scenes":
			_draw_scene(title_font, row, rows[row], y)
		else:
			_draw_marker(title_font, row, rows[row], y)
	if panel_id != "scenes":
		# 半端に送った先頭行を見出しで覆う。
		draw_rect(Rect2(0, 0, size.x, HEAD), Color("202020"))
		draw_rect(Rect2(1, 1, size.x - 2, 20), Color("404040"))
		draw_rect(Rect2(0, 0, size.x, size.y), Color("585858"), false)
		for i in 4:
			draw_rect(Rect2(6 + i % 2 * 7, 6 + floori(i / 2.0) * 7, 5, 5), Color.WHITE)
		var title: String = board._panel_layout.TITLES[panel_id]
		var points := 10 if panel_id == "objects" else 13
		while points > 9 and title_font.get_string_size(title, 0, -1, points).x > size.x - 102:
			points -= 1
		draw_string(title_font, Vector2(24, 12 + roundi(points * 0.35)), title, 0, size.x - 72, points)
		if panel_id == "markers":
			var plus := Vector2(size.x - 36, 12)
			draw_rect(Rect2(plus - Vector2(5, 1), Vector2(10, 2)), Color.WHITE)
			draw_rect(Rect2(plus - Vector2(1, 5), Vector2(2, 10)), Color.WHITE)
		for dy in [-4, 4]:
			draw_line(Vector2(size.x - 18, 12 - dy), Vector2(size.x - 10, 12 + dy), Color.WHITE, 2.5, true)
		return
	if _scene_slot >= 0:
		draw_rect(Rect2(1, SCENE_TOP + _scene_slot * LIST_ROW - shift - 2, _width() - 2, 2), Color.WHITE)
	draw_rect(Rect2(0, 0, size.x, SCENE_TOP), Color("202020"))
	draw_rect(Rect2(1, 1, size.x - 2, 22), Color("404040"))
	draw_rect(Rect2(0, 0, size.x, size.y), Color("585858"), false, 1)
	for i in 4:
		draw_rect(Rect2(6 + i % 2 * 7, 6 + floori(i / 2.0) * 7, 5, 5), Color.WHITE)
	var caption := _labels.caption()
	var caption_width := title_font.get_string_size("シーンリスト", 0, -1, 13).x
	draw_set_transform(Vector2(24, 17), 0, Vector2(minf(1, (size.x - 91) / caption_width), 1))
	draw_string(title_font, Vector2.ZERO, caption, HORIZONTAL_ALIGNMENT_LEFT, maxf(caption_width, size.x - 91), 13)
	draw_set_transform(Vector2.ZERO)
	var add_at := Vector2(size.x - 58, 12)
	draw_rect(Rect2(add_at - Vector2(5, 1), Vector2(10, 2)), Color.WHITE)
	draw_rect(Rect2(add_at - Vector2(1, 5), Vector2(2, 10)), Color.WHITE)
	draw_rect(Rect2(size.x - 41, 11, 10, 2), _scene_minus_ink())
	for dy in [-4, 4]:
		draw_line(Vector2(size.x - 18, 12 - dy), Vector2(size.x - 10, 12 + dy), Color.WHITE, 2.5, true)


# 現在の独立面の行が見えるときだけ、既存の削除操作が使える。
func _scene_minus_ink() -> Color:
	if rows.has(-1) and not board._navigation.current_scene(board).is_empty():
		return Color.WHITE
	return Color("999999")


func _draw_scene(font: Font, row: int, index: int, y: int) -> void:
	var active := index == -1
	if active or row == _hover:
		draw_rect(Rect2(1, y, _width() - 2, LIST_ROW - 2), Color("7070bc") if active else Color("494949"))
	var title: String = board._scene_title() if index < 0 else ""
	if _standalone.has(index):
		title = board._scene_title(_standalone[index])
	elif index < -1:
		title = board._navigation.parents[-2-index].title
	if index >= 0:
		var track: Dictionary = board.shot.tracks[index]
		title = board._scene_title(track)
	var icon := Rect2(5, y + 4, 18, 18)
	draw_rect(icon, Color.WHITE)
	draw_rect(icon.grow(-1), Color.BLACK)
	for j in 6:
		for dx in [1, 15]:
			draw_rect(Rect2(5 + dx, y + 5 + j * 3, 2, 1), Color.LIGHT_GRAY)
	for dy in [8, 18]:
		draw_rect(Rect2(9, y + dy, 10, 1), Color("888888"))
	draw_string(font, Vector2(26, y + 18), title, HORIZONTAL_ALIGNMENT_LEFT, _width() - 28, 14)


# 実機の一覧では効果帯が三つの光、フィルタオブジェクトが歯車。
func _draw_kind(kind: String, y: int) -> void:
	if kind in FilterObjects.EFFECT_KINDS:
		for point in [Vector3(10, 11, 4), Vector3(19, 8, 2), Vector3(17, 17, 3)]:
			var shape := PackedVector2Array()
			for i in 8:
				var radius: float = point.z * (1.0 if i % 2 == 0 else 0.42)
				shape.append(Vector2(point.x, y + point.y) + Vector2.from_angle(i * PI / 4) * Vector2(radius, radius * 1.4))
			draw_colored_polygon(shape, Color.WHITE)
		return
	if kind in [FilterObjects.IMAGE, FilterObjects.AUDIO]:
		var center := Vector2(14, y + 13)
		draw_arc(center, 5.25, 0, TAU, 32, Color.WHITE, 2.5, true)
		for i in 8:
			var axis := Vector2.from_angle(i * PI / 4)
			draw_line(center + axis * 5.5, center + axis * 8, Color.WHITE, 4, true)
		return
	draw_rect(Rect2(6, y + 5, 16, 16), Color.WHITE)
	draw_rect(Rect2(7, y + 6, 14, 14), Color.BLACK)
	draw_circle(Vector2(17, y + 10), 2, Color.WHITE)
	draw_colored_polygon(PackedVector2Array([Vector2(7,y+16),Vector2(10,y+13),Vector2(15,y+18),
		Vector2(18,y+15),Vector2(21,y+18),Vector2(21,y+20),Vector2(7,y+20)]),Color.WHITE)


func _draw_object(font: Font, row: int, index: int, y: int, selected: Dictionary) -> void:
	var track: Dictionary = board.shot.tracks[index]
	var active := selected.has(track.id)
	var width := _width()
	if active or row == _hover:
		draw_rect(Rect2(1, y, width - 2, LIST_ROW - 2), Color("7070c0") if active else Color("606060"))
	_draw_kind(track.kind, y)
	draw_string(font, Vector2(26, y + 18), board._object_label(track), HORIZONTAL_ALIGNMENT_LEFT, width - 74, 14)
	var x := width - 42
	var locked: bool = track.get("locked", false)
	var ink := Color.WHITE if locked else Color("999999")
	draw_rect(Rect2(x, y + 11, 10, 8), ink)
	draw_arc(Vector2(x + 5, y + 9), 3, PI, TAU, 10, ink, 1.6, true)
	draw_line(Vector2(x + 2, y + 9), Vector2(x + 2, y + 12), ink, 2)
	if locked:
		draw_line(Vector2(x + 8, y + 9), Vector2(x + 8, y + 12), ink, 2)
	draw_circle(Vector2(x + 5, y + 14), 1.5, Color("606060"))
	var box := Rect2(width - 24, y + 3, 20, 20)
	draw_rect(box, Color("606060"))
	draw_rect(box, Color("909090"), false, 2)
	if board._preview_state(track) not in ["消音", "非表示"]:
		draw_polyline(PackedVector2Array([box.position + Vector2(4, 10), box.position + Vector2(8, 15),
			box.position + Vector2(16, 5)]), Color.WHITE, 2, true)


# 一覧は時刻順、選択は元の番号で扱い同時刻の目印を区別する。
func _draw_marker(font: Font, row: int, index: int, y: int) -> void:
	var marker: Dictionary = board._markers()[index]
	var active: bool = board._marker_index == index
	if active or row == _hover:
		draw_rect(Rect2(1, y, _width() - 2, LIST_ROW - 1), Color("7070bc") if active else Color("494949"))
	var at := roundi(float(marker.time) * 100)
	var stamp := "%02d:%02d.%02d" % [floori(at / 6000.0), floori(at / 100.0) % 60, at % 100]
	var kind := "［クリック待ち］" if marker.get("kind") == Clock.KIND_STOP else "［通過］"
	var prefix := stamp + "  " + kind + "  "
	var width := _width() - 10
	var font_size := 13
	# 狭い一覧でも名前より先に時刻と種別を残す。
	while font_size > 10 and font.get_string_size(prefix.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	# スクロールバーで最小幅がさらに狭くなる場合だけ、時刻と種別のすき間を省く。
	if _scroll.visible and font.get_string_size(prefix.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		prefix = stamp + kind + "  "
	draw_string(font, Vector2(6, y + 18), prefix + str(marker.name), HORIZONTAL_ALIGNMENT_LEFT, width, font_size)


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


# 再生中は同じ行でも、押下から解放までに別の帯へ入れ替わる。
func _object_at(point: Vector2) -> String:
	var row := _row_at(point)
	return board.shot.tracks[rows[row]].id if row >= 0 else ""


# 目印の行番号ではなく、右押下時の目印と編集面そのものを照合する。
func _marker_at(point: Vector2) -> Variant:
	var row := _row_at(point)
	if row < 0:
		return null
	var markers: Array = board._markers()
	var index := rows[row]
	return markers[index] if index >= 0 and index < markers.size() else null


func _clear_right_marker() -> void:
	_right_marker = null
	_right_marker_shot = {}


# 右ボタンは解放時にメニューを開く。ドラッグを始めたら元の行に戻っても開かない。
func _list_pointer(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_right_origin = event.position
			if panel_id == "objects":
				_right_object = _object_at(event.position)
				_right_object_shot = board.shot
			elif panel_id == "markers":
				_right_marker = _marker_at(event.position)
				_right_marker_shot = board.shot
			_right_scroll = _scroll.value
			_right_moved = false
		elif _right_origin != Vector2.INF:
			var start := _right_origin
			_right_origin = Vector2.INF
			var object_shot := _right_object_shot
			_right_object_shot = {}
			var marker: Variant = _right_marker
			var marker_shot := _right_marker_shot
			_clear_right_marker()
			if not _right_moved and start.distance_to(event.position) < 4.0:
				# 別の編集面では、同じ帯IDでも元の右押下を使わない。
				if panel_id == "objects" and (not is_same(board.shot, object_shot) or _object_at(start) != _right_object):
					return true
				if panel_id == "markers":
					var current: Variant = _marker_at(start)
					# 履歴や編集面の切替で別の実体に替わっていれば、同じ座標でも取り消す。
					if is_same(board.shot, marker_shot) and is_same(current, marker):
						if current != null or _row_at(start) < 0:
							_marker_context(start)
				else:
					open_context(start)
		return true
	if event is InputEventMouseMotion and _right_origin != Vector2.INF:
		if not event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_right_origin = Vector2.INF
			_right_object_shot = {}
			_clear_right_marker()
			return false
		var delta: Vector2 = event.position - _right_origin
		_right_moved = _right_moved or delta.length() >= 4.0
		if _right_moved:
			var steps := delta.y / LIST_ROW
			_scroll.value = _right_scroll - (roundf(steps) if panel_id == "scenes" else steps)
			_hover = _row_at(event.position)
			queue_redraw()
		return true
	return false


func reveal_scene() -> void:
	if is_visible_in_tree():
		_reveal_row(rows.find(-1))


# 一覧行を押している間だけ、シーン操作キーをタイムラインより先に受け取る。
func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or _scene_origin == Vector2.INF:
		return
	var deleting: bool = event.keycode == KEY_DELETE and not event.is_command_or_control_pressed()
	var shortcut: bool = event.keycode in [KEY_C,KEY_V,KEY_D] and event.is_command_or_control_pressed()
	if not (deleting or shortcut) or event.shift_pressed or event.alt_pressed:
		return
	get_viewport().set_input_as_handled()
	# 鍵の行はマウスを離すまで二度目のDeleteも帯に渡さない。
	if _scene_locked or event.echo:
		return
	var entry := _scene_entry
	var valid := not _scene_drag and is_same(_scene_owner,board.shot)
	_cancel_scene()
	if not valid:
		return
	var nav: RefCounted = board._navigation
	if deleting:
		preload("cutscene_scene_delete.gd").open(board,get_window(),entry)
		return
	var target: Dictionary = nav.document(board.shot) if _scene_root else entry.get("shot",board.shot)
	if event.keycode == KEY_C:
		nav.copy_scene(entry,_scene_root)
		return
	if event.keycode == KEY_V:
		nav.paste_scene(board,target)
		return
	if _scene_root:
		board._navigation.back_to(board,0)
		if not board._navigation.parents.is_empty():
			return
	elif not entry.is_empty() and not is_same(entry.shot,board.shot):
		board._navigation.switch_scene(board,entry)
		if not is_same(entry.shot,board.shot):
			return
	preload("cutscene_scene_heading.gd")._command(2,board,board.shot,{},false)


func _cancel_scene() -> void:
	set_process_input(false)
	_scene_origin = Vector2.INF
	_scene_entry = {}
	_scene_owner = {}
	_scene_drag = false
	_scene_slot = -1
	queue_redraw()


# 名前を押した時点では開かず、ドラッグとクリックを解放時に区別する。
func _scene_pointer(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		_cancel_scene()
		if event.button_index != MOUSE_BUTTON_LEFT or _right_origin != Vector2.INF:
			return false
		_scene_row = _row_at(event.position)
		if _scene_row < 0:
			return false
		var key := rows[_scene_row]
		_scene_entry = _standalone.get(key, {})
		if key == -1:
			_scene_entry = board._navigation.current_scene(board)
		_scene_root = key == -2 and _scene_entry.is_empty()
		_scene_locked = key >= 0 and board.shot.tracks[key].get("locked",false)
		if _scene_entry.is_empty() and not _scene_root and key != -1 and not _scene_locked:
			return false
		set_process_input(true)
		_scene_origin = event.position
		_scene_owner = board.shot
		return true
	if _scene_origin == Vector2.INF:
		return false
	var release: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if not release and not event is InputEventMouseMotion:
		return false
	if not is_same(_scene_owner, board.shot) or (not release and not event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_cancel_scene()
		return true
	_scene_drag = _scene_drag or _scene_origin.distance_to(event.position) >= 4
	_scene_slot = -1
	if _scene_drag and Rect2(0, SCENE_TOP, _width(), size.y - SCENE_TOP).has_point(event.position):
		var entries: Array = board._navigation.document(board.shot).get("editor_scenes", [])
		var source := _scene_row - _scene_first
		if source >= 0 and source < _scene_indices.size() and _scene_indices[source] < entries.size() and is_same(entries[_scene_indices[source]], _scene_entry):
			var y: float = event.position.y + roundi(_scroll.value * LIST_ROW) - SCENE_TOP
			# 下へは次の行に5px入ってから、上へは前の行の末端から5pxで移動。
			var offset := 4 if y < _scene_row * LIST_ROW else LIST_ROW - 5
			_scene_slot = clampi(floori((y + offset) / LIST_ROW), _scene_first, _scene_first + _scene_indices.size())
			if _scene_slot in [_scene_row, _scene_row + 1]:
				_scene_slot = -1
	queue_redraw()
	if release:
		var entry := _scene_entry
		var slot := _scene_slot
		var click := not _scene_drag and _row_at(event.position) == _scene_row
		_cancel_scene()
		if slot >= 0:
			var destination := slot - _scene_first - int(slot > _scene_row)
			board._navigation.reorder_scene(board, entry, destination, _scene_indices)
		elif click and _scene_root:
			board._navigation.back_to(board, 0)
		elif click and not entry.is_empty() and not is_same(entry.shot, board.shot):
			board._navigation.switch_scene(board, entry)
	return true


# 既存の＋のクリック範囲だけに案内を出す。クリック処理は変えない。
func _get_tooltip(at: Vector2) -> String:
	if panel_id == "markers" and board != null and not board.shot.is_empty():
		var plus := Rect2(size.x - 46.0, 0.0, 24.0, HEAD)
		if plus.has_point(at):
			return "現在のフレームをマーク"
	return tooltip_text


# 行の選択、表示、鍵は既存の編集操作を使う。
func _gui_input(event: InputEvent) -> void:
	if (panel_id == "scenes" and _scene_pointer(event)) or _list_pointer(event):
		accept_event()
		return
	if event is InputEventMouseMotion:
		_hover = _row_at(event.position)
		queue_redraw()
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# 上下端でも右押下を取り消し、解放での誤選択と微動での送りの巻き戻しを防ぐ。
		if panel_id in ["scenes", "markers", "objects"]:
			_right_origin = Vector2.INF
			_right_object_shot = {}
		if panel_id == "markers":
			_clear_right_marker()
		_scroll.value += -3 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 3
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if event.position.y < HEAD:
		if event.position.x >= size.x - 22:
			board._panel_layout._set_open.call_deferred(panel_id, false)
		elif panel_id == "scenes" and event.position.x >= size.x - 69:
			if event.position.x < size.x - 47:
				preload("cutscene_scene_dialog.gd").open(board, get_window())
			elif rows.has(-1):
				preload("cutscene_scene_delete.gd").open(board,get_window(),board._navigation.current_scene(board))
		elif panel_id == "scenes" and event.position.x >= 22 and not board.shot.is_empty():
			_open_labels()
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
		board._layer_action(index, 2 if board.shot.tracks[index].kind in FilterObjects.AUDIO_KINDS else 1)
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
		if row >= 0 and _standalone.has(rows[row]):
			var entry: Dictionary = _standalone[rows[row]]
			board._navigation.switch_scene(board, entry)
			if not is_same(board.shot, entry.shot):
				menu.free()
				return
			row = rows.find(-1)
		elif row >= 0 and rows[row] < -1:
			var depth := -2-rows[row]
			board._navigation.back_to(board, depth)
			if board._navigation.parents.size() != depth:
				menu.free()
				return
			row = rows.find(-1)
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
