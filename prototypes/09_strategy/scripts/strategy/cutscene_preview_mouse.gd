# 下見の「マウスを試す」(#2673 段階7b)：下見の一番手前に置く透明な受け皿。
# 入の間だけマウスを集めて下見の描画面の input_snapshot に渡し、下の枠の選択・移動や中ドラッグは働かせない。
# 切の間は写しを空（決まった値）にする。切替は保存しない。
extends Control

const ScriptInput := preload("cutscene_script_input.gd")
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "left", MOUSE_BUTTON_RIGHT: "right", MOUSE_BUTTON_MIDDLE: "middle"}
const TEXT_TRY := "マウスを試す"
const TEXT_HELP := "入の間は、下見でマウスとクリックをスクリプトに渡します。物の選択や移動はできません。"

var board: Variant
var toggle := CheckButton.new()
var _mouse := ScriptInput.Collector.new()
var _shot := {}
var _last_time := 0.0
var _right_held := false


# 操作列に切替を足す。
func setup(editor: Control, row: Control) -> void:
	board = editor
	name = &"StoryPreviewMouse"
	toggle.name = &"StoryMouseTry"
	toggle.text = TEXT_TRY
	toggle.tooltip_text = TEXT_HELP
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.size_flags_vertical = SIZE_SHRINK_CENTER
	toggle.toggled.connect(_set_active)
	row.add_child(toggle)
	mouse_filter = MOUSE_FILTER_STOP
	# 舞台に置くまでは切替の子にして、操作列だけを作って捨てる所でも一緒に片づくようにする。
	toggle.add_child(self)
	hide()
	set_process(false)


# 下見の舞台に受け皿を置く。
func attach(stage: Control) -> void:
	toggle.remove_child(self)
	stage.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _set_active(active: bool) -> void:
	_right_held = false
	_mouse = ScriptInput.Collector.new()
	board._canvas.follow_store.clear()
	visible = active
	set_process(active)
	if active:
		# 後から足された枠よりも手前で受ける。
		move_to_front()
		_shot = board.shot
		_last_time = board.time
		_push(_mouse.take())
	else:
		_shot = {}
		_push({})


# 一時停止中は、時計以外の値が変わった時と、遅れて追う物が追い付く途中だけ、同じ時刻で下見を描き直す。
func _push(snapshot: Dictionary) -> void:
	var same := _without_clock(snapshot) == _without_clock(board._canvas.input_snapshot)
	board._canvas.input_snapshot = snapshot
	if same and not board._canvas.follow_moving():
		return
	if not board._playing and not board.shot.is_empty():
		board._render_time()


static func _without_clock(snapshot: Dictionary) -> Dictionary:
	var result := snapshot.duplicate()
	result.erase("clock")
	return result


func _process(delta: float) -> void:
	# 別の場面を開いた・編集画面を隠した時は切に戻す。
	if not board.is_visible_in_tree() or not is_same(board.shot, _shot):
		toggle.button_pressed = false
		return
	# 時刻0に戻した時（終わりから再生し直して、すぐ1コマ進んだ時も）は回数とボタンを消す。
	if board.time < _last_time and board.time <= delta + 0.001:
		_mouse.reset()
	_last_time = board.time
	_mouse.tick(delta)
	_push(_mouse.take())


# at は受け皿の中の位置。
func _move(at: Vector2) -> Vector2:
	var global := get_global_transform_with_canvas() * at
	var canvas: Control = board._canvas
	var point: Vector2 = canvas.stage_point(global)
	_mouse.move(point, Rect2(Vector2.ZERO, size).has_point(at) and canvas.stage_inside(global))
	return point


func _button(event: InputEventMouseButton, at: Vector2) -> void:
	var point := _move(at)
	if event.pressed:
		_mouse.press(MOUSE_NAMES[event.button_index], point)
	else:
		_mouse.release(MOUSE_NAMES[event.button_index])


# 右ボタンは、右クリックのメニューとカメラの右ドラッグ（どちらも _input）より先にここで受ける。
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouse:
		return
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed and get_viewport().gui_get_hovered_control() == self:
			_right_held = true
		elif event.pressed or not _right_held:
			return
		else:
			_right_held = false
		_button(event, local)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _right_held:
		_move(local)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_move(event.position)
	elif event is InputEventMouseButton and MOUSE_NAMES.has(event.button_index):
		_button(event, event.position)
	elif event is InputEventMouseButton:
		# ホイールのコマ送り・拡大は今までどおり。
		board._preview_row.lens._surface_input(event, self)
		return
	else:
		return
	accept_event()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_right_held = false
			_mouse.leave()
		NOTIFICATION_MOUSE_EXIT:
			# 下見の外へ出たら、位置は残して「中にいない」にする。ドラッグ中は移動の合図が続く。
			var last := _mouse.peek()
			for state: Dictionary in last["buttons"].values():
				if state["down"]:
					return
			# まだ一度も動いていない時は「動いた」ことにしない。
			if last["seen"]:
				_mouse.move(Vector2(last["x"], last["y"]), false)
