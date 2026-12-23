# 下見の「マウスとキーを試す」(#2673 段階7b・7d-2)：下見の一番手前に置く透明な受け皿。
# 入の間だけマウス・キー・コントローラーを集めて下見の描画面の input_snapshot に渡し、下の枠の選択・移動や中ドラッグ、
# 表にあるキーでの編集は働かせない。
# 切の間は写しを空（決まった値）にする。切替は保存しない。
extends Control

const ScriptInput := preload("cutscene_script_input.gd")
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "left", MOUSE_BUTTON_RIGHT: "right", MOUSE_BUTTON_MIDDLE: "middle"}
const TEXT_TRY := "マウスとキーを試す"
const TEXT_HELP := "入の間は、下見でマウス・キー・コントローラーをスクリプトに渡します。物の選択や移動、キーでの編集はできません。"

var board: Variant
var toggle := CheckButton.new()
var _mouse := ScriptInput.Collector.new()
var _shot := {}
var _last_time := 0.0
var _right_held := false
var _behind := false  # 窓が後ろに回っている間はコントローラーを読まない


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
	_behind = false
	_mouse = ScriptInput.Collector.new()
	board._canvas.follow_store.clear()
	visible = active
	set_process(active)
	if active:
		# 後から足された枠よりも手前で受ける。
		move_to_front()
		# 欄に残った選択の枠を外す（入れた直後のキーが欄の文字や台本を書き換えないように）。
		var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		if focus != null:
			focus.release_focus()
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
	if not visible:
		return
	if not event is InputEventMouse:
		if is_visible_in_tree():
			_keys_input(event)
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


# 表にあるキーとコントローラーを集めて消費する（Space の再生や矢印の物の移動に抜けないように）。
# Ctrl／Meta／Alt を押しながらの別のキーと、文字の入力欄にいる時の押下は、編集側へ通す。
func _keys_input(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	var pad := motion != null or event is InputEventJoypadButton
	if (not pad and not event is InputEventKey) or (pad and _behind):
		return
	# 押しっぱなしの繰り返し（echo）は数えないが、編集側へは抜けさせない。
	var probe := event
	if event.is_echo():
		probe = event.duplicate() as InputEvent
		(probe as InputEventKey).echo = false
	var changes: Array = ScriptInput.key_change(probe)
	var focus := get_viewport().gui_get_focus_owner()
	var typing := focus is LineEdit or focus is TextEdit
	var ctrl_key := false
	var modified := false
	if event is InputEventKey:
		if changes.is_empty():
			return
		ctrl_key = "ctrl" in changes[0]["names"]
		modified = not ctrl_key and (event.ctrl_pressed or event.meta_pressed or event.alt_pressed)
	if event.is_echo():
		if not (typing or modified or ctrl_key):
			get_viewport().set_input_as_handled()
		return
	# 離した合図は、修飾キーや選択の枠に関係なく処理する。
	for change: Dictionary in changes:
		if not change["down"]:
			_mouse.key_release(change["source"])
		elif not (typing or modified):
			_mouse.key_press(change["source"], change["names"])
	var taken := not (typing or ctrl_key or (modified and event.is_pressed()))
	if motion != null:
		# 入力欄にいる間は、戻した傾きだけを覚える。
		if not typing or absf(motion.axis_value) < ScriptInput.STICK_DEADZONE:
			_mouse.axis(motion.device, motion.axis, motion.axis_value)
		taken = not typing
	elif changes.is_empty():
		return
	if taken:
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_move(event.position)
	elif event is InputEventMouseButton and MOUSE_NAMES.has(event.button_index):
		if event.pressed:
			var focus := get_viewport().gui_get_focus_owner()
			if focus != null:
				focus.release_focus()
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
		NOTIFICATION_WM_MOUSE_EXIT:
			_right_held = false
			_mouse.leave()
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_right_held = false
			_behind = true
			_mouse.leave()
			_mouse.release_keys()
		NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_IN:
			_behind = false
		NOTIFICATION_MOUSE_EXIT:
			# 下見の外へ出たら、位置は残して「中にいない」にする。ドラッグ中は移動の合図が続く。
			var last := _mouse.peek()
			for state: Dictionary in last["buttons"].values():
				if state["down"]:
					return
			# まだ一度も動いていない時は「動いた」ことにしない。
			if last["seen"]:
				_mouse.move(Vector2(last["x"], last["y"]), false)
