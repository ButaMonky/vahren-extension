# #1563 オブジェクト設定の数値スライダーの操作を AviUtl2 に合わせたことを、実際の入力で確かめる。
# ホイールだけはスクロール、Ctrl＋ホイールで値、押しただけでは飛ばない、Alt＋クリックで位置へ、
# ドラッグは押した所からの差、Shift で細かく、＋/－と ←/→ は最小単位。
extends "res://tests/editor_issue_1640_object_inspector.gd"

const TrackBar := preload("res://scripts/strategy/cutscene_track_bar.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	await _inspector_wheel()
	await _single_bar()
	print("スライダー操作 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 本物のオブジェクト設定で、ホイールだけなら一覧がスクロールし、値は変わらない。
func _inspector_wheel() -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board._panel_layout._set_open("objects", true)
	await _settle()
	# 実機と同じ幅 316px にし、高さは一覧がはみ出す 260px に縮める。
	var panel: Control = board._inspector
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	var rows := board.find_child("StoryArea1", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	rows.split_offset += int(panel.size.y) - 260
	await _settle()
	await _settle()
	var rail: ScrollBar = board._inspector.rail
	print("一覧 %s / 表示 %s / 欄 %s" % [rail.max_value, rail.page, panel.size])
	var slider: SpinBox = board._property_rows.x.input
	var bar: Control = slider.bar
	_check(rail.max_value > rail.page, "試験の前提：設定の一覧がスクロールできる")
	var before := slider.value
	var history: int = board.get_edit_history().labels.size()
	var at := bar.get_global_rect().get_center()
	_wheel(at, MOUSE_BUTTON_WHEEL_DOWN)
	await _settle()
	_check(slider.value == before, "ホイールだけでは値が変わらない")
	_check(rail.value > 0, "ホイールだけなら設定の一覧がスクロールする")
	_check(board.get_edit_history().labels.size() == history, "ホイールだけでは履歴が増えない")
	rail.value = 0
	await _settle()
	at = bar.get_global_rect().get_center()
	_wheel(at, MOUSE_BUTTON_WHEEL_UP, true)
	await _settle()
	# 値が変わると行は作り直されるので、もう一度探す。
	slider = board._property_rows.x.input
	bar = slider.bar
	_check(is_equal_approx(slider.value, before + 1.0) and rail.value == 0, "Ctrl＋ホイールで値が変わり、スクロールしない")
	# X は表示範囲 3840 を幅 160px で割ると 24/px になり、上限 10/px で止まる。
	var start_value := slider.value
	var per_pixel := minf((slider.max_value - slider.min_value) / bar.size.x, TrackBar.DRAG_PER_PIXEL_MAX)
	var start := bar.get_global_rect().position + Vector2(20, bar.size.y * 0.5)
	_press(start, true)
	_check(slider.value == start_value, "本物の行でも押しただけでは値が飛ばない")
	_move(start + Vector2(30, 0))
	_press(start + Vector2(30, 0), false)
	await _settle()
	slider = board._property_rows.x.input
	var moved := snappedf(30 * per_pixel, slider.drag_quantum(per_pixel))
	_check(is_equal_approx(slider.value, start_value + moved), "本物の行で 30px のドラッグは %.1f 増える（%.2f/px）" % [moved, per_pixel])
	board.free()
	await _settle()


# 一つの数値欄で、押す・ドラッグ・修飾キー・ボタン・キーを順に確かめる。
func _single_bar() -> void:
	var holder := Control.new()
	root.add_child(holder)
	var field := TrackBar.new()
	field.inspector_row = true
	field.min_value = 0
	field.max_value = 100
	field.step = 0.01
	field.value = 40
	holder.add_child(field)
	field.position = Vector2(400, 200)
	field.size = Vector2(182, 22)
	await _settle()
	var bar: Control = field.bar
	var rect := bar.get_global_rect()
	var width := bar.size.x
	var per_pixel := 100.0 / width
	print("棒の幅 %.0f px、1px で %.3f" % [width, per_pixel])

	# 文字のない所を押して離すだけ。
	var blank := rect.position + Vector2(4, rect.size.y * 0.5)
	_press(blank, true)
	_check(field.value == 40.0, "押しただけでは押した位置の値へ飛ばない")
	_press(blank, false)
	_check(field.value == 40.0 and not field.editing, "離しても値は変わらず、直接入力にもならない")

	# 押した所からの差。
	var quantum: float = field.drag_quantum(per_pixel)
	var expected := 40.0 + snappedf(40 * per_pixel, quantum)
	_drag(blank, 40)
	_check(is_equal_approx(field.value, expected), "40px のドラッグで範囲÷幅×40 だけ増える（%.2f → %.2f）" % [40.0, field.value])
	_check(absf(field.value - 40.0 - 40 * per_pixel) <= quantum, "増えた量は 40×範囲÷幅 との差が刻み以内")

	# Shift で 10 倍細かく。
	field.value = 40
	var fine_pixel := per_pixel * TrackBar.FINE_DRAG_RATIO
	expected = 40.0 + snappedf(40 * fine_pixel, field.drag_quantum(fine_pixel))
	_drag(blank, 40, false, true)
	_check(is_equal_approx(field.value, expected) and field.value < 40.0 + 40 * per_pixel * 0.5, "Shift＋ドラッグは細かく動く（40px で %.2f）" % (field.value - 40.0))

	# 左へ戻すと減る。最小値より下には行かない。
	field.value = 40
	_drag(rect.position + Vector2(width - 4, rect.size.y * 0.5), -400)
	_check(field.value == 0.0, "左へ大きく動かすと最小値で止まる")

	# Alt＋クリックで押した位置の値へ。
	field.value = 40
	var quarter := rect.position + Vector2((width - 1) * 0.75, rect.size.y * 0.5)
	_press(quarter, true, false, true)
	_check(absf(field.value - 75.0) < 0.6, "Alt＋クリックで押した位置の値へ移動（%.2f）" % field.value)
	_move(rect.position + Vector2((width - 1) * 0.25, rect.size.y * 0.5), false, true)
	_check(absf(field.value - 25.0) < 0.6, "Alt で押したままのドラッグは位置に追従（%.2f）" % field.value)
	_press(rect.position + Vector2((width - 1) * 0.25, rect.size.y * 0.5), false)

	# 文字の上を押して離すと直接入力（従来どおり）。
	var number: Rect2 = field._number_bounds()
	await _tap(rect.position + number.get_center())
	_check(field.editing and field.get_line_edit().has_focus(), "数字を押して離すと直接入力")
	field.get_line_edit().release_focus()
	await _settle()

	# Ctrl＋ホイールと Ctrl＋Shift＋ホイール。
	field.value = 40
	var center := rect.get_center()
	_wheel(center, MOUSE_BUTTON_WHEEL_DOWN)
	_check(field.value == 40.0, "ホイールだけでは値が変わらない")
	_wheel(center, MOUSE_BUTTON_WHEEL_UP, true)
	_check(is_equal_approx(field.value, 41.0), "Ctrl＋ホイールで 1 増える")
	_wheel(center, MOUSE_BUTTON_WHEEL_DOWN, true, true)
	_check(is_equal_approx(field.value, 40.99), "Ctrl＋Shift＋ホイールで最小単位だけ減る")

	# ＋/－ボタンは最小単位。
	field.value = 40
	var minus: Button = field.strip.get_child(0)
	var plus: Button = field.strip.get_child(2)
	_check(minus.text == "−" and plus.text == "+", "試験の前提：左が－、右が＋")
	await _tap(plus.get_global_rect().get_center())
	_check(is_equal_approx(field.value, 40.01), "＋ボタンで最小単位だけ増える")
	await _tap(minus.get_global_rect().get_center())
	await _tap(minus.get_global_rect().get_center())
	_check(is_equal_approx(field.value, 39.99), "－ボタンで最小単位だけ減る")

	# ドラッグ中の ←/→ は最小単位。続けてマウスを動かしても、キーで足した分は残る。
	field.value = 40
	_press(blank, true)
	_key(KEY_RIGHT)
	_key(KEY_RIGHT)
	_check(is_equal_approx(field.value, 40.02), "ドラッグ中の → で最小単位ずつ増える")
	_key(KEY_LEFT)
	_check(is_equal_approx(field.value, 40.01), "ドラッグ中の ← で最小単位だけ減る")
	_move(blank + Vector2(40, 0))
	_press(blank + Vector2(40, 0), false)
	_check(is_equal_approx(field.value, 40.01 + snappedf(40 * per_pixel, quantum)), "キーで足した分はその後のドラッグにも残る")
	field.value = 40
	_key(KEY_RIGHT)
	_check(field.value == 40.0, "ドラッグしていないときの → では値は変わらない")

	# ホイールだけはスクロールへ届く（入れ物の中で確かめる）。
	holder.free()
	await _settle()
	var scroll := ScrollContainer.new()
	root.add_child(scroll)
	scroll.position = Vector2(400, 200)
	scroll.size = Vector2(240, 120)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var inner := TrackBar.new()
	inner.inspector_row = true
	inner.max_value = 100
	inner.value = 10
	column.add_child(inner)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 600
	column.add_child(spacer)
	await _settle()
	_wheel(inner.bar.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await _settle()
	_check(inner.value == 10.0 and scroll.scroll_vertical > 0, "ホイールだけなら一般のスクロールにも届く")
	scroll.free()
	await _settle()


func _press(at: Vector2, down: bool, shift := false, alt := false) -> void:
	var click := InputEventMouseButton.new()
	click.position = at
	click.global_position = at
	click.button_index = MOUSE_BUTTON_LEFT
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	click.pressed = down
	click.shift_pressed = shift
	click.alt_pressed = alt
	root.push_input(click, true)


func _move(at: Vector2, shift := false, alt := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.shift_pressed = shift
	motion.alt_pressed = alt
	root.push_input(motion, true)


# 押して、数回に分けて横に動かし、離す。
func _drag(from: Vector2, dx: float, alt := false, shift := false) -> void:
	_press(from, true, shift, alt)
	for part in [0.25, 0.5, 1.0]:
		_move(from + Vector2(dx * part, 0), shift, alt)
	_press(from + Vector2(dx, 0), false, shift, alt)


func _tap(at: Vector2) -> void:
	_press(at, true)
	_press(at, false)
	await _settle()


func _wheel(at: Vector2, button: MouseButton, ctrl := false, shift := false) -> void:
	for down in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.position = at
		wheel.global_position = at
		wheel.button_index = button
		wheel.pressed = down
		wheel.ctrl_pressed = ctrl
		wheel.shift_pressed = shift
		root.push_input(wheel, true)


func _key(code: Key) -> void:
	for down in [true, false]:
		var press := InputEventKey.new()
		press.keycode = code
		press.physical_keycode = code
		press.pressed = down
		root.push_input(press)
