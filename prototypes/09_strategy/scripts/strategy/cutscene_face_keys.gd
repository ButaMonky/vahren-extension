extends RefCounted
# 立ち絵の顔のキーを、一つの小さな窓からまとめて打つ（#1116）。打った後は普通のキー。

const Cuts := preload("cutscene_sample.gd")
const FACINGS := {"near": "手前", "far": "奥"}
const SMOOTH := {"gaze_progress": "視線（%）", "blink_progress": "まばたき（%）", "mouth_open_progress": "口の開き（%）"}


# 再生位置はパネルを作り直さずに動くので、押せるかどうかは毎回確かめる。
class OpenButton extends Button:
	var editor: Control
	var track: Dictionary
	var problem_of: Callable

	func refresh() -> void:
		var reason: String = problem_of.call(editor, track)
		editor._action_state(self, reason, "向き・表情・口などのキーを、再生位置へまとめて打ちます。")

	func _process(_delta: float) -> void:
		refresh()


static func add_button(editor: Control, track: Dictionary) -> void:
	var button := OpenButton.new()
	button.name = &"StoryFaceKeysOpen"
	button.text = "顔のキーをまとめて打つ…"
	button.editor = editor
	button.track = track
	button.problem_of = problem
	button.pressed.connect(open.bind(editor, track))
	editor._fields.add_child(button)
	button.refresh()


# 打てない理由。打てるときは空。
static func problem(editor: Control, track: Dictionary) -> String:
	if track.get("locked", false) or not editor._can_edit_target(track):
		return "帯がロックされています。ロックを外してください。"
	var source := String(track.get("source", ""))
	if not source.ends_with(".json") or editor._canvas._rig(source).get("bones", []).is_empty():
		return "骨の無い絵には使えません。ボーン素材の立ち絵を選んでください。"
	if not editor._time_in_track(track, editor.time):
		return "再生位置が帯の外です。帯の中へ移してください。"
	return ""


# 素材にある項目だけを返す。options があるものは切り替え、無いものは 0〜100％。
static func rows(editor: Control, track: Dictionary) -> Array:
	var source := String(track.get("source", ""))
	var canvas: Control = editor._canvas
	var clips: Dictionary = canvas.expression_motion_options(source)
	clips.erase("")
	var result: Array = [{"prop": "facing", "title": "向き", "options": FACINGS.duplicate()}]
	if not clips.is_empty():
		result.append({"prop": "clip", "title": "動き", "options": clips})
	var faces: Dictionary = canvas.expression_options(source)
	if faces.size() > 1:
		result.append({"prop": "expression", "title": "表情", "options": faces})
	var mouths: Dictionary = canvas.mouth_options(source)
	if mouths.size() > 1:
		result.append({"prop": "mouth", "title": "口の形", "options": mouths})
	if not clips.is_empty():
		for prop: String in SMOOTH:
			result.append({"prop": prop, "title": SMOOTH[prop]})
	for parameter: Dictionary in track.get("expression_parameters", []):
		result.append({"prop": Cuts.expression_progress_channel(parameter.id), "title": "%s（%%）" % parameter.name})
	var schema: Dictionary = Cuts.channels_for(track)
	var at: float = editor._key_time(track)
	for row: Dictionary in result:
		row.value = editor._property_at(track, row.prop, schema[row.prop], at)
		# 進み具合は、動きが選ばれていないと打っても見た目が変わらないので選べなくする。
		var motion := ""
		if SMOOTH.has(row.prop):
			motion = String(row.prop).trim_suffix("_progress") + "_motion"
		for parameter: Dictionary in track.get("expression_parameters", []):
			if row.prop == Cuts.expression_progress_channel(parameter.id):
				motion = Cuts.expression_motion_channel(parameter.id)
		if not motion.is_empty() and String(editor._property_at(track, motion, schema.get(motion, ""), at)).is_empty():
			row.unset = true
	return result


# values は {項目名: 新しい値}。seconds は滑らかな項目の変化にかける時間。
static func apply(editor: Control, track: Dictionary, values: Dictionary, seconds: float) -> void:
	if values.is_empty() or not problem(editor, track).is_empty():
		return
	var before: Dictionary = editor._edit_view()
	var schema: Dictionary = Cuts.channels_for(track)
	var at: float = editor._key_time(track)
	var current := {}
	for prop: String in values:
		current[prop] = editor._property_at(track, prop, schema[prop], at)
		if current[prop] is float and String(prop).ends_with("_progress"):
			current[prop] = clampf(current[prop], 0.0, 100.0)
	var end := float(track.end) - Cuts.key_origin(track)
	var key_map: Dictionary = track.get("keys", {})
	write_keys(key_map, values, current, at, seconds, end)
	track.keys = key_map
	editor.selected_key = -1
	editor._key_selection.clear()
	editor._rebuild()
	editor._changed("顔のキーをまとめて打つ", before)


# 帯の時刻 at に打つ。end は帯の終わり（同じ基準の時刻）。
static func write_keys(key_map: Dictionary, values: Dictionary, current: Dictionary, at: float,
		seconds: float, end: float) -> void:
	var later := minf(snappedf(at + maxf(seconds, 0.0), 0.001), end)
	for prop: String in values:
		var keys: Array = key_map.get(prop, [])
		if Cuts.is_discrete_channel(prop, values[prop]):
			_put(keys, at, values[prop], "step")
		elif later > at:
			_put(keys, at, current[prop], "linear")
			_put(keys, later, values[prop], "linear")
		else:
			_put(keys, at, values[prop], "linear")
		key_map[prop] = keys


# 同じ時刻のキーは置き換える。
static func _put(keys: Array, at: float, value: Variant, method: String) -> void:
	for i in keys.size():
		if absf(float(keys[i][0]) - at) < 0.0005:
			keys[i] = [keys[i][0], value, method]
			return
	keys.append([at, value, method])
	keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


static func open(editor: Control, track: Dictionary) -> void:
	if not problem(editor, track).is_empty():
		return
	# 再生したまま打つと位置がずれるので止める。
	editor.pause()
	var dialog := ConfirmationDialog.new()
	dialog.name = &"StoryFaceKeysDialog"
	dialog.title = "顔のキーをまとめて打つ"
	dialog.ok_button_text = "キーを打つ"
	dialog.cancel_button_text = "やめる"
	var body := VBoxContainer.new()
	dialog.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for title: String in ["打つ", "今の値", "新しい値"]:
		var head := Label.new()
		head.text = title
		grid.add_child(head)
	var inputs: Array = []
	for row: Dictionary in rows(editor, track):
		inputs.append(_add_row(grid, row, dialog))
	var time_line := HBoxContainer.new()
	body.add_child(time_line)
	var label := Label.new()
	label.text = "変化にかける時間（秒）"
	time_line.add_child(label)
	var duration := SpinBox.new()
	duration.name = &"FaceKeysDuration"
	duration.min_value = 0.0
	duration.max_value = 600.0
	duration.step = 0.001
	duration.tooltip_text = "0 より大きいと、数値の項目は今の値から新しい値へ少しずつ変わります。"
	time_line.add_child(duration)
	dialog.confirmed.connect(_confirm.bind(editor, track, inputs, duration))
	dialog.visibility_changed.connect(_closed.bind(dialog))
	editor.add_child(dialog)
	_sync_ok(false, dialog, inputs)
	dialog.popup_centered()


static func _add_row(grid: GridContainer, row: Dictionary, dialog: ConfirmationDialog) -> Dictionary:
	var use := CheckBox.new()
	use.name = "FaceKeysUse_" + row.prop
	use.text = row.title
	grid.add_child(use)
	var current := Label.new()
	current.name = "FaceKeysCurrent_" + row.prop
	grid.add_child(current)
	var input: Control
	if row.has("options"):
		var options: Dictionary = row.options
		if not options.has(row.value):
			options[row.value] = "%s（素材にありません）" % row.value
		var picker := OptionButton.new()
		for id: String in options:
			picker.add_item(options[id])
			picker.set_item_metadata(picker.item_count - 1, id)
			if id == row.value:
				picker.select(picker.item_count - 1)
		current.text = options[row.value]
		input = picker
	else:
		var number := SpinBox.new()
		number.min_value = 0.0
		number.max_value = 100.0
		number.step = 0.1
		number.suffix = "%"
		number.value = float(row.value)
		current.text = "%s%%" % str(snappedf(float(row.value), 0.1))
		input = number
	input.name = "FaceKeysValue_" + row.prop
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(input)
	if row.has("unset"):
		use.disabled = true
		current.text = "動きが未指定です。先に設定欄で選んでください"
		(input as SpinBox).editable = false
	var entry := {"prop": row.prop, "use": use, "input": input}
	use.toggled.connect(_toggled.bind(dialog, grid))
	return entry


static func _toggled(_on: bool, dialog: ConfirmationDialog, grid: GridContainer) -> void:
	var any := false
	for child in grid.get_children():
		if child is CheckBox and child.button_pressed:
			any = true
	_set_ok(dialog, any)


static func _sync_ok(_on: bool, dialog: ConfirmationDialog, inputs: Array) -> void:
	_set_ok(dialog, inputs.any(func(entry: Dictionary) -> bool: return entry.use.button_pressed))


static func _set_ok(dialog: ConfirmationDialog, any: bool) -> void:
	var button := dialog.get_ok_button()
	button.disabled = not any
	button.tooltip_text = "" if any else "打つ項目にチェックを入れてください。"


static func _confirm(editor: Control, track: Dictionary, inputs: Array, duration: SpinBox) -> void:
	duration.apply()
	var values := {}
	for entry: Dictionary in inputs:
		if not entry.use.button_pressed:
			continue
		if entry.input is OptionButton:
			values[entry.prop] = entry.input.get_selected_metadata()
		else:
			entry.input.apply()
			values[entry.prop] = float(entry.input.value)
	apply(editor, track, values, duration.value)


static func _closed(dialog: ConfirmationDialog) -> void:
	if not dialog.visible:
		dialog.queue_free()
