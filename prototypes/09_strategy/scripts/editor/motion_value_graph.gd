# 骨の一つの項目について、全キーの時刻・値と区間の取っ手を編集する窓。
# 動きの文書と履歴は制作画面と共有し、ドラッグの始めと終わりで一操作を区切る。
extends AcceptDialog

const Plot := preload("res://scripts/editor/motion_value_plot.gd")
const Ease := preload("res://scripts/editor/motion_ease_editor.gd")
const UNITS := {"x": "px", "y": "px", "rotation": "度", "scale_x": "倍", "scale_y": "倍"}

var maker
var time_zoom := 1.0
var value_zoom := 1.0
var plot
var _index: SpinBox
var _time: SpinBox
var _value: SpinBox
var _ease: OptionButton
var _handles: Array[SpinBox] = []
var _handle_row: HBoxContainer
var _undo: Button
var _redo: Button
var _editing := false


# 画面の動き・骨・項目を引き継いで開く。再生を止めてキーを選べるようにする。
func open_for(owner_maker) -> void:
	maker = owner_maker
	maker.pause()
	var lane: String = maker.property
	var bone: Dictionary = maker._record(maker.draft.bones, maker.bone_id)
	var owner_label := str(bone.get("name", maker.bone_id)) if lane != "extension" else "槍"
	title = "%s　%s　%s の曲線" % [maker.CLIPS.get(maker.clip_id, maker.clip_id), owner_label, maker.PROPS.get(lane, "伸び")]
	_value.suffix = UNITS.get(lane, "")
	var keys: Array = maker.lane_keys(lane)
	if not keys.is_empty():
		select_index(clampi(maker.key_index, 0, keys.size() - 1))
	else:
		_sync_fields()
	popup_centered(Vector2i(790, 500))


# 横・縦それぞれの拡大、グラフ、選択キーと区間の数値欄を並べる。
func _ready() -> void:
	exclusive = true
	get_ok_button().text = "閉じる"
	visibility_changed.connect(_on_visibility_changed)
	var layout := VBoxContainer.new()
	add_child(layout)
	var zoom_row := HBoxContainer.new()
	layout.add_child(zoom_row)
	var horizontal := _field(zoom_row, "時間の拡大", "MotionGraphTimeZoom", 1, 8, 0.25)
	var vertical := _field(zoom_row, "値の拡大", "MotionGraphValueZoom", 1, 8, 0.25)
	horizontal.suffix = "倍"
	vertical.suffix = "倍"
	horizontal.value_changed.connect(func(v: float): time_zoom = v; plot.queue_redraw())
	vertical.value_changed.connect(func(v: float): value_zoom = v; plot.queue_redraw())
	_undo = Button.new()
	_undo.text = "元に戻す"
	_undo.name = "MotionGraphUndo"
	_undo.pressed.connect(_history.bind(false))
	zoom_row.add_child(_undo)
	_redo = Button.new()
	_redo.text = "やり直す"
	_redo.name = "MotionGraphRedo"
	_redo.pressed.connect(_history.bind(true))
	zoom_row.add_child(_redo)
	plot = Plot.new()
	plot.name = "MotionValuePlot"
	plot.graph = self
	plot.custom_minimum_size = Vector2(560, 240)
	plot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(plot)
	var key_row := HBoxContainer.new()
	layout.add_child(key_row)
	_index = _field(key_row, "キー", "MotionGraphKey", 1, 1, 1)
	_time = _field(key_row, "時刻", "MotionGraphTime", 0, 60, 0.001)
	_time.custom_minimum_size.x = 120
	_time.suffix = "秒"
	_value = _field(key_row, "値", "MotionGraphValue", -4096, 4096, 0.01)
	_value.custom_minimum_size.x = 140
	_index.value_changed.connect(func(v: float): select_index(roundi(v) - 1))
	_time.value_changed.connect(_time_changed)
	_value.value_changed.connect(_value_changed)
	var segment := HBoxContainer.new()
	layout.add_child(segment)
	_caption(segment, "次のキーまで")
	_ease = OptionButton.new()
	_ease.name = "MotionGraphEase"
	for caption: String in Ease.NAMES:
		_ease.add_item(caption)
	_ease.item_selected.connect(_ease_changed)
	segment.add_child(_ease)
	_handle_row = HBoxContainer.new()
	layout.add_child(_handle_row)
	for i in 4:
		var field := _field(_handle_row, ["取っ手1 時間", "変化", "取っ手2 時間", "変化"][i],
			"MotionGraphHandle%d" % i, 0, 1, 0.001)
		field.tooltip_text = "選んだキーを0、次のキーを1とした割合"
		field.value_changed.connect(_handle_changed.bind(i))
		_handles.append(field)


# 編集欄の名前をその隣に表示する。
func _caption(row: Control, caption: String) -> void:
	var label := Label.new()
	label.text = caption
	row.add_child(label)


# 数値欄を作る。下限・上限は選択中のキーに合わせて更新する。
func _field(row: Control, caption: String, node_name: String, low: float, high: float, step: float) -> SpinBox:
	_caption(row, caption)
	var field := SpinBox.new()
	field.name = node_name
	field.min_value = low
	field.max_value = high
	field.step = step
	row.add_child(field)
	return field


# 選択の切り替えは文書を変えず、制作画面の再生位置と一致させる。
func select_index(index: int) -> void:
	var keys: Array = maker.lane_keys(maker.property)
	if index < 0 or index >= keys.size():
		return
	end_gesture()
	maker.select_key(maker.property, index)
	_sync_fields()


# キーの順を保ち、元から非常に近かったキーも表示しただけではずらさない。
func _time_limits(keys: Array, index: int) -> Vector2:
	var current := float(keys[index][0])
	var low := minf(current, float(keys[index - 1][0]) + 0.001) if index > 0 else 0.0
	var high := maxf(current, float(keys[index + 1][0]) - 0.001) if index + 1 < keys.size() else float(maker.length_seconds())
	return Vector2(low, high)


# 既存作品の負の倍率などは時刻だけを変えても維持し、新しい値は通常の編集欄と同じ範囲に収める。
func _value_limits(current: float) -> Vector2:
	var limits := Vector2(0.01 if String(maker.property).begins_with("scale") else -4096.0, 4096)
	if maker.property == "extension":
		limits = Vector2(0, 1)
	return Vector2(minf(current, limits.x), maxf(current, limits.y))


# 数値欄の範囲が変わっても、編集中の文書には書き戻さない。
func _show_value(field: SpinBox, low: float, high: float, current: float) -> void:
	field.set_block_signals(true)
	field.min_value = low
	field.max_value = high
	field.set_value_no_signal(current)
	field.set_block_signals(false)


# 選択中の実値・区間の形式・取っ手をファイルと同じ内容で表示する。
func _sync_fields() -> void:
	var keys: Array = maker.lane_keys(maker.property)
	var index: int = maker.key_index
	var selected := index >= 0 and index < keys.size()
	_index.editable = not keys.is_empty()
	_time.editable = selected
	_value.editable = selected
	_undo.disabled = maker._undo.is_empty()
	_redo.disabled = maker._redo.is_empty()
	_show_value(_index, 1, maxf(1, keys.size()), index + 1 if selected else 1)
	var segment := selected and index + 1 < keys.size()
	_ease.disabled = not segment
	_handle_row.hide()
	if selected:
		var key: Array = keys[index]
		var times := _time_limits(keys, index)
		var values := _value_limits(key[1])
		_show_value(_time, times.x, times.y, key[0])
		_show_value(_value, values.x, values.y, key[1])
		var kind := str(key[2]) if key.size() > 2 else "linear"
		_ease.select(Ease.KINDS.find(kind) if segment else -1)
		if segment and kind == "curve" and key.size() > 3:
			_handle_row.show()
			for i in 4:
				_handles[i].set_value_no_signal(key[3][i])
	plot.queue_redraw()


# ドラッグ中は履歴を増やさず、最後にまとめて確定する。
func begin_gesture() -> void:
	if not _editing:
		maker.begin_edit()
		_editing = true


# 通常の検査欄と下見も更新し、グラフを閉じた直後から同じ値を使う。
func end_gesture() -> void:
	if _editing:
		_editing = false
		maker.end_edit()
		maker._rebuild_fields()
		_sync_fields()


# 横軸の秒数と縦軸の実際の値を同時に書き込み、下見を追従させる。
func set_key_point(index: int, seconds: float, value: float) -> void:
	var keys: Array = maker.lane_keys(maker.property)
	if index < 0 or index >= keys.size() or not is_finite(seconds) or not is_finite(value):
		return
	var one_edit := not _editing
	begin_gesture()
	var key: Array = keys[index]
	var times := _time_limits(keys, index)
	var values := _value_limits(key[1])
	if seconds != float(key[0]):
		key[0] = clampf(seconds, times.x, times.y)
	if value != float(key[1]):
		key[1] = clampf(value, values.x, values.y)
	maker.seek(key[0])
	_sync_fields()
	if one_edit:
		end_gesture()


# 区間の取っ手は既存の正規化した四つの値で保存する。
func set_handle_point(index: int, handle_index: int, normalized: Vector2) -> void:
	var keys: Array = maker.lane_keys(maker.property)
	if index < 0 or index + 1 >= keys.size() or handle_index not in [0, 1] or not normalized.is_finite():
		return
	var key: Array = keys[index]
	var handles: Array = key[3].duplicate() if key.size() > 3 and key[2] == "curve" else Ease.DEFAULT_HANDLES.duplicate()
	var point := normalized.clamp(Vector2.ZERO, Vector2.ONE)
	handles[handle_index * 2] = point.x
	handles[handle_index * 2 + 1] = point.y
	var one_edit := not _editing
	begin_gesture()
	maker._change_ease("curve", handles, key)
	_sync_fields()
	if one_edit:
		end_gesture()


# 時刻だけを変えた場合は丸めた表示値をもう片方の軸に書き戻さない。
func _time_changed(seconds: float) -> void:
	var key: Array = maker.lane_keys(maker.property)[maker.key_index]
	set_key_point(maker.key_index, seconds, key[1])


# 値だけを入力した場合は保存されていた時刻の精度を保つ。
func _value_changed(value: float) -> void:
	var key: Array = maker.lane_keys(maker.property)[maker.key_index]
	set_key_point(maker.key_index, key[0], value)


# 区間の変わり方は既存の編集欄と同じ命令で設定する。
func _ease_changed(preset: int) -> void:
	var keys: Array = maker.lane_keys(maker.property)
	var index: int = maker.key_index
	if index < 0 or index + 1 >= keys.size() or preset < 0 or preset >= Ease.KINDS.size():
		return
	var key: Array = keys[index]
	if (str(key[2]) if key.size() > 2 else "linear") == Ease.KINDS[preset]:
		return
	begin_gesture()
	maker._change_ease(Ease.KINDS[preset], Ease.DEFAULT_HANDLES, key)
	end_gesture()


# 一座標を数値で直したときも、もう一方の座標は保存値のまま保つ。
func _handle_changed(value: float, component: int) -> void:
	var index: int = maker.key_index
	var key: Array = maker.lane_keys(maker.property)[index]
	var first := component - component % 2
	var point := Vector2(key[3][first], key[3][first + 1])
	point[component % 2] = value
	set_handle_point(index, first >> 1, point)


# グラフの選択をできるだけ保って制作画面と同じ履歴を戻す・進める。
func _history(forward: bool) -> void:
	end_gesture()
	var index: int = maker.key_index
	if forward:
		maker.redo()
	else:
		maker.undo()
	var keys: Array = maker.lane_keys(maker.property)
	if keys.is_empty():
		_sync_fields()
	else:
		select_index(clampi(index, 0, keys.size() - 1))


# 閉じる操作で途中のドラッグを確定し、次回は新しい画面状態から開く。
func _on_visibility_changed() -> void:
	if not visible:
		end_gesture()
		queue_free()
