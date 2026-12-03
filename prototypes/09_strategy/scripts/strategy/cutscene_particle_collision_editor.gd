# 粒子トラックの衝突ガイドを、下見と数値の両方で編集する。
# ガイドは編集画面だけに置き、保存するのは境界と反応の設定。
extends RefCounted

const Collision := preload("cutscene_particle_collision.gd")
const FRAME := Vector2(1920, 1080)
const RESPONSES := {"bounce": "跳ね返る", "stop": "止まる", "remove": "消える"}
const SHAPES := {"segment": "線", "rect": "四角"}
const COORDINATES := ["AX", "AY", "BX", "BY"]
const COORDINATE_TITLES := ["始点 X", "始点 Y", "終点 X", "終点 Y"]
const DRAW_HINT := "「線を描く」か「四角を描く」を押し、下見でドラッグします。"
const DRAG_HINT := "下見で始点から終点までドラッグします。Escape で取り消せます。"

var overlay: GuideOverlay
var _emitter := {}
var _changed: Callable
var _pause: Callable
var _selected := 0
var _redraw_index := -1
var _guides := true
var _list: OptionButton
var _notice: Label
var _add_segment: Button
var _add_rect: Button
var _redraw: Button
var _delete: Button
var _cancel: Button
var _details: GridContainer
var _response: OptionButton
var _restitution: SpinBox
var _coordinates: Array[SpinBox] = []


# プレビューにガイド専用の層を一つ置く。実際の演出を描くノードとは分ける。
func mount(stage: Control, changed: Callable, pause: Callable) -> void:
	_changed = changed
	_pause = pause
	overlay = GuideOverlay.new()
	overlay.name = "ParticleCollisionOverlay"
	overlay.finished = _finish_draw
	overlay.canceled = _cancel_draw
	stage.add_child(overlay)


# 共通の設定欄が作り直されるときに古い操作と入力欄を解放する。
func clear_panel() -> void:
	overlay.end_draw()
	_list = null
	_notice = null
	_coordinates.clear()


# 設定を表示しただけでは、古い帯の発生設定に項目を足さない。
func build(panel: VBoxContainer, emitter: Dictionary) -> void:
	if not is_same(_emitter, emitter):
		_emitter = emitter
		_selected = 0
	var title := Label.new()
	title.text = "粒子の衝突ガイド"
	panel.add_child(title)
	var show := CheckButton.new()
	show.name = "ParticleCollisionGuide"
	show.text = "ガイドを表示"
	show.button_pressed = _guides
	show.toggled.connect(_toggle_guides)
	panel.add_child(show)
	_list = OptionButton.new()
	_list.name = "ParticleCollisionList"
	_list.fit_to_longest_item = false
	_list.item_selected.connect(_select)
	panel.add_child(_list)
	var add := HBoxContainer.new()
	panel.add_child(add)
	_add_segment = _button(add, "ParticleCollisionAddSegment", "線を描く", _start_draw.bind("segment"))
	_add_rect = _button(add, "ParticleCollisionAddRect", "四角を描く", _start_draw.bind("rect"))
	var edit := HBoxContainer.new()
	panel.add_child(edit)
	_redraw = _button(edit, "ParticleCollisionRedraw", "描き直す", _start_redraw)
	_delete = _button(edit, "ParticleCollisionDelete", "削除", _remove)
	_cancel = _button(edit, "ParticleCollisionCancel", "作図を取り消す", _cancel_draw)
	_notice = Label.new()
	_notice.name = "ParticleCollisionNotice"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_notice)
	_details = GridContainer.new()
	_details.columns = 2
	panel.add_child(_details)
	_field_title("当たったとき")
	_response = OptionButton.new()
	_response.name = "ParticleCollisionResponse"
	for value: String in RESPONSES:
		_response.add_item(RESPONSES[value])
		_response.set_item_metadata(_response.item_count - 1, value)
	_response.item_selected.connect(_set_response)
	_details.add_child(_response)
	_field_title("跳ね返りの強さ")
	_restitution = _number("ParticleCollisionRestitution", 0.0, 1.0, _set_restitution)
	for i: int in COORDINATES.size():
		_field_title(COORDINATE_TITLES[i])
		var minimum := Collision.MIN_POINT.x if i % 2 == 0 else Collision.MIN_POINT.y
		var maximum := Collision.MAX_POINT.x if i % 2 == 0 else Collision.MAX_POINT.y
		var field := _number("ParticleCollision" + COORDINATES[i], minimum, maximum, _set_coordinate.bind(i))
		field.suffix = "px"
		_coordinates.append(field)
	_refresh_fields()


# 粒子と同じカメラの投影を使い、別の帯や再生中は作図を終える。
func sync_preview(active: bool, stage_view: Transform2D, camera: Transform2D) -> void:
	if not active or not is_instance_valid(_list):
		if overlay.is_drawing():
			_cancel_draw()
		overlay.hide()
		return
	overlay.set_projection(stage_view, camera)
	_show_guides()


# 一覧と選んだガイドの入力値を同期する。
func _refresh_fields() -> void:
	var colliders := _colliders()
	_selected = clampi(_selected, 0, maxi(0, colliders.size() - 1))
	_list.clear()
	for i: int in colliders.size():
		var collider: Dictionary = colliders[i]
		_list.add_item("%d. %s　%s" % [i + 1, SHAPES[collider.shape], RESPONSES[collider.response]])
		_list.set_item_metadata(i, i)
	if colliders.is_empty():
		_list.add_item("衝突ガイドなし")
	_list.disabled = colliders.is_empty()
	_list.select(_selected)
	var current := _current_collider()
	_details.visible = not current.is_empty()
	_redraw.disabled = current.is_empty()
	_delete.disabled = current.is_empty()
	_add_segment.disabled = colliders.size() >= Collision.MAX_COLLIDERS
	_add_rect.disabled = _add_segment.disabled
	if not current.is_empty():
		_response.select(RESPONSES.keys().find(current.response))
		_restitution.set_value_no_signal(float(current.restitution))
		_restitution.editable = current.response == "bounce"
		for i: int in _coordinates.size():
			var point: Array = current.a if i < 2 else current.b
			_coordinates[i].set_value_no_signal(float(point[i % 2]))
	_show_guides()
	_refresh_hint()


# 数値の項目を並べ、小数の座標も変えられるようにする。
func _number(control_name: String, minimum: float, maximum: float, change: Callable) -> SpinBox:
	var field := SpinBox.new()
	field.name = control_name
	field.min_value = minimum
	field.max_value = maximum
	field.step = 0.01
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.value_changed.connect(change)
	_details.add_child(field)
	return field


# 数値欄と一緒に表示する項目名を作る。
func _field_title(text: String) -> void:
	var label := Label.new()
	label.text = text
	_details.add_child(label)


# 衝突ガイドの操作ボタンを一つ作る。
func _button(parent: Control, control_name: String, text: String, action: Callable) -> Button:
	var item := Button.new()
	item.name = control_name
	item.text = text
	item.pressed.connect(action)
	parent.add_child(item)
	return item


# 作図中の案内を切り替える。上限に達した後も描き直せる。
func _refresh_hint() -> void:
	if not is_instance_valid(_notice):
		return
	_cancel.visible = overlay.is_drawing()
	if overlay.is_drawing():
		_notice.text = DRAG_HINT
	elif _colliders().size() >= Collision.MAX_COLLIDERS:
		_notice.text = "衝突ガイドは最大 %d 個です。描き直すか、不要なガイドを削除できます。" % Collision.MAX_COLLIDERS
	else:
		_notice.text = DRAW_HINT


# 保存済みのガイドだけを取得する。
func _colliders() -> Array:
	return _emitter.get("colliders", [])


# 一覧で選ばれたガイドを取得する。
func _current_collider() -> Dictionary:
	var colliders := _colliders()
	return colliders[_selected] if _selected < colliders.size() else {}


# 編集するガイドを切り替え、作図中だったものは確定しない。
func _select(index: int) -> void:
	overlay.end_draw()
	_selected = index
	_refresh_fields()


# ガイドの表示は保存する情報と分ける。
func _toggle_guides(show: bool) -> void:
	_guides = show
	_show_guides()


# 選んだ境界を強調し、作図中の入力は表示設定に関係なく使える。
func _show_guides() -> void:
	overlay.set_guides(_colliders() if _guides else [], _selected)


# 下見を一時停止し、次の左ドラッグだけを作図に使う。
func _start_draw(kind: String, index := -1) -> void:
	_pause.call()
	_redraw_index = index
	overlay.begin_draw(kind)
	_refresh_hint()


# 元の反応を維持したまま、形だけを作図し直す。
func _start_redraw() -> void:
	var collider := _current_collider()
	if not collider.is_empty():
		_start_draw(collider.shape, _selected)


# 保存内容に手を加えず、作図だけを取り消す。
func _cancel_draw() -> void:
	overlay.end_draw()
	_refresh_hint()


# ドラッグの終点で形を確定する。面積や長さがなければもう一度描ける。
func _finish_draw(kind: String, start: Vector2, end: Vector2) -> void:
	var a := _bounded_point(start)
	var b := _bounded_point(end)
	var colliders := _colliders()
	var candidate := {"shape": kind, "a": [a.x, a.y], "b": [b.x, b.y],
		"response": "bounce", "restitution": 0.75}
	if _redraw_index >= 0:
		var previous: Dictionary = colliders[_redraw_index]
		candidate.response = previous.response
		candidate.restitution = previous.restitution
	if not Collision.valid([candidate]):
		_notice.text = "線には別々の端点、四角には横幅と高さを指定してください。"
		return
	if _redraw_index < 0:
		if colliders.size() >= Collision.MAX_COLLIDERS:
			_cancel_draw()
			return
		colliders.append(candidate)
		_selected = colliders.size() - 1
		_emitter.colliders = colliders
	else:
		colliders[_redraw_index] = candidate
		_selected = _redraw_index
	overlay.end_draw()
	_refresh_fields()
	_changed.call()


# 最後のガイドを削除したら、設定を省略できる元の形に戻す。
func _remove() -> void:
	var colliders := _colliders()
	if _selected >= colliders.size():
		return
	overlay.end_draw()
	colliders.remove_at(_selected)
	if colliders.is_empty():
		_emitter.erase("colliders")
	_refresh_fields()
	_changed.call()


# このガイドが粒にどう作用するかを保存する。
func _set_response(index: int) -> void:
	_current_collider().response = String(_response.get_item_metadata(index))
	_refresh_fields()
	_changed.call()


# 跳ね返りの強さを編集する。ほかの反応でも設定値は残す。
func _set_restitution(value: float) -> void:
	_current_collider().restitution = value
	_changed.call()


# 無効な端点の組み合わせは確定せず、元の値を表示する。
func _set_coordinate(value: float, index: int) -> void:
	var current := _current_collider()
	var a := Vector2(float(current.a[0]), float(current.a[1]))
	var b := Vector2(float(current.b[0]), float(current.b[1]))
	match index:
		0: a.x = value
		1: a.y = value
		2: b.x = value
		3: b.y = value
	var candidate := current.duplicate()
	candidate.a = [a.x, a.y]
	candidate.b = [b.x, b.y]
	if not Collision.valid([candidate]):
		_refresh_fields()
		_notice.text = "長さや面積がなくなる座標は設定できません。"
		return
	current.merge(candidate, true)
	_refresh_hint()
	_changed.call()


# マウス入力も数値欄と同じ座標の範囲と精度を使う。
func _bounded_point(point: Vector2) -> Vector2:
	return point.clamp(Collision.MIN_POINT, Collision.MAX_POINT).snapped(Vector2.ONE * 0.01)


class GuideOverlay extends Control:
	const INK := Color("#84dac8")
	const HIGHLIGHT := Color("#f7d57c")
	var finished: Callable
	var canceled: Callable
	var _ink_layer: Painter
	var _world := Transform2D.IDENTITY
	var _shape := ""
	var _held := false
	var _a := Vector2.ZERO
	var _b := Vector2.ZERO
	var _guides: Array = []
	var _selected := 0

	class Painter extends Node2D:
		var paint: Callable

		# 親の下見領域に切り取られたガイドを描く。
		func _draw() -> void:
			paint.call()

	# 余白にガイドを描かず、作図を始めるまで入力を受け取らない。
	func _ready() -> void:
		_ink_layer = Painter.new()
		_ink_layer.paint = _draw_guides
		add_child(_ink_layer)
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide()

	# カメラと表示倍率を重ね、下見の余白を除いた位置に合わせる。
	func set_projection(stage_view: Transform2D, camera: Transform2D) -> void:
		position = stage_view.origin
		size = FRAME * stage_view.x.x
		_world = Transform2D(stage_view.x, stage_view.y, Vector2.ZERO) * camera

	# ガイドの選択と作図中の線を更新する。
	func set_guides(guides: Array, selected: int) -> void:
		_guides = guides
		_selected = selected
		_sync_visibility()

	# 作図中だけ、左ドラッグを受け取れるようにする。
	func begin_draw(kind: String) -> void:
		_shape = kind
		_held = false
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = CURSOR_CROSS
		_sync_visibility()

	# 一覧のガイドだけを表示し、下見の入力を通す。
	func end_draw() -> void:
		_shape = ""
		_held = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = CURSOR_ARROW
		_sync_visibility()

	# 設定欄と再生の切り替えに使う。
	func is_drawing() -> bool:
		return not _shape.is_empty()

	# 画面の拡大率がまだ決まっていないときは描かない。
	func _sync_visibility() -> void:
		visible = _world.x.x > 0.0 and (is_drawing() or not _guides.is_empty())
		_ink_layer.queue_redraw()

	# 左ボタンを押した地点から離した地点までを演出座標へ戻す。
	func _gui_input(event: InputEvent) -> void:
		if not is_drawing() or _world.x.x <= 0.0:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_held = true
				_a = _world.affine_inverse() * event.position
				_b = _a
			elif _held:
				_held = false
				_b = _world.affine_inverse() * event.position
				finished.call(_shape, _a, _b)
			_ink_layer.queue_redraw()
			accept_event()
		elif event is InputEventMouseMotion and _held:
			_b = _world.affine_inverse() * event.position
			_ink_layer.queue_redraw()
			accept_event()

	# ドラッグ前やドラッグの途中でも Escape で取り消せる。
	func _unhandled_key_input(event: InputEvent) -> void:
		if is_drawing() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			canceled.call()
			get_viewport().set_input_as_handled()

	# 複数のガイドを描き、今選んでいるものと作図中のものを強調する。
	func _draw_guides() -> void:
		for i: int in _guides.size():
			var collider: Dictionary = _guides[i]
			var a: Array = collider.a
			var b: Array = collider.b
			_draw_shape(collider.shape, Vector2(a[0], a[1]), Vector2(b[0], b[1]),
				HIGHLIGHT if i == _selected else INK, i == _selected)
		if _held:
			_draw_shape(_shape, _a, _b, HIGHLIGHT, true)

	# 四角はどちら側から描き始めても同じ境界を表示する。
	func _draw_shape(kind: String, start: Vector2, end: Vector2, color: Color, endpoints: bool) -> void:
		var a := _world * start
		var b := _world * end
		if kind == "rect":
			_ink_layer.draw_rect(Rect2(a.min(b), (b - a).abs()), color, false, 2.0)
		else:
			_ink_layer.draw_line(a, b, color, 2.0, true)
		if endpoints:
			_ink_layer.draw_circle(a, 3.0, color)
			_ink_layer.draw_circle(b, 3.0, color)
