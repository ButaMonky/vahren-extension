# 高さモードの選択道具を操作し、各道具の結果を共通の設定で合成する。
# 矩形の端はマスの境界、ドラッグの開始・終了マスは両方とも選択に含む。
extends RefCounted

const SelectionProjection := preload("selection_projection.gd")
const Shape := preload("selection_shape.gd")
const Similarity := preload("selection_similarity.gd")
const CRITERIA := ["height", "terrain", "both"]
const DRAG_PIXELS := 8.0
const DIRECTIONS := [Vector2i(-1,-1), Vector2i(0,-1), Vector2i(1,-1), Vector2i(1,0),
	Vector2i(1,1), Vector2i(0,1), Vector2i(-1,1), Vector2i(-1,0)]
const MODES := ["replace","add","subtract","intersect"]
const TITLES := ["置き換え","加算","減算","交差"]
var mode := "replace"
var criterion := "height"
var range_config:Dictionary={"near":true}
var range_hint:EditorSelectionMask
var _range_editor
var _range_box:WeakRef
var _range_tool:=""
var _range_queued:=false
var threshold := 4
var diagonal := false
var freehand := preload("free_selection.gd").new()
var _threshold_field: SpinBox
var _initial_threshold := 4
var _initial_screen_x := 0.0
var antialias := true
var feathered := false
var feather_radius := 3.0
var rounded := false
var corner_radius := 3.0
var rect := Rect2i()
var preview_mask
var _source
var _applied
var _committed_rect := Rect2i()
var _combined := "replace"
var _shape := "rect"
var _gesture := ""
var _anchor := Vector2i.ZERO
var _last := Vector2i.ZERO
var _start_rect := Rect2i()
var _side := Vector2i.ZERO
var _shift_first := false
var _ctrl_first := false
var _delta := Vector2i.ZERO
var _fields: Array[SpinBox] = []


# 設定は道具を再選択しても引き継ぎ、位置と大きさはその時の下見を表示する。
func build_options(ed, wb, box: VBoxContainer, id: String) -> void:
	box.add_child(ed.make_label("モード"))
	var row := HBoxContainer.new()
	box.add_child(row)
	var group := ButtonGroup.new()
	for i in MODES.size():
		var choice := Button.new()
		choice.text = TITLES[i]
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = mode == MODES[i]
		choice.pressed.connect(_set_mode.bind(MODES[i]))
		row.add_child(choice)
	if ed.mode == "height":
		_check(box, "アンチエイリアス", antialias, "antialias")
		_check(box, "境界をぼかす", feathered, "feathered")
		var blur: SpinBox = wb._number(feather_radius, 0, 255, "マス")
		blur.step = 0.1
		blur.value = feather_radius
		blur.name = "SelectionFeatherRadius"
		blur.value_changed.connect(_set_setting.bind("feather_radius"))
		wb._row(box, "ぼかす半径", blur)
	_fields.clear()
	if id in ["fuzzy","by_color"]:
		build_range_options(ed,wb,box,id)
		return
	if id == "free": return
	if id == "rect":
		_check(box, "角を丸める", rounded, "rounded")
		var radius: SpinBox = wb._number(corner_radius, 0, 255, "マス")
		radius.name = "SelectionCornerRadius"
		radius.value_changed.connect(_set_setting.bind("corner_radius"))
		wb._row(box, "角の半径", radius)
	var limits: Array = [ed.map.width-1, ed.map.height-1, ed.map.width, ed.map.height]
	for i in 4:
		var field: SpinBox = wb._number(0, 0 if i < 2 else 1, limits[i], "マス")
		field.allow_lesser = i < 2
		field.allow_greater = true
		field.name = ["SelectionX","SelectionY","SelectionWidth","SelectionHeight"][i]
		field.value_changed.connect(_number_edit.bind(i, ed))
		field.get_line_edit().text_submitted.connect(_number_enter.bind(field, ed))
		field.get_line_edit().gui_input.connect(_field_key.bind(ed))
		_fields.append(field)
		wb._row(box, ["位置 X","位置 Y","幅","高さ"][i], field)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	actions.add_child(ed._button("確定", _commit.bind(ed)))
	actions.add_child(ed._button("取り消す", _cancel.bind(ed)))
	_sync_fields()


# 両方の道具で比較条件・しきい値を共有する。離れた地形も選ぶ色域には連結の設定を出さない。
func build_range_options(ed,wb,box:VBoxContainer,id:String) -> void:
	_range_editor=ed
	_range_box=weakref(box)
	_range_tool=id
	preload("selection_range_options.gd").build(ed,wb,box,range_config,queue_range,choose_range)
	_similarity_options(wb,box,id)
	queue_range()

func _range_visible() -> bool:
	var box=_range_box.get_ref() if _range_box else null
	return is_instance_valid(box) and box.is_visible_in_tree()

func range_result(ed,cell:Vector2i,connected:bool) -> EditorSelectionMask:
	return preload("selection_range.gd").select(ed.map,cell,criterion,threshold,connected,diagonal,antialias and ed.mode=="height",range_config,ed.data.terrains)

func queue_range() -> void:
	if _range_queued:return
	_range_queued=true
	refresh_range.call_deferred()

func refresh_range() -> void:
	_range_queued=false
	if not _range_visible() or _range_editor.map==null: return
	var cell:=_anchor
	if not _range_editor.map.in_bounds(cell): cell=Vector2i.ZERO
	var raw:=range_result(_range_editor,cell,_range_tool=="fuzzy")
	if _range_editor.mode=="height" and feathered and feather_radius>0: raw.feather(feather_radius)
	if _range_editor.mode=="terrain": raw=raw.binary_view().copy()
	for i in raw.values.size(): raw.values[i]*=.35
	range_hint=raw
	_range_editor._overlay.queue_redraw()

func choose_range() -> void:
	apply_range(_range_editor,_anchor,_range_tool=="fuzzy")

func apply_range(ed,cell:Vector2i,connected:bool) -> void:
	_anchor=cell
	var event:=InputEventMouseButton.new()
	event.shift_pressed=Input.is_key_pressed(KEY_SHIFT)
	event.ctrl_pressed=Input.is_key_pressed(KEY_CTRL)
	start_tool(ed,event)
	_shape="fuzzy" if connected else "by_color"
	finish_tool(ed,range_result(ed,cell,connected))
	range_hint=null

func display_mask(ed) -> EditorSelectionMask:
	if preview_mask!=null and _enabled(ed):return preview_mask
	if range_hint!=null and _range_visible():return range_hint
	return ed.edit_selection()

func _similarity_options(wb, box: VBoxContainer, id: String) -> void:
	var choice: OptionButton = wb._choice(["高さ","地形","両方"])
	choice.name = "SelectionCriterion"
	choice.select(CRITERIA.find(criterion))
	choice.item_selected.connect(_choose_criterion)
	wb._row(box, "何で比べるか", choice)
	_threshold_field = wb._number(threshold, 0, 255)
	_threshold_field.name = "SelectionThreshold"
	_threshold_field.value_changed.connect(_set_setting.bind("threshold"))
	wb._row(box, "しきい値", _threshold_field)
	if id == "fuzzy":
		_check(box, "斜めもつながりとみなす", diagonal, "diagonal")
	var layers := CheckBox.new()
	layers.text = "全部の層を見る"
	layers.disabled = true
	layers.tooltip_text = "複数のレイヤーが使えるようになると選べます。"
	box.add_child(layers)


# 画面の並びに対応する比較対象を選ぶ。
func _choose_criterion(index: int) -> void:
	criterion = CRITERIA[index]
	refresh_range()


# 道具名に合う操作を下の帯で案内する。
func hint(ed) -> String:
	match ed._height_ui.selected_id:
		"free": return "ドラッグで手描き、クリックで頂点。最初の点・ダブルクリック・Enterで閉じる。Backspaceで最後の点を消す。"
		"fuzzy", "by_color": return "地図をクリックして似たマスを選択。右へドラッグでしきい値を大きく、左へドラッグで小さく。"
		_: return "ドラッグで選択。取っ手と数字で調整、Enterで確定、Escで取り消し。"


# 選択範囲を合成する方法を記憶する。
func _set_mode(value: String) -> void:
	mode = value


# チェックの現在値を表示し、道具の設定に結び付ける。
func _check(box: Control, title: String, value: bool, property: String) -> void:
	var check := CheckBox.new()
	check.text = title
	check.button_pressed = value
	check.toggled.connect(_set_setting.bind(property))
	box.add_child(check)


# 境界の設定は次に作る形から使う。
func _set_setting(value, property: String) -> void:
	set(property, value)
	refresh_range()


# 表示中の新しい選択の道具だけが地図のクリックを扱う。
func _enabled(ed) -> bool:
	return ed.mode in ["height","terrain"] and ed._height_ui.gimp_selection_active


# マスを含む長方形。選択後に押したShiftは縦横をそろえ、Ctrlは開始点を中心にする。
func _drag_rect(cell: Vector2i, square: bool, centered: bool) -> Rect2i:
	var delta := cell - _anchor
	if square:
		var length := maxi(absi(delta.x), absi(delta.y))
		delta = Vector2i(-length if delta.x < 0 else length, -length if delta.y < 0 else length)
	var end := _anchor + delta
	var start := _anchor - delta if centered else _anchor
	return Rect2i(start.min(end), (end-start).abs() + Vector2i.ONE)


# 取っ手をつかんだ時点からの移動量で端を動かす。反対側の端はそのままにする。
func _resize(delta: Vector2i) -> Rect2i:
	var lo := _start_rect.position
	var hi := _start_rect.end
	for axis in 2:
		if _side[axis] < 0: lo[axis] = mini(hi[axis]-1, lo[axis]+delta[axis])
		elif _side[axis] > 0: hi[axis] = maxi(lo[axis]+1, hi[axis]+delta[axis])
	return Rect2i(lo, hi-lo)


# 選択の四隅と四辺の中点を地図と同じ投影・高さの座標に置く。
func handle_positions(ed) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for dir: Vector2i in DIRECTIONS:
		var p := Vector2(rect.position) + (Vector2(dir)+Vector2.ONE) * 0.5 * Vector2(rect.size)
		result.append(ed._g(p.x,p.y))
	return result


# 固定の画面ピクセル幅で最寄りの取っ手を判定する。
func _hit_handle(ed, point: Vector2) -> int:
	if not rect.has_area(): return -1
	var trans: Transform2D = ed.get_canvas_transform()
	var closest := 8.0
	var found := -1
	var surface = ed.split_view.pane(ed.split_view.active) if ed.split_view.enabled else ed
	if ed.split_view.enabled: trans = Transform2D(0,surface.global_position)
	var points := handle_positions(surface)
	for i in points.size():
		var distance := point.distance_to(trans * points[i])
		if distance < closest:
			closest = distance
			found = i
	return found


# 新規の選択ではドラッグ開始時のマスクと修飾キーを保存する。
func _begin(ed, event: InputEventMouseButton, cell: Vector2i) -> void:
	_external_change(ed)
	var hit := -1
	if ed._height_ui.selected_id in ["rect","ellipse"] and not (event.alt_pressed or event.shift_pressed or event.ctrl_pressed):
		hit = _hit_handle(ed, event.position)
	if preview_mask != null and hit < 0: _commit(ed)
	_anchor = cell
	_last = cell
	_start_rect = rect
	_shift_first = event.shift_pressed
	_ctrl_first = event.ctrl_pressed
	ed.paint_input._start_selection(event)
	if event.alt_pressed or (hit<0 and ed._height_ui.selected_id in ["rect","ellipse"] and mode=="replace" and not event.shift_pressed and not event.ctrl_pressed and rect.has_point(cell) and ed.selection_mask.active and ed.selection_weight(cell)>0):
		if not ed.selection_mask.active: return
		_gesture = "move"
		_delta = Vector2i.ZERO
		if not rect.has_area():
			rect = ed.selection_mask.bounds()
			_committed_rect = rect
			_source = ed.selection_mask.copy()
			_source.clear()
			_applied = ed.selection_mask
			_shape = ed._height_ui.selected_id
			_combined = "replace"
		_start_rect = rect
		return
	if hit >= 0:
		_gesture = "resize"
		_side = DIRECTIONS[hit]
		return
	start_tool(ed,event)
	if _shape in ["fuzzy","by_color"]:
		_gesture = "similarity"
		_initial_screen_x = event.position.x
		_initial_threshold = threshold
		_preview_similarity(ed)
		return
	_gesture = "new"
	rect = Rect2i(cell,Vector2i.ONE)
	_preview(ed)


# 最初のクリック時点で元の選択と合成方法を固定し、ドラッグ中に何度も加減算しない。
func start_tool(ed, event: InputEventMouseButton) -> void:
	_source = ed.selection_mask.copy()
	_applied = ed.selection_mask
	_shape = ed._height_ui.selected_id
	_combined = mode
	if event.shift_pressed and event.ctrl_pressed: _combined = "intersect"
	elif event.shift_pressed: _combined = "add"
	elif event.ctrl_pressed: _combined = "subtract"


# 道具固有の形を確定する時も、共通のぼかし・合成・履歴を使う。
func finish_tool(ed, raw_mask) -> void:
	_combine_preview(ed, raw_mask)
	_commit(ed)


# 最初に押したマスを基準に、今の高さ差・地形の指定で選び直す。
func _preview_similarity(ed) -> void:
	range_hint=null
	var raw := range_result(ed,_anchor,_shape=="fuzzy")
	_combine_preview(ed, raw)


# 倍率にかかわらず、画面の横方向8ピクセルごとにしきい値を一つ変える。
func _drag_threshold(ed, screen_x: float) -> void:
	var value := clampi(_initial_threshold + int((screen_x-_initial_screen_x)/DRAG_PIXELS), 0, 255)
	if value == threshold: return
	threshold = value
	if is_instance_valid(_threshold_field): _threshold_field.set_value_no_signal(value)
	_preview_similarity(ed)


# 新規選択は離した時に一件だけ記録する。既存選択の大きさはEnterまで下見にする。
func button(ed, event: InputEventMouseButton, cell: Vector2i) -> bool:
	if not _enabled(ed) or event.button_index != MOUSE_BUTTON_LEFT: return false
	if ed.paint_input.space or ed.paint_input.panning: return false
	_external_change(ed)
	if ed._height_ui.selected_id == "free" and _gesture != "move":
		if event.alt_pressed and event.pressed:
			freehand.reset()
		else:
			return freehand.button(ed,event,cell)
	if ed._height_ui.selected_id in ["rect","ellipse","free"]:
		cell = SelectionProjection.cell_at(ed,event.position,cell)
	elif event.pressed and not ed.map.in_bounds(cell):
		return true
	if event.pressed:
		_begin(ed, event, cell)
	elif not _gesture.is_empty():
		if _gesture == "similarity": _drag_threshold(ed,event.position.x)
		else: _update(ed, cell, event.shift_pressed, event.ctrl_pressed)
		var operation := _gesture
		_gesture = ""
		ed.paint_input.selecting = false
		if operation in ["new","move","similarity"]: _commit(ed)
	return true


# マウスの移動と、同じ場所での修飾キーの押し直しを共通の処理へ渡す。
func motion(ed, event: InputEventMouseMotion, cell: Vector2i) -> bool:
	if not _enabled(ed): return false
	if ed._height_ui.selected_id == "free" and _gesture != "move":
		return freehand.motion(ed,event,cell)
	if _gesture.is_empty(): return false
	if _gesture == "similarity": _drag_threshold(ed,event.position.x)
	else: _update(ed, SelectionProjection.cell_at(ed,event.position,cell), event.shift_pressed, event.ctrl_pressed)
	return true


# 楕円の中心や半径、取っ手の位置には地図外の部分も含む。マスクを作る段階で切り取る。
func _update(ed, cell: Vector2i, shift: bool, ctrl: bool) -> void:
	_last = cell
	var next := rect
	match _gesture:
		"move":
			var delta := cell-_anchor
			if delta != _delta:
				_delta = delta
				rect = Rect2i(_start_rect.position+delta, _start_rect.size)
				preview_mask = Shape.shifted(ed.selection_mask, delta)
				_sync_fields()
				ed._overlay.queue_redraw()
			return
		"resize": next = _resize(cell-_anchor)
		"new":
			var square: bool = (shift or ed.paint_input.holding_shift) and not _shift_first
			var centered: bool = (ctrl or ed.paint_input.holding_ctrl) and not _ctrl_first
			ed.paint_input.selection_modifiers.constrain = square
			ed.paint_input.selection_modifiers.center = centered
			next = _drag_rect(cell,square,centered)
	if next != rect:
		rect = next
		_preview(ed)


# 形・縁を決め、操作開始時のマスクとの合成を毎回同じ土台から計算する。
func _preview(ed) -> void:
	var dimensions := Vector2i(ed.map.width, ed.map.height)
	var next = Shape.raster(dimensions, rect, _shape == "ellipse", corner_radius if rounded and _shape == "rect" else 0.0, antialias and ed.mode=="height")
	_combine_preview(ed,next)


# 道具で得た選択率に境界のぼかしを掛け、開始時点のマスクと合成する。
func _combine_preview(ed, next) -> void:
	if ed.mode == "height" and feathered and feather_radius > 0: next.feather(feather_radius)
	if ed.mode=="terrain": next=next.binary_view().copy()
	if _combined == "replace":
		preview_mask = next
	else:
		preview_mask = _source.copy()
		preview_mask.combine(next, _combined)
	_sync_fields()
	ed._overlay.queue_redraw()


# 数値の欄を変えても既存選択と同じ取っ手・同じ確定処理を使う。
func _number_edit(value: float, index: int, ed) -> void:
	_external_change(ed)
	if not rect.has_area():
		rect = Rect2i(0,0,1,1)
		_source = ed.selection_mask.copy()
		_applied = ed.selection_mask
		_shape = ed._height_ui.selected_id
		_combined = mode
	if index < 2:
		rect.position[index] = int(value)
	else:
		rect.size[index-2] = maxi(1,int(value))
	_preview(ed)


# 数字を入力してEnterを押した時は、文字列を数値に反映してから確定する。
func _number_enter(_text: String, field: SpinBox, ed) -> void:
	field.apply()
	_commit(ed)
	field.get_line_edit().release_focus()


# 数字欄のEscでも地図上と同じように下見を取り消す。
func _field_key(event: InputEvent, ed) -> void:
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
		_cancel(ed)
		ed.get_viewport().gui_release_focus()
		ed.get_viewport().set_input_as_handled()


# 位置・サイズの表示を合わせるときは、数値変更の通知を再帰させない。
func _sync_fields() -> void:
	var values := [rect.position.x, rect.position.y, maxi(1,rect.size.x), maxi(1,rect.size.y)]
	for i in _fields.size():
		if is_instance_valid(_fields[i]): _fields[i].set_value_no_signal(values[i])


# 入力の途中でも修飾を反映する。Enter・Escは未確定の選択だけに働く。
func key(ed, event: InputEventKey) -> bool:
	if not _enabled(ed): return false
	if ed._height_ui.selected_id == "free" and _gesture != "move":
		return freehand.key(ed,event)
	if _gesture in ["new","resize"] and event.keycode in [KEY_SHIFT,KEY_CTRL]:
		_update(ed, _last, event.shift_pressed, event.ctrl_pressed)
		return false
	if not event.pressed or (preview_mask == null and _gesture.is_empty()): return false
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER: _commit(ed)
		KEY_ESCAPE: _cancel(ed)
		_: return false
	return true


# 選択の下見を確定する。外部の編集・Undoはマスク自体を取り替える。
func _commit(ed) -> void:
	_external_change(ed)
	if preview_mask == null: return
	ed.apply_selection(preview_mask, ed._height_ui.Catalog.NAMES[_shape])
	if _delta != Vector2i.ZERO:
		if _source != null:
			_source = Shape.shifted(_source, _delta)
		else:
			_source = ed.selection_mask.copy()
			_source.clear()
		_delta = Vector2i.ZERO
	_applied = ed.selection_mask
	_committed_rect = rect
	preview_mask = null
	_gesture = ""
	ed.paint_input.selecting = false
	ed._overlay.queue_redraw()


# 元の選択を地図に書き戻さず、確定前の下見だけを破棄する。
func _cancel(ed) -> void:
	if _gesture == "similarity":
		threshold = _initial_threshold
		if is_instance_valid(_threshold_field): _threshold_field.set_value_no_signal(threshold)
	if _gesture in ["new","similarity"]:
		reset(ed)
		return
	_gesture = ""
	preview_mask = null
	rect = _committed_rect
	_delta = Vector2i.ZERO
	ed.paint_input.selecting = false
	_sync_fields()
	ed._overlay.queue_redraw()


# 地図・モードが変わる時は、前の地図に属する取っ手や下見を捨てる。
func reset(ed) -> void:
	range_hint=null
	freehand.reset()
	rect = Rect2i()
	_committed_rect = rect
	_source = null
	_applied = null
	preview_mask = null
	_gesture = ""
	_delta = Vector2i.ZERO
	ed.paint_input.selecting = false
	_sync_fields()
	if ed._overlay != null: ed._overlay.queue_redraw()


# 他の道具やUndoが選択を変えた後に、古い形の取っ手を表示しない。
func _external_change(ed) -> void:
	if _applied != null and _applied != ed.selection_mask: reset(ed)


# マップが拡大・縮小されても、各取っ手は同じピクセル幅で描く。
func draw_handles(node: Node2D, ed, surface = null) -> void:
	if not _enabled(ed) or not ed.selection_tool().selection_visible: return
	_external_change(ed)
	if surface == null: surface = ed
	if ed._height_ui.selected_id == "free":
		freehand.draw(node,surface)
		return
	if ed._height_ui.selected_id not in ["rect","ellipse"] or not rect.has_area(): return
	var width: float = 7.0 / surface.camera.zoom.x
	var side := Vector2.ONE * width
	for p in handle_positions(surface):
		var box := Rect2(p-side*0.5,side)
		node.draw_rect(box, Color.WHITE)
		node.draw_rect(box, Color.BLACK, false, 1.0 / surface.camera.zoom.x)
