extends Node

const SIZES := preload("cutscene_main_menu.gd").PREVIEW_SIZES
const CommonOps := preload("cutscene_common_ops.gd")
var board: Variant
var key: Button
var menu := PopupMenu.new()
var readout := Label.new()
var _held := 0
var _held_alias := false
var _start := Vector2.ZERO
var _percent := 0.0
var _offset := Vector2.ZERO
var _moved := false
var _panning := false


func setup(editor: Control, button: Button) -> void:
	board = editor
	key = button
	key.name = &"StoryPreviewLens"
	key.tooltip_text = "プレビュー表示の拡大率を変更"
	key.disabled = false
	# 音量と同じ表示制御をこのボタンにも付ける。移動の記録は個体ごとに独立する。
	if OS.get_name() == "Windows" and key.get_script() == null:
		const TipButton = preload("cutscene_preview_volume.gd").PreviewTooltipButton
		key.set_script(TipButton)
		if key.get_script() == TipButton:
			key.call(&"_enable_hover_tracking")
	key.add_child(self)
	key.gui_input.connect(_lens_input)
	key.tree_exiting.connect(_cancel)
	key.visibility_changed.connect(_cancel)
	key.add_child(menu)
	fill_sizes(menu)
	key.add_child(readout)
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_stylebox_override("normal", _background())
	readout.hide()


func _background() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("202020")
	box.set_content_margin_all(4)
	return box


func attach(stage: Control, guide: Control) -> void:
	board._panel_layout.preview_context = preload("cutscene_preview_context.gd").open.bind(board)
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	for surface in [stage, guide]:
		surface.gui_input.connect(_surface_input.bind(surface))


func _cancel() -> void:
	_held = 0
	_held_alias = false
	_panning = false
	readout.hide()


func _display() -> void:
	var value: int = board._canvas.editor_percent
	readout.text = "WindowSize" if value == 0 else "%d%%" % value
	readout.reset_size()
	readout.position = Vector2(key.size.x, -2) - readout.size
	readout.show()


func fill_sizes(target: PopupMenu) -> void:
	for caption: String in SIZES:
		target.add_radio_check_item(caption, SIZES[caption])
	target.id_pressed.connect(board._set_preview_percent)
	target.about_to_popup.connect(_sync_sizes.bind(target))


func _sync_sizes(target: PopupMenu) -> void:
	for i in target.item_count:
		target.set_item_checked(i, target.get_item_id(i) == board._canvas.editor_percent)


func _popup() -> void:
	menu.reset_size()
	menu.popup(Rect2i(Vector2i(key.get_screen_position()) - menu.size, menu.size))


func _actual_percent() -> float:
	var canvas: Variant = board._canvas
	return canvas._stage_view().x.x * canvas.get_viewport().get_stretch_transform().x.length() * 100.0


# 共通操作が現在の窓へ流し直した右と、物理右を区別する。
func _right_is_alias() -> bool:
	var input := key.get_window().get_node_or_null(^"StoryCommonOps") as CommonOps
	if input == null:
		input = board.get_node_or_null(^"StoryMainMenu/StoryCommonOps") as CommonOps
	return input != null and input._pushing


func _lens_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var alias: bool = event.button_index == MOUSE_BUTTON_RIGHT and _right_is_alias()
		var same: bool = event.button_index == _held and alias == _held_alias
		# 同じ系列の押下を受けたら、解放を別窓が受けた場合も今回の開始点を使う。
		if event.pressed and (not _held or same):
			_held = event.button_index
			_held_alias = alias
			_start = event.position
			_moved = false
			_percent = _actual_percent()
			_offset = board._canvas.current_pan()
			if _held == MOUSE_BUTTON_LEFT:
				_display()
		elif not event.pressed and same:
			var open := _held == MOUSE_BUTTON_RIGHT and not _moved
			_cancel()
			if open:
				_popup()
	elif event is InputEventMouseMotion and _held:
		var held_mask := MOUSE_BUTTON_MASK_LEFT if _held == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		if not (event.button_mask & held_mask):
			# メニューなど別の窓が解放を受けても、虫眼鏡側の保持だけを終える。
			_held = 0
			_held_alias = false
			readout.hide()
			return
		var delta: Vector2 = event.position - _start
		if not _moved and delta.length() < 3:
			return
		_moved = true
		if _held == MOUSE_BUTTON_LEFT:
			var percent := clampi(roundi(_percent * pow(1.1, -delta.y / 10.0)), 10, 4000)
			board._set_preview_percent(percent, _offset * percent / _percent)
			_display()
		else:
			board._set_preview_percent(board._canvas.editor_percent, _offset + delta)


# 中ドラッグとホイールは通常の映像面と選択枠の両方で扱う。
func _surface_input(event: InputEvent, surface: Control) -> void:
	if board._camera_guide.visible or not board._object_guide._drag.is_empty():
		_panning = false
		return
	var canvas: Variant = board._canvas
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_panning = event.pressed
		_start = event.position
		_offset = canvas.current_pan()
	elif event is InputEventMouseMotion and _panning:
		# ポップアップに離す操作が渡った場合は、次の通常移動で前回のパンを終える。
		if not (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
			_panning = false
			return
		board._set_preview_percent(canvas.editor_percent, _offset + event.position - _start)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
		if event.ctrl_pressed:
			var current := _actual_percent()
			var target := clampi(roundi(current * (1.1 if up else 0.9)), 10, 4000)
			var anchor: Vector2 = event.position - canvas.size * 0.5
			board._set_preview_percent(target, anchor + (canvas.current_pan() - anchor) * target / current)
			# 収まった軸が中央に戻ると、マウスを動かさなくても選択枠の頂点が離れる。
			var guide: Control = board._object_guide
			if surface == guide and guide._hover.get("part") == "vertex":
				var hovered: Dictionary = guide._anchor_at(event.position)
				guide._set_hover(hovered if hovered.get("part") == "vertex" else {})
			# 中ドラッグ中は、端の制限を反映した拡縮後の位置から移動を続ける。
			if _panning:
				_start = event.position
				_offset = canvas.current_pan()
		else:
			board._step_timeline_frame(-1 if up else 1)
	else:
		return
	surface.accept_event()
